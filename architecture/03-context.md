# 3. Context and scope

This section shows GraphPPL and the systems around it (C4 level 1).

```mermaid
flowchart LR
    author([Model author])
    rxinfer[RxInfer<br/>inference package]
    reactivemp[ReactiveMP<br/>message passing]
    graphppl[[GraphPPL<br/>model language and factor graph]]
    bfg[BipartiteFactorGraphs.jl<br/>graph storage]
    ext[GraphViz, plotting,<br/>Distributions, JLD2<br/>package extensions]

    author -- "writes @model functions" --> graphppl
    author -- "calls infer" --> rxinfer
    rxinfer -- "creates models with its strategy and plugins,<br/>reads the factor graph" --> graphppl
    rxinfer -- "builds message passing nodes" --> reactivemp
    graphppl -- "keeps the graph in" --> bfg
    ext -- "extend" --> graphppl
```

## In scope

- The `@model`, `@constraints`, and `@meta` languages.
- The creation of a factor graph from a model call.
- The contexts of models and submodels.
- The plugins of GraphPPL: variational constraints, meta, node ID, node tag, created-by.
- The interfaces for a graph storage, a strategy, and a plugin.
- The visualization of a factor graph, and the save and load of a model.

## Out of scope

- Inference. RxInfer and ReactiveMP do it.
- The meaning of a distribution or a factor. The strategy of the downstream package gives it.

## The interfaces to other systems

| Neighbor | What it gives to GraphPPL | What it gets from GraphPPL |
|---|---|---|
| Model author | `@model` functions, data, constraints, meta | Error messages, a factor graph (for plots) |
| RxInfer | A strategy, plugins, the storage type (optional) | A model: the factor graph, the contexts, and the node data |
| BipartiteFactorGraphs.jl | A bipartite graph with data on the vertices and the edges | Nothing |
| Package extensions | Visualization, save and load | The public API |
