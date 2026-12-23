# 0019: A new visualization, built from the ground up

- Status: accepted, first version done. The marks, the selection of a part, and the removal of the old extensions are open.
- Date: 2026-12-11, revised 2026-12-23

## Context

GraphPPL has two old extensions, for GraphViz and for GraphPlot. They draw each node of the graph.
Of the 49 notebooks in RxInferExamples.jl, one uses GraphViz. The course lists it only as a dependency. The extensions do not have to stay.

A drawing of each node is not useful for a model with 1000 observations. The main problem is what to draw, not which package draws it.

## Result of the prototype

- `@model` makes one `StatementInfo` for each statement at macro expansion: the code, the file and line, and the headers of the loops around it. `NodeStatementPlugin` keeps it on the factor nodes. Decision 0017 can use the same data for the location of an error.
- `model_view(model)` puts the nodes of one statement together. The size of the view depends on the number of statements, not on the size of the model. A state space model with 100 000 steps is drawn in 0.44 s.
- A loop is drawn as one step. A first version had one node `x[1:100]`, and the recursion of a state space model was not visible. Now `x[1]`, `x[t - 1]`, and `x[t]` are different nodes. An input is of an earlier step if it closes a cycle of the groups, and an earlier pass of the loop made the variable. This also works for `x[t + 1] ~ f(x[t])`, for a second-order recursion, for two variables in one recursion, and through submodels.
- Time goes from the left to the right, and the generative model goes from the top to the bottom.
- `visualize(model)` gives the view, and other packages extend it. `add_link!` adds an arrow that is not an edge of the graph, and `add_mark!` marks a node and gives it a text.
  All renderers show both, and they do not change the layout of the model. RxInfer uses them for the automatic updates and for the results of `check` and `check_loops`.
- The code has one shared structure and one file for each step: `model_view.jl` (the view), `layout.jl` (positions, without a format), and the renderers `svg.jl`, `mermaid.jl`, and `text.jl`. `display.jl` connects them to `show`.
- SVG is the main renderer. It needs no JavaScript and no network connection. `html.jl` puts the same SVG in a window with zoom, move, and highlight of the connections of a node, for Pluto, Jupyter, and Documenter. Its script is about 30 lines and has no dependency. Without scripts, the page shows the plain picture. Mermaid is an export for Markdown pages.
- The picture is the default in notebooks. `GRAPHPPL_DISPLAY_MODEL=false` disables it. An option of `@model` is open.

## Design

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

The choice is our own SVG, with Mermaid as an export.
Add a GraphMakie extension for experts later. The view does not change when a renderer changes.

### Inspection as text

- `summary(model)` prints the tree of the submodels with counts.
- `extras(data)` iterates over the declared extras of a node. It replaces the 4.9 `getextra(nodedata)`.

## Open questions

- A model without data, for example `coin()`, has no graph. Can it show a picture of its statements only?
- Dark themes: the picture has a white background now.
- Submodels are in the tooltip and the text, but have no box.

## Consequences

- The GraphViz and GraphPlot extensions and their tests are removed (2026-12-23).
- Tests check the view as data. A renderer needs only a small test.
