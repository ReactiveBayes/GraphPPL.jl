# 5. Building block view

This section shows the layers of GraphPPL (C4 levels 2 and 3).
Each layer has its own contract file in this folder.

## The layers

```mermaid
flowchart TB
    dsl["DSL<br/>@model, @constraints, @meta<br/><i>generate calls to the runtime API</i>"]
    gen["Model and generator<br/>Model, ModelGenerator, create_model"]
    mc["Model construction<br/>make_node!, get_or_create!, VariableRef,<br/>ProxyLabel, anonymous variables, submodels"]
    ctx["Context<br/><i>concrete type</i>"]
    storage{{"AbstractGraphStorage<br/><i>storage interface</i>"}}
    strategy{{"AbstractStrategy<br/><i>strategy interface</i>"}}
    plugin{{"Plugin hooks<br/><i>AbstractPlugin is optional</i>"}}
    bip["BipartiteStorage<br/><i>other storages are possible</i>"]
    defs["DefaultStrategy<br/>RxInfer strategy"]
    plugs["constraints, meta, node ID,<br/>node tag, created-by, statement, RxInfer plugins"]
    data["Node data<br/>variable, factor, edge data,<br/>labels, typed extras"]

    dsl --> gen --> mc
    mc --> ctx
    mc --> storage
    mc --> strategy
    mc --> plugin
    bip -. implements .-> storage
    defs -. implements .-> strategy
    plugs -. implements .-> plugin
    ctx --> data
    bip --> data
```

A solid arrow means "uses". A dotted arrow means "implements".
A hexagon is an abstract type.

| Layer | Responsibility | Implemented by | Contract |
|---|---|---|---|
| DSL | Converts model syntax into calls to the model-construction API. | GraphPPL | [`dsl.md`](dsl.md) |
| Model and generator | `Model` holds the storage, the root context, the strategy, the plugins, and the source code. `ModelGenerator` keeps the model call and its configuration. `create_model` starts model creation. | GraphPPL | [`model.md`](model.md) |
| Model construction | Applies the semantics of `~`, `:=`, indices, submodels, and data. Decides which nodes to create. | GraphPPL | [`model-construction.md`](model-construction.md) |
| Context | Keeps the names and the hierarchy of each model and submodel call. | GraphPPL (one concrete type) | [`context.md`](context.md) |
| Graph storage | Keeps the nodes, the edges, and their data. Answers queries about the graph. | `BipartiteStorage`. Another package can add its own. | [`graph-storage.md`](graph-storage.md) |
| Strategy | Tells how to interpret a functional form: atomic or composite, stochastic or deterministic, interfaces, aliases. | `DefaultStrategy`, and downstream packages (RxInfer) | [`strategy.md`](strategy.md) |
| Plugins | Declare the extra fields that they need. Add data to nodes and edges, and process the complete model. | Built-in plugins, and downstream packages | [`plugins.md`](plugins.md) |
| Node data | Records for variables, factors, and edges. Each record has a typed store for extra data. The plugins declare the keys of that store. | GraphPPL | [`node-data.md`](node-data.md) |

The extensions (Distributions, JLD2) are clients of the public API.
They are not a layer.
[`public-api.md`](public-api.md) lists the names that downstream packages can use.

## The dependency rule

1. A layer can use the layers below it. A layer must not use the layers above it.
2. The model-construction layer must use the graph storage only through `AbstractGraphStorage`.
   It must not read the fields of a storage implementation (for example `model.graph`).
3. A storage implementation must not know about contexts, strategies, plugins, or the DSL.
4. The strategy tells how to interpret nodes. It must not choose the graph storage.
   The caller chooses the storage at `create_model` (decision 0003).
5. A plugin must use the public API of the model, the context, and the node data.
   It must not use internal functions of the model-construction layer.
6. Generated code from the macros must call only functions that the DSL contract lists.

## Where each layer is in the source tree

| Layer | Folder |
|---|---|
| DSL | `src/dsl/`, `src/plugins/*/..._macro.jl` |
| Model and generator | `src/model/`, `src/generators/` |
| Model construction | `src/operations/`, `src/core/` |
| Context | `src/context/context.jl` |
| Graph storage interface | `src/storage/graph_storage_interface.jl` |
| Graph storage implementation | `src/storage/bipartite_storage.jl` |
| Strategy | `src/interfaces/nodestrategy_interface.jl`, `src/strategies/` |
| Plugins | `src/interfaces/plugins_interface.jl`, `src/plugins/` |
| Node data | `src/nodedata/` |

Two parts are not layers, because no layer needs them to create a model:

| Part | Folder | Uses |
|---|---|---|
| Pictures (decision 0019) | `src/visualization/` | The public reads of the model |
| Error explanations (decision 0017) | `src/core/model_errors.jl`, `src/core/statement.jl` | The generator, and the backtrace of the error. `create_model` calls it only after an error. |
