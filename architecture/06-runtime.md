# 6. Runtime view

This section shows what occurs when GraphPPL runs.

## The stages from source to graph

| Stage | When | What occurs | Layer |
|---|---|---|---|
| 1. Macro expansion | When Julia loads the model definition | `@model` converts the body of the function into Julia code. That code calls the model-construction API. The macro also defines methods for the model function, for example its interfaces and its `make_node!` method. | DSL |
| 2. Model call | `coin(a = 1.0, b = 1.0)` | The call returns a `ModelGenerator`. The generator keeps the model function, the arguments, the plugins, the strategy, the storage type, and the source code. It creates no graph yet. | Generator |
| 3. Model creation | `create_model(generator)` | GraphPPL makes the node data schema from the plugins. Then it creates an empty storage and a root context. A callback can add data variables. Then GraphPPL runs the generated code of the model. | Generator, model construction |
| 4. Graph construction | During stage 3 | Each `~` statement calls `make_node!`. Each new variable name calls `get_or_create!`. These functions add nodes and edges to the storage and add names to the context. Plugins add data to each new node and edge. | Model construction, plugins |
| 5. Post-processing | At the end of stage 3 | Each plugin can process the complete model, for example to apply variational constraints. | Plugins |

A submodel is a model that another model calls with `~`.
For a submodel, stage 4 creates a child context and runs the code of the submodel in that child context.
Thus, the contexts make a tree that has the same shape as the nested model calls.

## Scenario: model creation

```mermaid
sequenceDiagram
    actor caller as Caller (user or RxInfer)
    participant gen as ModelGenerator
    participant cm as create_model
    participant model as Model (write functions)
    participant storage as AbstractGraphStorage
    participant body as Generated model code
    participant plugins as Plugins

    caller->>gen: coin(a = 1.0, b = 1.0)
    caller->>cm: create_model(generator) do model, context ... end
    cm->>plugins: variable_fields, factor_fields, edge_fields
    cm->>storage: create an empty storage with the data types of the schema
    cm->>cm: create the root context
    cm->>caller: callback(model, context)
    caller-->>cm: data labels, for example (y = data_label(...),)
    cm->>body: run with the interfaces (fixed arguments and data labels)
    loop each statement in the body
        body->>model: add nodes and edges (through make_node! and get_or_create!)
        model->>storage: add_variable!, add_factor!, add_edge!
        model->>plugins: hooks for each new node and edge (after the storage write)
    end
    cm->>model: add_toplevel_model! ends
    model->>plugins: the hook for the complete model (on_model!)
    cm-->>caller: model
```

## Scenarios of model construction

The scenarios for single statements are in [`05-building-blocks/model-construction.md`](05-building-blocks/model-construction.md), section "Scenarios". Each scenario gives the sequence of calls and the test that checks it.

- One `~` statement with an atomic stochastic node, for example `x ~ Normal(μ, 1.0)`.
- One `~` statement with a deterministic node and folding, for example `x ~ Normal(f(1.0), 1.0)`.
- A submodel call, for example `y ~ submodel(x = x)`, with a `VariableRef` that becomes a vector in the submodel.
- A broadcast statement, for example `y .~ Normal(x, 1.0)`.
- A data label with an external collection.
- A multi-output submodel call, for example `(a, b) ~ submodel(x = x)`.

In each scenario, the plugin hooks run at each write to the storage, before the context gets the new name ([`05-building-blocks/plugins.md`](05-building-blocks/plugins.md)).
