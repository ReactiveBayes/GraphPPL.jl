# 0013: The model has only the new read functions

- Status: accepted
- Date: 2026-12-09

## Context

In 4.9, code reads the graph with these functions:

- `model[label]`, which is `Base.getindex`;
- `nv(model)`, `ne(model)`, `degree(model, label)`, and `neighbors(model, label)`, which are Graphs.jl names;
- `getproperties(nodedata)` and `getcontext(model)`, which are GraphPPL names.

The 5.0 `Model` forwards the read functions of the storage contract (decision 0011):
`get_variable_data`, `get_factor_data`, `get_edge_data`, `has_edge`, `get_variables`, `get_factors`,
`variable_neighbors`, `factor_neighbors`, `num_variables`, `num_factors`, and `num_edges`.

Decision 0012 removes the GraphPPL names with joined words, but it does not tell if the model keeps the Base and Graphs.jl names.
The oracle tests of `main` use these names about 270 times. RxInfer uses `getproperties` 14 times, `degree` 4 times, and `model[label]` 2 times.

## Decision

1. `Model` does not implement `getindex`, `nv`, `ne`, `degree`, `neighbors`, `labels`, or `edges`.
   GraphPPL does not define `variable_nodes(model)`, `factor_nodes(model)`, or `neighbor_data`.
   The context functions (for example `factor_nodes(context)`) are not part of this decision. `context.md` specifies them.
2. Code reads the graph only with the read functions of the storage contract, through the model.
3. The oracle tests change to the new functions. Each change is a rename that decision 0006 permits (point 3). The table below is the map.

| 4.9 | 5.0 |
|---|---|
| `model[label]` for a variable | `get_variable_data(model, label)` |
| `model[label]` for a factor | `get_factor_data(model, label)` |
| `getproperties(model[label])` | `get_variable_data(model, label)` or `get_factor_data(model, label)` |
| `nv(model)` | `num_variables(model) + num_factors(model)` |
| `ne(model)` | `num_edges(model)` |
| `degree(model, label)` | `length(factor_neighbors(model, label))` or `length(variable_neighbors(model, label))` |
| `neighbors(model, label)` | `factor_neighbors(model, label)` or `variable_neighbors(model, label)` |
| `labels(model)` | `get_variables(model)` and `get_factors(model)` |
| `variable_nodes(model)`, `factor_nodes(model)` | `get_variables(model)`, `get_factors(model)` |
| `variable_nodes(model) do label, nodedata ... end` | `foreach(get_variables(model)) do label; nodedata = get_variable_data(model, label); ... end` (the same for factors) |
| `neighbors(getproperties(model[factor]))`, `neighbor_data(...)` | `variable_neighbors(model, factor)`, and `get_variable_data` or `get_edge_data` for each neighbor |
| `model[factor, variable]` (the edge data) | `get_edge_data(model, variable, factor)` |

## Consequences

- The model has one vocabulary for reads. The name of each read function tells if it returns variables or factors.
- The return type of each read function is concrete. In 4.9, `model[label]` returned a `NodeData` for both kinds.
- The code of users and of RxInfer must change. `migration-rxinfer.md` lists the changes.
- After this change, GraphPPL possibly does not need Graphs.jl. A later step checks this. Checked in decision 0015: Graphs.jl stays.
- The constraints plugin has a private helper `factor_neighbor_data(model, factor)` (the node data of the neighbors of a factor). It is not a read function of the model and not public (decision 0020).
