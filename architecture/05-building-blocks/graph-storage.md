# Graph storage

- Abstract type: `AbstractGraphStorage{V, F, E}`, in `src/storage/graph_storage_interface.jl`
- Default implementation: `BipartiteStorage`, in `src/storage/bipartite_storage.jl` (decision 0011)
- Conformance test: `test_graph_storage_conformance` in `test/storage/graph_storage_conformance.jl`. `test/storage/bipartite_storage_tests.jl` runs it on `BipartiteStorage`.
- If a storage does not implement a function, the call throws `GraphPPLInterfaceNotImplemented`.
- Decisions: 0001, 0004, 0007, 0008, 0011

## Responsibility

A graph storage keeps the nodes and the edges of one factor graph, and the data of each node and edge.
It answers questions about the structure of the graph.

A graph storage does not know contexts, strategies, plugins, names of variables, or the DSL.
It keeps the node data and the edge data, but it does not read them.

## Type parameters

A storage is parametric on three data types:

| Parameter | Meaning |
|---|---|
| `V` | The type of the data of a variable node |
| `F` | The type of the data of a factor node |
| `E` | The type of the data of an edge |

`create_model` computes these types from the schema of the plugins (decision 0004).
For the storage, they are opaque types.

## Functions

Each implementation `S <: AbstractGraphStorage` must implement these functions.
In the table, `s` is a storage, `v` is a `VariableNodeLabel`, and `f` is a `FactorNodeLabel`.

| Function | Returns | Description |
|---|---|---|
| `create_storage(S, V, F, E)` | `S{V, F, E, ...}` | Creates an empty storage. `S` is the type without parameters, for example `BipartiteStorage`. |
| `variable_data_type(s)` | `Type{V}` | The type of the variable data. |
| `factor_data_type(s)` | `Type{F}` | The type of the factor data. |
| `edge_data_type(s)` | `Type{E}` | The type of the edge data. |
| `add_variable!(s, data::V)` | `VariableNodeLabel` | Adds a variable node. |
| `add_factor!(s, data::F)` | `FactorNodeLabel` | Adds a factor node. |
| `add_edge!(s, v, f, data::E)` | `Bool` | Adds an edge between `v` and `f`. Returns `false` if the edge exists. |
| `has_edge(s, v, f)` | `Bool` | Tells if an edge between `v` and `f` exists. |
| `get_variable_data(s, v)` | `V` | The data of a variable node. |
| `get_factor_data(s, f)` | `F` | The data of a factor node. |
| `get_edge_data(s, v, f)` | `E` | The data of an edge. |
| `get_variables(s)` | iterator of `VariableNodeLabel` | All variable nodes. |
| `get_factors(s)` | iterator of `FactorNodeLabel` | All factor nodes. |
| `variable_neighbors(s, f)` | iterator of `VariableNodeLabel` | The variable nodes that connect to `f`. |
| `factor_neighbors(s, v)` | iterator of `FactorNodeLabel` | The factor nodes that connect to `v`. |
| `num_variables(s)` | `Int` | The number of variable nodes. |
| `num_factors(s)` | `Int` | The number of factor nodes. |
| `num_edges(s)` | `Int` | The number of edges. |

There are no functions to remove a node or an edge (decision 0007).

## Invariants

Each invariant has an ID. The conformance test has one test set for each ID.

| ID | Invariant |
|---|---|
| S1 | **Empty start.** A new storage has no nodes and no edges. |
| S2 | **Stable labels.** A label stays valid for the full life of the storage. Two variable nodes never have the same label. Two factor nodes never have the same label. |
| S3 | **Creation order.** `get_variables(s)` and `get_factors(s)` return the labels in the sequence in which the nodes were added. |
| S4 | **Edge order.** `variable_neighbors(s, f)` returns the variables in the sequence in which their edges to `f` were added. `factor_neighbors(s, v)` returns the factors in the sequence in which their edges to `v` were added. |
| S5 | **One edge for each pair.** If an edge between `v` and `f` exists, `add_edge!(s, v, f, data)` returns `false` and changes nothing. |
| S6 | **Unknown labels.** If `v` or `f` is not a node of the storage, `add_edge!` throws an error and changes nothing. |
| S7 | **Shared data.** The storage keeps the data objects that the caller gave. It does not copy them. A change to a mutable part of a data object is visible to all later reads. |
| S8 | **Consistent counts.** `num_variables(s) == length(collect(get_variables(s)))`, and the same for factors. `num_edges(s)` equals the number of `true` results of `add_edge!`. |
| S9 | **Symmetry.** `f in factor_neighbors(s, v)` if and only if `v in variable_neighbors(s, f)`, and if and only if `has_edge(s, v, f)`. |
| S10 | **Type stability.** For concrete `V`, `F`, and `E`, each function returns a type that the compiler can infer. The data functions return exactly `V`, `F`, and `E`. |
| S11 | **Read-only results.** A caller cannot change the storage through the result of a read function. If a caller tries to change the result (for example with `push!`, `sort!`, or `empty!`), the call throws an error, or it changes only a copy. A result can be a view: it can show the nodes and edges that are added after the read. `BipartiteStorage` returns a `ReadOnlyVector`. |
| S12 | **Labels from 1.** The number in a label is 1 or more. Label 0 marks an empty slot of a `ResizableArray` (`unassigned_value`, `src/core/labels.jl`). |
| S13 | **One counter.** The storage numbers the variable and the factor nodes from one shared counter, in the sequence of creation. Thus `node_number` of a node is unique in the storage, and it is larger than the number of each node that was added before it. `filter(predicate, model)` and the plotting extensions use this to give the nodes in the sequence of creation, as 4.9 did. Decision 0021 proposes to remove this invariant. |

## Why the edge order is important (S4)

The sequence of the edges of a factor node is the sequence of its interfaces.
`make_node!` adds the edges of a factor in the sorted sequence of its interfaces.
The variational constraints plugin uses the position of a neighbor as an index in a bit set.
RxInfer uses the sequence when it builds its own factor nodes.
In 4.9, `FactorNodeProperties.neighbors` keeps this sequence.

A storage that sorts the neighbors by vertex ID breaks this invariant.
`SimpleGraph` from Graphs.jl sorts its neighbors. Thus, `BipartiteStorage` keeps a separate ordered list of neighbors for each node.

## Expected complexity

| Operation | Expected complexity |
|---|---|
| `add_variable!`, `add_factor!` | Amortized O(1) |
| `add_edge!`, `has_edge` | O(1) expected, or O(degree) |
| `get_*_data` | O(1) expected |
| `variable_neighbors`, `factor_neighbors` | O(1) to get the iterator, O(degree) to iterate |
| `num_*` | O(1) |

## Save and load

A storage must survive a save and a load with JLD2, if its data types can be saved (decision 0008).
The test for this is `test/model/graph/graph_properties_tests.jl` ("save and load graph"), not the conformance test. It compares the nodes, the edges, the data, the extras, and the context tree.
