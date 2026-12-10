# 2. Constraints

## Technical constraints

| Constraint | Reason |
|---|---|
| Julia 1.10 or later | The `julia` compat entry in `Project.toml`. 1.10 is the current LTS release. |
| The tests must pass on Julia 1.10, 1.11, 1.12, and 1.13 | The CI matrix of `main` (`.github/workflows/ci.yml`). |
| `BipartiteFactorGraphs.jl` is the storage of the default implementation | Decision 0001. |
| No hard dependency on JLD2 | Save and load are in a package extension (decision 0008). |
| GraphViz, plotting, and Distributions support stay package extensions | As in 4.9. |

## Organizational constraints

| Constraint | Reason |
|---|---|
| The behavior of 4.9 on `main` is the reference | Decision 0005 and decision 0006. |
| A matching RxInfer pull request is necessary before the release of 5.0 | RxInfer is the main user of GraphPPL (decision 0005). |
| The branch `interface_disentanglement` stays local until it is in a good state | Decision of the maintainers, 2026-12-08. |

## Conventions

| Convention | Where |
|---|---|
| Code format | `.JuliaFormatter.toml`, `make format` |
| Tests | ReTestItems `@testitem`, `make test` (decision 0006) |
| Architecture documents | This folder, in ASD-STE100 Simplified Technical English, with Mermaid diagrams |
| Decision records | `09-decisions/NNNN-title.md`, one decision for each file |
