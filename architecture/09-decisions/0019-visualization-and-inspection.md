# 0019: A new visualization, built from the ground up

- Status: proposed (the replacement of the old extensions is agreed, the renderer is open)
- Date: 2026-12-11, revised 2026-12-23

## Context

GraphPPL has two old extensions, for GraphViz and for GraphPlot. They draw each node of the graph.
Of the 49 notebooks in RxInferExamples.jl, one uses GraphViz. The course lists it only as a dependency. The extensions do not have to stay.

A drawing of each node is not useful for a model with 1000 observations. The main problem is what to draw, not which package draws it.

## Proposal

### Two layers

1. A **view**, in GraphPPL, without a plotting dependency. It is plain data: groups, nodes, edges, and marks. It is made from the public reads.
2. **Renderers** that draw a view. A renderer knows nothing about `Model`.

### The view

- Repeated nodes collapse: `y[1:100]` is one node with a count (a plate).
- Observed variables, random variables, constants, and deterministic nodes look different.
- A submodel is one box that can be opened.
- A filter predicate, or the neighborhood of a node, selects a part of the model.
- Marks show the issues of `check(model)` (decision 0017) and the clusters of the constraints.

### Renderers

| Option | For | Against |
|---|---|---|
| Mermaid text | No Julia dependency. GitHub shows it. Subgraphs and styles exist. | Needs JavaScript in the notebook. Default limits: 50 000 characters of text, 5000 edges (version 13). Little control of the layout. |
| GraphMakie | Native Julia. Own layout positions, marker shapes, hover and drag. | A heavy dependency for students. Interaction needs GLMakie. |
| Own SVG or HTML | Full control, small, good in Pluto. | We must write and maintain a layout. |
| GraphViz | Good layered layouts. | The present state, which we want to leave. |

Recommendation: start with the view and a Mermaid renderer, because it is small and fits Pluto and the documentation.
Add a GraphMakie extension for experts later. The view does not change when a renderer changes.

### Inspection as text

- `summary(model)` prints the tree of the submodels with counts.
- `extras(data)` iterates over the declared extras of a node. It replaces the 4.9 `getextra(nodedata)`.

## Open questions

- Does Mermaid give a good picture of the course models? Make a prototype with a coin model, a state space model, and a mixture model first.
- Does Pluto work without a network connection? The JavaScript file must then come with a package.

## Consequences

- The GraphViz and GraphPlot extensions, their tests, and `docs/src/visualization.md` go away when the new visualization is ready, not before.
- Tests check the view as data. A renderer needs only a small test.
