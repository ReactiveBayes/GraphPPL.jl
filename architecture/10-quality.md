# 10. Quality requirements

This section tells how to check the quality goals of section 1.

## Type stability (principle 1)

| ID | Requirement | Check |
|---|---|---|
| T1 | Each function of the storage interface is type stable for `BipartiteStorage` with concrete data types. | `@inferred` in the conformance test of the storage |
| T2 | A read of an extra with a typed key returns the declared type and does not allocate. | `@inferred` and `@allocated` in the node data tests |
| T3 | A write of an extra does not allocate after the first write. | `@allocated` in the node data tests |
| T4 | `make_node!` for an atomic node with known interfaces is type stable. | `@inferred` in the model-construction tests |
| T5 | The type of a created model is concrete. | `isconcretetype(typeof(model))` in the generator tests |

## Functionality (principle 2)

| ID | Requirement | Check |
|---|---|---|
| F1 | All oracle tests of decision 0006 pass. | `make test` |
| F2 | The tests of RxInfer pass with GraphPPL. | `.github/workflows/IntegrationTest.yml` runs them. The field `ref` of the workflow names the branch of RxInfer that supports this major version (`graphppl-5` for 5.0). If the branch does not exist, the workflow uses the default branch and shows a warning. |
| F3 | Each 4.9 name that 5.0 removes or changes has a line in the migration guide. | Review |

## Performance

| ID | Requirement | Check |
|---|---|---|
| P1 | The time for model creation is not more than the time of 4.9 for the same model. | `benchmark/compare_with_4_9.jl` on both versions (usage in the file) |
| P2 | The compile time of the first model creation is not more than 1.1 times the time of 4.9. | The same script: the `_ttfm` rows (a fresh process) |

### Measurements (2026-12-23)

The numbers show what the design gives, and they are a reference for a later comparison. They are from one computer, so compare ratios and not times.
"4.10" is GraphPPL 4.10 with RxInfer 6.3.0. "5.0" is GraphPPL 5.0 with the matching RxInfer. Julia 1.13, Apple M-series. The minimum of 24 runs in 3 alternated processes. All 17 cases of the benchmark are faster: 2.8 to 5.4 times for GraphPPL alone, 1.2 to 1.4 times for model creation in RxInfer, and 1.15 to 1.2 times for `infer` (2.2 times for streaming).

| Case | 4.10 | 5.0 | Allocations |
|---|---|---|---|
| GraphPPL: independent observations, 10 000 | 13.3 ms | 3.8 ms | 598k → 281k |
| GraphPPL: state space, 10 000 steps | 7.4 ms | 2.2 ms | 396k → 127k |
| GraphPPL: state space, 10 000 steps, mean field | 26.5 ms | 8.1 ms | 867k → 327k |
| GraphPPL: 1000 submodels, mean field | 17.4 ms | 6.1 ms | 452k → 239k |
| GraphPPL: 50 × 50 variables, with constraints | 30.7 ms | 5.7 ms | 780k → 226k |
| RxInfer: create a state space model, 10 000 steps | 272.5 ms | 199.3 ms | 6965k → 6278k |
| RxInfer: create a mixture, 2000 observations | 81.6 ms | 62.5 ms | 2086k → 1661k |
| RxInfer: `infer`, state space, 1000 steps | 35.4 ms | 29.7 ms | 975k → 906k |
| RxInfer: `infer`, mixture, 500 observations, 3 iterations | 26.4 ms | 21.9 ms | 736k → 631k |
| RxInfer: streaming, 1000 observations, 2 iterations | 11.9 ms | 5.4 ms | 167k → 115k |

| First use in a fresh process | 4.10 | 5.0 |
|---|---|---|
| `using RxInfer` | 2.16 s | 2.07 s |
| RxInfer: first `@model` | 1.37 s | 0.18 s |
| RxInfer: first `infer`, regression with constraints | 7.56 s | 0.14 s |
| RxInfer: first streaming `infer` | 2.08 s | 0.26 s |
| GraphPPL: first `@model` | 1.89 s | 0.07 s |
| GraphPPL: first `create_model` | 1.12 s | 0.56 s |

The median of 3 fresh processes. The precompile workload of RxInfer has models of these kinds. Models of other kinds gain less: a Gaussian mixture 7.1 → 4.8 s, a hidden Markov model 8.5 → 6.6 s, a nonlinear node 2.7 → 2.3 s.

The cost: 17 s more to precompile both packages, 50 MB more cache, and 11 µs more for each call of `infer`.

Where the rest of the time goes, from a sampled profile: 73 to 83 % of the allocations of RxInfer are in ReactiveMP and Rocket. The activation of the nodes in ReactiveMP is 40 to 50 % of the time of model creation (estimate).

## Maintainability (principles 3 and 4)

| ID | Requirement | Check |
|---|---|---|
| M1 | No code outside a storage implementation reads its fields. | Review. Search for reads of storage fields (for example `.graph`, `.variables`, `.factor_to_variables`) outside `src/storage/`. Also search for `.label`: outside `src/storage/` and `src/core/labels.jl`, code uses `node_number(label)` (decision 0014). |
| M2 | Each contract in section 5 has a conformance test. | Review |
| M3 | Each design decision has a record in section 9. | Review |
