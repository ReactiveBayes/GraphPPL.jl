# 0008: Keep save and load of a model

- Status: accepted
- Date: 2026-12-08

## Context

In 4.9, `savegraph(file, model)` and `loadgraph(file, Model)` write a model to a file and read it back. They use JLD2.
The branch added JLD2 as a hard dependency, but `load_model` has no implementation.
RxInfer does not use these functions. They are still 4.9 functionality (principle 2 in `01-goals.md`).

## Decision

1. GraphPPL 5.0 keeps the save and the load of a model.
2. The functions are in a package extension that loads when the user loads JLD2. JLD2 is not a hard dependency.
3. A model that GraphPPL loads from a file must be equal to the model that it saved: the same nodes, edges, data, and contexts.
   A round-trip test checks this for each storage implementation.
4. This decision replaces the last point of decision 0001.

## Consequences

- Each storage implementation must be serializable by JLD2, or must give its own save and load methods.
- Data in the extras that JLD2 cannot write (for example open streams) is not part of the guarantee. The contract document for the storage tells this.
