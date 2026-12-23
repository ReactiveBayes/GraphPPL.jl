# [Node ID plugin](@id plugins-node-id)

GraphPPL provides a built-in plugin to mark factor nodes and variable nodes with a specific ID for later analysis or debugging purposes.

```@docs 
GraphPPL.NodeIdPlugin
```

The plugin sets a field in the node data of every factor node and every variable node that acts as a unique identifier. Here how it works:

```@example plugin-node-id
using GraphPPL, Distributions, Test #hide
import GraphPPL: @model #hide

@model function submodel(y, x, z)
    y ~ Normal(x, z)
end

@model function mainmodel() 
    x ~ Normal(0.0, 1.0)
    z ~ Normal(0.0, 1.0)
    y ~ submodel(x = x, z = z)
end
```

In this example we have created three `Normal` factor nodes and would like to discern between them using only the node data.
To do that, we need to instantiate our model with the [`GraphPPL.NodeIdPlugin`](@ref) plugin.

```@example plugin-node-id
model = GraphPPL.create_model(
    GraphPPL.with_plugins(
        mainmodel(),
        GraphPPL.PluginsCollection(GraphPPL.NodeIdPlugin())
    )
)
```

After, we can fetch all the node ids.

```@example plugin-node-id
labels = collect(GraphPPL.filter_factors(GraphPPL.as_node(), model))
foreach(labels) do label
    println(GraphPPL.get_extra(GraphPPL.get_factor_data(model, label), :id))
end
nothing #hide
```