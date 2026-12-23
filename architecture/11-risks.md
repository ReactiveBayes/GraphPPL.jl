# 11. Risks and technical debt

## Risks

| Risk | Effect | Action |
|---|---|---|
| The RxInfer pull request for 5.0 is large. | The release of 5.0 is late. | Write the migration guide during the work. Start the RxInfer pull request when the storage, the node data, and the plugin contracts are stable. |
| Some fields keep an abstract type (functional form, constant value, ReactiveMP nodes). | Hot loops in RxInfer have dynamic dispatch. | RxInfer declares narrower types where possible and uses function barriers. A later decision can keep different node types in separate collections (decision 0004). |
| The model type has many type parameters. | The compile time can increase. | Measure it (requirement P2 in section 10). |
| Tests change at the same time as the code. | A change of behavior is not found. | Decision 0006: the oracle tests change only for allowed renames. |

## Technical debt (2026-12-11)

The review of pull request #336 found open items. All are fixed, or decided in decision 0020, except these known limitations (the same as in 4.9):

- `Model` and `Context` accept only a `Function` as the model function, not a callable struct.
- A deterministic statement with anonymous variables makes a `Vector` of the node data of its arguments (`linked_variable_data`, `src/core/anonymous_variable.jl`).
  The new variable keeps this vector as its `link` (as `model[labels]` in 4.9), so the allocation is needed.
- Model construction does not roll back after an error (decision 0020, point 8).

The follow-up work of the review (graph editing, diagnostics, tracing, visualization) is in the decisions 0016 to 0019. The current plan is in [`13-roadmap.md`](13-roadmap.md).
