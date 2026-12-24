# 3. Context and scope

This section shows GraphPPL and the systems around it (C4 level 1).

```mermaid
flowchart LR
    author([Model author])
    rxinfer[RxInfer<br/>inference package]
    reactivemp[ReactiveMP<br/>message passing]
    graphppl[[GraphPPL<br/>model language and factor graph]]
    ext[Distributions, JLD2<br/>package extensions]

    author -- "writes @model functions" --> graphppl
    author -- "calls infer" --> rxinfer
    rxinfer -- "creates models with its strategy and plugins,<br/>reads the factor graph" --> graphppl
    rxinfer -- "builds message passing nodes" --> reactivemp
    ext -- "extend" --> graphppl
```

## In scope

- The `@model`, `@constraints`, and `@meta` languages.
- The creation of a factor graph from a model call.
- The contexts of models and submodels.
- The plugins of GraphPPL: variational constraints, meta, node ID, node tag, created-by, statement.
- The interfaces for a graph storage, a strategy, and a plugin.
- The picture of a model, and the save and load of a model.
- The errors for mistakes in a model specification.

## Out of scope

- Knowledge of rules and conjugate priors. RxInfer has it, and also `check_model` and `check_loops` (decision 0017).
- Inference. RxInfer and ReactiveMP do it.
- The meaning of a distribution or a factor. The strategy of the downstream package gives it.
- A change of a graph after its creation. A model is created again (decisions 0007 and 0016).

Section 11 lists the known limitations of the parts that are in scope.

## The interfaces to other systems

| Neighbor | What it gives to GraphPPL | What it gets from GraphPPL |
|---|---|---|
| Model author | `@model` functions, data, constraints, meta | Error messages, a picture of the model |
| RxInfer | A strategy, plugins, the storage type (optional) | A model: the factor graph, the contexts, and the node data |
| Package extensions | Names of distributions (Distributions), save and load (JLD2) | The public API |
