# Model and generator

- Concrete types: `Model{S, T, P, X}`, `ModelGenerator`
- Decisions: 0003, 0004, 0008, 0010, 0011
- Uses: [`graph-storage.md`](graph-storage.md), [`context.md`](context.md), [`node-data.md`](node-data.md), [`strategy.md`](strategy.md), [`plugins.md`](plugins.md)
- Source: `src/model/model.jl`, `src/generators/model_generator.jl`, `src/plugins/plugins_collection.jl` (runs the hooks)
- Tests: M1, M3, M4, M6, M7 in `test/model/model_invariants_tests.jl` (each test item has the ID in its name); M2 and M5 in `test/plugins_collection_tests.jl`; M4 also in `test/graph_construction_tests.jl` ("Node arguments must be unique", "The duplicate edge error names the variable and the factor").

## Responsibility

`Model` connects the parts of one factor graph.
It holds the graph storage, the root context, the strategy, the plugins, and the source code.

`Model` is the only path to write to the graph.
Each write sends the data to the storage, and then runs the plugin hooks.
Thus, the storage knows nothing about plugins (rule 3 of the dependency rule).

`ModelGenerator` keeps a model function, its fixed arguments, and the configuration of the model.
`create_model` makes a `Model` from a generator.

## The type

```julia
struct Model{S <: AbstractGraphStorage, T <: AbstractStrategy, P <: PluginsCollection, X}
    storage::S
    context::Context
    strategy::T
    plugins::P
    source::X
end
```

| Parameter | Meaning |
|---|---|
| `S` | The concrete storage type, for example `BipartiteStorage{V, F, E}`. `V`, `F`, and `E` come from the plugins (decision 0004). |
| `T` | The strategy, for example `DefaultStrategy`. |
| `P` | The plugins, a `PluginsCollection{Tuple{...}}`. |
| `X` | The source code of the model, or `Nothing`. |

`Context` is one concrete type (decision 0002). There is no `AbstractModel` (decision 0011).

## The generator

| Function | Returns | Description |
|---|---|---|
| `ModelGenerator(f, kwargs)` | `ModelGenerator` | The `@model` macro makes this when the user calls `f(; kwargs...)`. |
| `with_plugins(g, plugins)` | `ModelGenerator` | Adds plugins to the plugins of `g`. |
| `with_strategy(g, strategy)` | `ModelGenerator` | Replaces the strategy. The default comes from `default_strategy(f)`. |
| `with_storage(g, S)` | `ModelGenerator` | Replaces the storage type. The default is `BipartiteStorage` (decision 0003). |
| `with_source(g, source)` | `ModelGenerator` | Replaces the source code. |
| `create_model(g)` | `Model` | Makes the model. |
| `create_model(callback, g)` | `Model` | Makes the model. `callback(model, context)` returns a `NamedTuple` of more arguments for `f`. |
| `Model(S, strategy, plugins, source, fform = identity)` | `Model` | Steps 1 to 3 below: an empty model. The root context gets the functional form `fform`. The model-construction tests use it. |

`with_backend` and `get_model_type` go away (decisions 0003 and 0009).

## Model creation

`create_model(callback, g)` does these steps:

1. Get the node data types `V`, `F`, and `E` from the plugins of `g` (`node-data.md`).
   If two plugins declare the same key, throw an error.
2. Make an empty storage: `create_storage(S, V, F, E)`.
3. Make the root context `Context(model function)` and the `Model`. As in 4.9, the root context has the model function as its functional form.
4. Call `callback(model, context)`. If the result is not a `NamedTuple`, throw an error.
   If a key of the result is also a fixed argument of `g`, throw an error.
5. Add the top-level model function with all arguments (`add_toplevel_model!`, [`model-construction.md`](model-construction.md)).
6. Run `on_model!` of each plugin, in the sequence of the `PluginsCollection`. `add_toplevel_model!` does this step after step 5, as in 4.9, so a caller that builds a model without `create_model` also gets it.
7. Return the model.

## Write functions

Only the model-construction layer calls these functions.

| Function | Returns | Description |
|---|---|---|
| `add_variable!(m, data::V, options)` | `VariableNodeLabel` | Adds the variable node to the storage. Then runs `on_variable!` of each plugin with the node creation `options`. |
| `add_factor!(m, data::F, options)` | `FactorNodeLabel` | Adds the factor node to the storage. Then runs `on_factor!` of each plugin, with the node creation `options`. |
| `add_edge!(m, v, f, data::E)` | `Nothing` | Throws an error if the edge exists (see M4). Adds the edge to the storage. Then runs `on_edge!` of each plugin. |

## Read functions

| Function | Returns |
|---|---|
| `get_storage(m)` | `S` |
| `get_context(m)` | `Context` (the root context) |
| `get_strategy(m)` | `T` |
| `get_plugins(m)` | `P` |
| `get_source(m)` | `X` |
| `variable_data_type(m)`, `factor_data_type(m)`, `edge_data_type(m)` | The node data types of the storage |

`Model` also forwards the read functions of the storage contract:
`get_variable_data`, `get_factor_data`, `get_edge_data`, `has_edge`, `get_variables`, `get_factors`,
`variable_neighbors`, `factor_neighbors`, `num_variables`, `num_factors`, and `num_edges`.
`Model` does not forward `add_variable!`, `add_factor!`, or `add_edge!` without the hooks.

`Model` does not implement the 4.9 read functions `model[label]`, `nv`, `ne`, `degree`, `neighbors`, `labels`, and `edges` (decision 0013).
Decision 0013 maps each of them to a read function of the storage contract.

## Invariants

| ID | Invariant |
|---|---|
| M1 | **One write path.** Each node and each edge in the storage came from a write function of the model. |
| M2 | **Hooks run once.** For each write, each plugin runs the matching hook one time. The hooks run in the sequence of the `PluginsCollection`, after the storage has the new element. |
| M3 | **Data stays in place.** A hook changes only the extras of the data, in place. The data object in the storage, and its type, do not change. |
| M4 | **No duplicate edges.** If the edge from `v` to `f` exists, `add_edge!` throws an error that tells the user to make all arguments of `~` unique. The storage does not change, and the hooks do not run. This is the 4.9 behavior. The error names the variable (`x[2]`) and the functional form of the factor, not the labels. The nodes and edges that the statement added before the error stay (decision 0020). |
| M5 | **Model hooks run once.** `add_toplevel_model!` (and thus `create_model`) runs `on_model!` of each plugin one time, after step 5. |
| M6 | **Type stability.** If the generator has concrete type parameters, `create_model(g)` returns a concrete `Model` type, and the compiler infers it. Each read function returns a concrete type when the matching storage function does. |
| M7 | **No shared state.** Two calls of `create_model` on one generator give two independent models. |

## Save and load

`savegraph(file, m)` and `loadgraph(file, Model)` are in the JLD2 extension (decision 0008). These are the 4.9 names.
As in 4.9, the file holds the complete model: the storage, the context, the strategy, the plugins, and the source code.
A loaded model is equal to the saved model (decision 0008, point 3).

## Open points

- None at this time. The hooks are in decision 0010 (revised).
