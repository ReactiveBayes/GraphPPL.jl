# [Visualization](@id visualization)

A model shows itself as an interactive picture in Pluto, in Jupyter, and on a documentation page, and as text in the terminal.
No other package is necessary. Drag the picture to move it, and zoom with the buttons, with a double click, or with Ctrl (⌘ on a Mac) and the scroll wheel. The button "↓ SVG" downloads the complete picture as an SVG file. The picture follows the light or dark mode of the page, and the file has the colors of the light mode.

!!! note
    Documenter shows an output of an `@example` block that is larger than 8 KiB as a static image. Set `example_size_threshold` in `Documenter.HTML` to a larger value, for example `200 * 1024`, to keep the pictures of large models interactive. A page with many pictures can also need a larger `size_threshold`.

Point at a node to see only its connections:

```@example visualization
using GraphPPL, Distributions
import GraphPPL: @model, visualize

@model function state_space(y)
    τ ~ Gamma(1.0, 1.0)
    x[1] ~ Normal(0.0, 100.0)
    y[1] ~ Normal(x[1], τ)
    for t in 2:length(y)
        x[t] ~ Normal(x[t - 1], 1.0)
        y[t] ~ Normal(x[t], τ)
    end
end

visualize(state_space(); y = rand(100))
```

`visualize(generator; data...)` makes the model with this data and does not run inference. RxInfer shows the same picture for its models.

- A blue box is a factor. Its constants are in the box. A large array shows only its size, for example `1000×1000 matrix`.
- A white node is a random variable, and a gray node is data. A small circle is the result of a nested call.
- A purple box is a loop. It shows one step of the loop, so the picture has the same size for 100 and for 100 000 steps.
- A dashed node is a variable of an earlier step. The dashed arrows show where it comes from: the first step, or the step before.
  Time goes from the left to the right.

## A submodel

The nodes of a submodel have the name of the submodel in their description. Point at a node to see it:

```@example visualization
@model function noisy(out, in)
    σ ~ Gamma(1.0, 1.0)
    out ~ Normal(in, σ)
end

@model function sensors(y)
    x ~ Normal(0.0, 1.0)
    for i in eachindex(y)
        y[i] ~ noisy(in = x)
    end
end

visualize(sensors(); y = rand(10))
```

## A model from `create_model`

The result of [`GraphPPL.create_model`](@ref) shows the same picture. The [`GraphPPL.NodeStatementPlugin`](@ref) keeps the statement and the loops of each factor node.
Without this plugin the picture has no loop boxes. [`GraphPPL.with_statements`](@ref) adds it to a generator:

```@example visualization
@model function coin(a, b)
    θ ~ Beta(a, b)
end

GraphPPL.create_model(GraphPPL.with_statements(coin(a = 1, b = 2)))
```

## [Constraints](@id visualization-constraints)

With `constraints`, the picture also shows which variables stay joint. Here the states `x` stay together, and `τ` is apart:

```@example visualization
import GraphPPL: @constraints

@model function random_walk(y)
    τ ~ Gamma(1.0, 1.0)
    x[1] ~ Normal(0.0, 100.0)
    y[1] ~ Normal(x[1], 1.0)
    for t in 2:length(y)
        x[t] ~ Normal(x[t - 1], τ)
        y[t] ~ Normal(x[t], 1.0)
    end
end

structured = @constraints begin
    q(x, τ) = q(x)q(τ)
end

visualize(random_walk(); constraints = structured, y = rand(100))
```

- A colored area holds the variables that stay joint. Areas of the same variable have the same color.
- A dashed arrow with a cut goes to a variable that is alone in its cluster, while the factor has other clusters.
- The button "Clusters" cuts each factor into its clusters. "Areas" goes back.

With `MeanField()`, also the states are apart from each other:

```@example visualization
visualize(random_walk(); constraints = MeanField(), y = rand(100))
```

The text lists the clusters under each statement:

```@example visualization
show(stdout, MIME"text/plain"(), visualize(random_walk(); constraints = structured, y = rand(100)))
```

A model from `create_model` shows its constraints if it has the [`GraphPPL.VariationalConstraintsPlugin`](@ref). If the constraints separate nothing, the picture is the plain structure.

One box stands for all steps of a loop, so the picture has areas only if the clusters are the same in each step. Otherwise it marks the statement and draws no areas for its variables, and the text lists each case with its steps:

```@example visualization
halves = @constraints begin
    q(x, τ) = q(x[1:50])q(x[51:100])q(τ)
end

view = visualize(random_walk(); constraints = halves, y = rand(100))
show(stdout, MIME"text/plain"(), view)
```

A form constraint is a tag next to its variable:

```@example visualization
struct PointEstimate end # an inference package defines the forms

forms = @constraints begin
    q(x, τ) = q(x)q(τ)
    q(τ) :: PointEstimate()
end

visualize(random_walk(); constraints = forms, y = rand(100))
```

If only some steps of a loop have the form constraint, the tag says how many. The Mermaid export shows the form constraints, but not the clusters.

## Options

- The keyword `constraints` of `visualize` is not a data argument. For a model with an argument of this name, use `create_model`.

- The picture is shown only for a model with at most 1 000 000 edges and 80 groups of nodes. `GraphPPL.visualize(model)` has no limit.
- Set the environment variable `GRAPHPPL_DISPLAY_MODEL` to `false` to show only text.

## [Add information to a picture](@id visualization-extend)

An inference package can add its own information to a view. [`GraphPPL.add_link!`](@ref) adds an arrow that is not an edge of the graph,
[`GraphPPL.add_mark!`](@ref) marks a node and gives it a text, and [`GraphPPL.add_note!`](@ref) puts a tag next to a node. The layout keeps space for the tags. All formats show them:

```@example visualization
import GraphPPL: add_link!, add_mark!, add_note!

@model function streaming_coin(y, a, b)
    θ ~ Beta(a, b)
    y ~ Bernoulli(θ)
end

view = visualize(streaming_coin(); y = 1, a = 1.0, b = 1.0)
add_link!(view, :θ, :a, "params(q(θ))")
add_link!(view, :θ, :b, "params(q(θ))")
add_note!(view, :θ, "Beta"; name = "family")
add_mark!(view, :θ, "The posterior is the next prior"; severity = :info)
```

A package can define its own function that starts from [`GraphPPL.visualize`](@ref), adds its information, and returns the view:

```julia
function visualize_model(model::MyModel, updates::MyUpdates)
    view = GraphPPL.visualize(model.graph)
    for update in updates
        GraphPPL.add_link!(view, update.from, update.to, update.text)
    end
    return view
end
```

RxInfer has such a function, `visualize_model`, for the automatic updates of a streaming model and for the algorithms of the nodes. [`GraphPPL.note_text`](@ref) gives the short text of an algorithm or a form constraint, and a package can add methods for its types.

## Export

`visualize` returns a [`GraphPPL.ModelView`](@ref), the data of the picture. Each format is a renderer of this data:

```@example visualization
view = visualize(state_space(); y = rand(100))
show(stdout, MIME"text/plain"(), view)
```

```julia
write("model.svg", repr(MIME"image/svg+xml"(), view)) # an SVG file
write("model.html", repr(MIME"text/html"(), view))    # the interactive picture
write("model.mmd", GraphPPL.mermaid(view))            # a Mermaid flowchart, for example for GitHub
```

```@docs
GraphPPL.visualize
GraphPPL.model_view
GraphPPL.add_link!
GraphPPL.add_mark!
GraphPPL.add_note!
GraphPPL.note_text
GraphPPL.view_node
GraphPPL.ModelView
GraphPPL.mermaid
GraphPPL.layout
GraphPPL.ViewLayout
GraphPPL.display_enabled
GraphPPL.NodeStatementPlugin
GraphPPL.with_statements
GraphPPL.StatementInfo
```
