# 2. Constraints

## Technical constraints

| Constraint | Reason |
|---|---|
| Julia 1.10 or later | The `julia` compat entry in `Project.toml`. 1.10 is the current LTS release. |
| The tests must pass on Julia 1.10, 1.11, 1.12, and 1.13 | The CI matrix of `main` (`.github/workflows/CI.yml`). |
| No hard dependency on JLD2 | Save and load are in a package extension (decision 0008). |
| Distributions and JLD2 support are package extensions. Pictures need no other package. | Decision 0019 |

## Organizational constraints

| Constraint | Reason |
|---|---|
| The behavior of 4.9 is the reference | Decision 0005 and decision 0006. |
| A breaking release of GraphPPL has a matching release of RxInfer | RxInfer is the main user of GraphPPL (decision 0005). |

## Conventions

| Convention | Where |
|---|---|
| Code format | [Runic](https://github.com/fredrikekre/Runic.jl), `make format`. It has no options. `scripts/Manifest.toml` pins its version. |
| Tests | ReTestItems `@testitem`, `make test` (decision 0006) |
| Architecture documents | This folder, in sync with the code (see `README.md`), in ASD-STE100 Simplified Technical English, with Mermaid diagrams |
| Decision records | `09-decisions/NNNN-title.md`, one decision for each file |
