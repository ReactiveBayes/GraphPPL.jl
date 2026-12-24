# 0019: A new visualization, built from the ground up

- Status: accepted, done. The section "Open" lists the rest.
- Date: 2026-12-11, revised 2026-12-24

## Context

GraphPPL 4.x has two extensions, for GraphViz and for GraphPlot. They draw each node of the graph.
Of the 63 notebooks in RxInferExamples.jl, one uses GraphViz. The course lists it only as a dependency.

A drawing of each node is not useful for a model with 1000 observations. The main problem is what to draw, not which package draws it.

## Decision

- `@model` makes one `StatementInfo` for each statement at macro expansion: the code, the file and line, and the headers of the loops around it. `NodeStatementPlugin` keeps it on the factor nodes. The checks of decision 0017 use the same data to name a statement.
- `model_view(model)` puts the nodes of one statement together. The size of the view depends on the number of statements, not on the size of the model. A state space model with 100 000 steps is drawn in 0.44 s.
- A loop is drawn as one step. A first version had one node `x[1:100]`, and the recursion of a state space model was not visible. Now `x[1]`, `x[t - 1]`, and `x[t]` are different nodes. An input is of an earlier step if it closes a cycle of the groups, and an earlier pass of the loop made the variable. This also works for `x[t + 1] ~ f(x[t])`, for a second-order recursion, for two variables in one recursion, and through submodels.
- Time goes from the left to the right, and the generative model goes from the top to the bottom.
- `GraphPPL.visualize(model)` gives the view. It is public and not exported. `visualize_model` of RxInfer starts from it. `add_link!` adds an arrow that is not an edge of the graph, and `add_mark!` marks a node and gives it a text.
  All renderers show both, and they do not change the layout of the model. RxInfer uses them for the automatic updates and for the results of `check_model` and `check_loops`.
- The code has one shared structure and one file for each step: `model_view.jl` (the view), `layout.jl` (positions, without a format), and the renderers `svg.jl`, `mermaid.jl`, and `text.jl`. `display.jl` connects them to `show`.
- `add_note!` puts a tag next to a node, with its own space in the layout. GraphPPL makes the tags of the form constraints, and RxInfer those of the algorithms that are not the default of their node. A first version had the text inside the node, which mixed the model with the choices for inference. A group whose steps have different notes shows the count of each.
- The view keeps the clusters of the constraints (`clusters.jl`). Each factor of the model stores its clusters, and a node of the view has them only if all its factors have the same clusters. A step that has another input, such as `x0` in place of `x[t - 1]`, is not a difference. If the clusters do differ, the view keeps each case with its count: a wrong area is worse than no area.
  The SVG draws areas around the variables that stay joint, and factors that are cut into their clusters as a second drawing behind a button. The text lists the clusters. Constraints that separate nothing leave the picture as it is.
- SVG is the main renderer. It needs no JavaScript and no network connection. `html.jl` puts the same SVG in a window with zoom, move, and highlight of the connections of a node, for Pluto, Jupyter, and Documenter. The window can download the complete picture as an SVG file, and it follows the light or dark mode of the page. Its script has no dependency. Without scripts, the page shows the plain picture. Mermaid is an export for Markdown pages.
- A constant of a factor is a short text. A large array shows its size, for example `1000×1000 matrix`, and never its numbers.
- The picture is the default in notebooks. `GRAPHPPL_DISPLAY_MODEL=false` disables it. `infer` of RxInfer does not show a picture: `visualize_model` and `result.model.structure` do.

### Renderers

| Option | For | Against |
|---|---|---|
| Mermaid text | No Julia dependency. GitHub shows it. Subgraphs and styles exist. | Needs JavaScript in the notebook. Default limits: 50 000 characters of text, 5000 edges (version 13). Little control of the layout. |
| GraphMakie | Native Julia. Own layout positions, marker shapes, hover and drag. | A heavy dependency for students. Interaction needs GLMakie. |
| Own SVG or HTML | Full control, small, good in Pluto. | We must write and maintain a layout. |
| GraphViz | Good layered layouts. | The present state, which we want to leave. |

The choice is our own SVG, with Mermaid as an export.
A renderer knows nothing about `Model`. Thus another renderer, for example a GraphMakie extension for experts, does not change the view.

## Open

- A model without data, for example `coin()`, has no graph. Can it show a sketch of its statements only?
- A submodel is in the tooltip and the text. It has no box that opens and closes.
- A filter predicate, or the neighborhood of a node, could select a part of the model.
- A form constraint on a range (`q(x[1:2]) :: …`) or on more than one variable (`q(x, y) :: …`) is not supported. The error gives the alternative.
- A statement whose clusters differ between the steps of a loop has a mark and a list in the text, but no areas.
- Text for the inspection of a model: `summary(model)` with the tree of the submodels, and a function that gives all extras of a node (4.x has `getextra(nodedata)`).
- An option of `@model` to disable the picture.
- The picture was tested in Chrome and in Documenter pages, but not in a live Pluto or Jupyter notebook.

## Consequences

- The GraphViz and GraphPlot extensions and their tests are removed.
- Documenter shows an output above `example_size_threshold` (8 KiB by default) as a static image. The documentation of GraphPPL and RxInfer sets a larger value.
- Tests check the view as data. A renderer needs only a small test.
