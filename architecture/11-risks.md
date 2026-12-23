# 11. Risks and technical debt

## Risks

| Risk | Effect | Action |
|---|---|---|
| The RxInfer pull request for 5.0 is large. | The release of 5.0 is late. | The migration guide is written, and the port is in the draft pull request ReactiveBayes/RxInfer.jl#717. Both packages release together. |
| Some fields keep an abstract type (functional form, constant value, ReactiveMP nodes). | Hot loops in RxInfer have dynamic dispatch. | RxInfer declares narrower types where possible and uses function barriers. A later decision can keep different node types in separate collections (decision 0004). |
| The model type has many type parameters. | The compile time can increase. | Measure it (requirement P2 in section 10). |
| Tests change at the same time as the code. | A change of behavior is not found. | Decision 0006: the oracle tests change only for allowed renames. |

| `check_loops` in RxInfer calls `ReactiveMP.resolve_dependencies`, which is internal. | A minor release of ReactiveMP can break it. | Make the function public in ReactiveMP before the release. |
| The migration guide of the documentation links to this folder. | The links break if the folder is removed. | Remove the links, or move the content, together with the folder. |

## Technical debt (2026-12-23)

The review of pull request #336 found open items. All are fixed, or decided in decision 0020, except these known limitations (the same as in 4.9):

- `Model` and `Context` accept only a `Function` as the model function, not a callable struct.
- A deterministic statement with anonymous variables makes a `Vector` of the node data of its arguments (`linked_variable_data`, `src/core/anonymous_variable.jl`).
  The new variable keeps this vector as its `link` (as `model[labels]` in 4.9), so the allocation is needed.
- Model construction does not roll back after an error (decision 0020, point 8).

Of the follow-up work of the review, diagnostics (0017) and visualization (0019) are done. Graph editing (0016) and tracing (0018) are deferred. The current plan is in [`13-roadmap.md`](13-roadmap.md).
