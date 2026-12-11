# 0020: Clarifications after the review of PR #336

- Status: accepted
- Date: 2026-12-11

## Context

The review of pull request #336 found places where the code and the architecture documents did not agree, and
places where the documents did not decide. This record states the decisions. Decisions 0012, 0013, and 0015 refer to it.

## Decision

1. **Conformance tests stay in `test/`.** The storage and strategy conformance tests are files in `test/`
   (`test/storage/graph_storage_conformance.jl`, `test/strategies/strategy_conformance.jl`). GraphPPL has no test code
   in `src/`, also not in a submodule or an extension. Another package runs a conformance test with
   `include(joinpath(pkgdir(GraphPPL), "test", "storage", "graph_storage_conformance.jl"))`, then calls
   `test_graph_storage_conformance(MyStorage)` in its own test set. The registered package includes the `test/` folder.
   This satisfies decision 0001 point 5.
2. **`factor_neighbor_data` is private.** The constraints plugin keeps the helper `factor_neighbor_data(model, factor)`.
   It is not a model read function, and decision 0013 point 1 (no `neighbor_data`) is about the public reads.
3. **`VariableRef` equality.** Two `VariableRef`s are equal if they have the same model, context, name, and index, as in 4.9.
   The creation options do not count.
4. **Variable kinds.** The constructor of `VariableNodeData` accepts only the kinds `:random`, `:data`, `:constant`, and `:unknown`.
5. **Factor names.** `get_name(::FactorNodeData)` returns `string(functional_form)`, a `String`. The other `get_name` methods return a `Symbol`.
6. **Proxies and C1.** A proxy is not a variable kind. A proxy and an individual variable can have the same name in a context.
   `get_variable` and `get_or_create!` give the individual variable (`context.md`, C1).
7. **Two edge functions.** The model write function is `add_edge!(model, variable, factor, data)`. The function that connects
   an interface of a new factor to its variables is `connect_interface!(model, factor, variable, interface[, index])`. In 4.9 both were `add_edge!`.
8. **Partial writes on an error.** Model construction does not roll back. If a statement throws an error (a duplicate edge, an empty slot of a collection),
   the nodes and edges that the statement added before the error stay in the model. The model is not usable after an error.
   Invariant M4 means that the duplicate edge itself is not added.

## Consequences

- The contracts (`context.md`, `node-data.md`, `model.md`, `model-construction.md`) and the migration guides state these rules.
- Each rule has a test.
