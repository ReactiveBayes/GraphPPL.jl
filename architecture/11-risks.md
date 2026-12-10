# 11. Risks and technical debt

## Risks

| Risk | Effect | Action |
|---|---|---|
| The RxInfer pull request for 5.0 is large. | The release of 5.0 is late. | Write the migration guide during the work. Start the RxInfer pull request when the storage, the node data, and the plugin contracts are stable. |
| Some fields keep an abstract type (functional form, constant value, ReactiveMP nodes). | Hot loops in RxInfer have dynamic dispatch. | RxInfer declares narrower types where possible and uses function barriers. A later decision can keep different node types in separate collections (decision 0004). |
| The model type has many type parameters. | The compile time can increase. | Measure it (requirement P2 in section 10). |
| Tests change at the same time as the code. | A change of behavior is not found. | Decision 0006: the oracle tests change only for allowed renames. |

## Technical debt on the branch (2026-12-08)

- The code does not yet follow decisions 0002, 0003, 0004, 0007 to 0010.
  For example, `ContextInterface`, `get_model_type`, and the `UInt8` variable kinds are still in the code.
- The two `Index{D}` commits changed the context functions, but not their callers. Many tests fail for this reason.
- `core/anonymous_variable.jl`, the plugins, and the GraphViz extension still use the 4.9 API. The GraphViz extension is commented out.
- Some features of `main` are not yet ported to the new layers. `REFACTOR_PORTING.md` in the root of the repository lists them.
- The test modules use TestItemRunner `@testmodule`. They must change to ReTestItems `@testsetup module` (decision 0006).
