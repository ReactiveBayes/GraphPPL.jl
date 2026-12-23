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

These numbers are from before decision 0021. The storage of 0021 is faster and uses less memory in its own benchmark. A new comparison with 4.10 is open (roadmap).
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

## Maintainability (principles 3 and 4)

| ID | Requirement | Check |
|---|---|---|
| M1 | No code outside a storage implementation reads its fields. | Review. Search for reads of storage fields (for example `.graph`, `.variables`, `.factor_to_variables`) outside `src/storage/`. Also search for `.label`: outside `src/storage/` and `src/core/labels.jl`, code uses `node_number(label)` (decision 0014). |
| M2 | Each contract in section 5 has a conformance test. | Review |
| M3 | Each design decision has a record in section 9. | Review |
