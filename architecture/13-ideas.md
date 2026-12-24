# 13. Ideas

This page has ideas that fit the design and that the package does not have. An idea is not a plan and not a promise.
Its purpose is to keep the reasoning, and to show which contracts the idea would change.
If an idea becomes a part of the package, its description moves to the contracts and to a decision record.

| Idea | What it gives | What is difficult |
|---|---|---|
| Model patches (decision 0016) | Model discovery: change a prior or remove a statement without a copy of the model code | The scope of a name, if a submodel has the same name |
| Tracing of model creation (decision 0018) | Which submodel creates which nodes, and how long it takes | New hooks in the generated code, without a cost for a model that does not use them |
| Several boxes for one loop, for example `2:50`, `51`, and `52:100` | Areas for constraints that differ between the steps of a loop | The layout, and the choice of the boxes |
| A sketch of a model without data | A picture directly after `@model` | The number of nodes and the branches depend on the data, so it is only a sketch |
| A box for a submodel that opens and closes | A shorter picture of a nested model | The arrows that cross the box |
| The selection of a part of a model, by a predicate or around one node | A picture of a large model | A view must stay independent of the renderer |
| A text summary of the submodels, and a function that gives all extras of a node | Inspection in the terminal | - |
| Another renderer, for example with GraphMakie | Free positions and interaction for experts | A heavy dependency, thus a package extension |
| Separate collections for nodes of different types in a storage | No dynamic dispatch on the functional form | The storage contract has one data type for each kind of node (decision 0004) |
