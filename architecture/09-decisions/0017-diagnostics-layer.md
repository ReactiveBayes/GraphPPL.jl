# 0017: A diagnostics layer for model-specification errors

- Status: proposed
- Date: 2026-12-11

## Context

Most errors in a model specification are `ErrorException`s with a text message (`model-construction.md`, "Error cases").
The duplicate-edge error (model invariant M4) prints labels and edge data, for example `VariableNodeLabel(3)`, not the names `x_3` and `Normal_5` as in 4.9 (`11-risks.md`).
An error does not tell the statement, the line in the source, or the submodel in which it occurred.

The BMLIP course uses GraphPPL through RxInfer in Pluto notebooks. Students need short, clear errors. The teachers want automatic checks of the submissions. A check needs structured results, not text.

## Decision

1. Each model-specification error has its own exception type: `DuplicateEdgeError`, `InterfaceMismatchError`, `UnknownVariableError`, `NonVariableLHSError`, `UnassignedSlotError`.
2. Each exception keeps:
   - the statement (the `created_by` option of the node creation options);
   - the source location: the `@model` macro keeps the `__source__` and the `LineNumberNode` of each statement;
   - the context path (`get_path_to_root`);
   - the names and indices of the variables, not the labels.
3. `showerror` is short and readable in Pluto. Example: "while creating `y ~ Normal(x, σ)` at model.jl:12 in submodel `gcv_1`".
4. `validate(model)` returns a list of structured issues. Each issue has a kind, the nodes, and a message. The first kinds:
   - a variable with no edges;
   - a random variable with one factor neighbor;
   - data or an argument that the model does not use;
   - a constraint that refers to a variable that does not exist;
   - two form constraints that conflict.
5. `validate` uses only the public reads (`public-api.md`). It does not change the model.

## Consequences

- `model-construction.md` ("Error cases") names the exception type of each case. `model.md` (M4) names `DuplicateEdgeError` and tells its fields.
- `dsl.md` adds the source location to the options of each statement, next to `created_by`. `save_expression_in_tilde` or a new pass does it. The list of runtime functions of `dsl.md` can change.
- `public-api.md` lists the exception types and `validate`.
- Each error case gets a test that checks the exception type and the fields (statement, location, context path, names). `validate` gets one test for each issue kind.
- The messages change. Oracle tests that match the text of a message change at the same time. Decision 0006, point 3, permits this only when this record is accepted.
