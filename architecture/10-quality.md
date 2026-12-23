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
| F2 | The RxInfer integration test passes with the RxInfer pull request for 5.0. | `.github/workflows/IntegrationTest.yml` tests the RxInfer branch `graphppl-5`. The RxInfer pull request for 5.0 must use this branch name. If the branch does not exist, the workflow uses the default branch and shows a warning. |
| F3 | Each 4.9 name that 5.0 removes or changes has a line in the migration guide. | Review |

## Performance

| ID | Requirement | Check |
|---|---|---|
| P1 | The time for model creation is not more than the time of 4.9 for the same model. | `benchmark/compare_with_4_9.jl` on 4.9 and 5.0 (usage in the file). Baseline below. |
| P2 | The compile time of the first model creation is not more than 1.1 times the time of 4.9. | The same script: the `_ttfm` rows (a fresh process). Baseline below. |

### Baseline (2026-12-11)

These numbers are from before decision 0021. The next section has the comparison with 4.10.
`benchmark/compare_with_4_9.jl`, `main` (4.9.0) against the branch of PR #336, Julia 1.13.3, Apple M-series, the better median of two
alternated runs. All 23 cases build graphs of the same size on both versions. 5.0 takes 0.56 to 0.93 times the time of 4.9
(geometric mean 0.74), and it uses less memory and fewer allocations in each case. Run-to-run noise: median 4 to 6 %.

| Model | 4.9 | 5.0 | Ratio | Memory 4.9 → 5.0 |
|---|---|---|---|---|
| State space, 10 000 | 10.13 ms | 6.47 ms | 0.64 | 28.7 → 16.9 MiB |
| State space, 10 000, mean field | 42.47 ms | 27.44 ms | 0.65 | 57.4 → 51.9 MiB |
| Hierarchical, 1000 | 5.69 ms | 3.96 ms | 0.70 | 16.6 → 11.6 MiB |
| Hierarchical, 1000, mean field | 20.60 ms | 11.48 ms | 0.56 | 29.4 → 24.5 MiB |
| Recursive, 100, `MeanField()` | 0.57 ms | 0.43 ms | 0.75 | 1.66 → 1.28 MiB |
| Neural net, hidden size 32 | 14.27 ms | 10.36 ms | 0.73 | 24.1 → 15.3 MiB |
| Package load | 0.85 s | 0.49 s | 0.58 | |
| First model, no constraints (P2) | 0.85 s | 0.90 s | 1.05 | |
| First model, mean field (P2) | 2.66 s | 2.55 s | 0.96 | |

### Comparison with the released versions (2026-12-23)

Released is GraphPPL 4.10 with RxInfer 6.3.0. Julia 1.13, Apple M-series. The minimum of 24 runs in 3 alternated processes. All 17 cases of the benchmark are faster: 2.8 to 5.4 times for GraphPPL alone, 1.2 to 1.4 times for model creation in RxInfer, and 1.15 to 1.2 times for `infer` (2.2 times for streaming).

| Case | Released | This work | Allocations |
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

| First use in a fresh process | Released | This work |
|---|---|---|
| `using RxInfer` | 2.16 s | 2.07 s |
| RxInfer: first `@model` | 1.37 s | 0.18 s |
| RxInfer: first `infer`, regression with constraints | 7.56 s | 0.14 s |
| RxInfer: first streaming `infer` | 2.08 s | 0.26 s |
| GraphPPL: first `@model` | 1.89 s | 0.07 s |
| GraphPPL: first `create_model` | 1.12 s | 0.56 s |

The median of 3 fresh processes. The precompile workload of RxInfer has models of these kinds. Models of other kinds gain less, measured before the last merge: a Gaussian mixture 7.1 → 4.8 s, a hidden Markov model 8.5 → 6.6 s, a nonlinear node 2.7 → 2.3 s.

The cost: 17 s more to precompile both packages, 50 MB more cache, and 11 µs more for each call of `infer`.

What remains, from a sampled profile: 73 to 83 % of the allocations of RxInfer are in ReactiveMP and Rocket. The activation of the nodes in ReactiveMP is 40 to 50 % of the time of model creation (estimate).

## Maintainability (principles 3 and 4)

| ID | Requirement | Check |
|---|---|---|
| M1 | No code outside a storage implementation reads its fields. | Review. Search for reads of storage fields (for example `.graph`, `.variables`, `.factor_to_variables`) outside `src/storage/`. Also search for `.label`: outside `src/storage/` and `src/core/labels.jl`, code uses `node_number(label)` (decision 0014). |
| M2 | Each contract in section 5 has a conformance test. | Review |
| M3 | Each design decision has a record in section 9. | Review |
