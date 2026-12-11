# ["Created by" plugin](@id plugins-node-created-by)

The `@model` macro is capable of saving arbitrary extra metadata information for individual factor nodes upon creation. 
This feature is used by various plugins, one of which is [`GraphPPL.NodeCreatedByPlugin`](@ref).

```@docs
GraphPPL.NodeCreatedByPlugin
```

This plugin saves the expression that has been used to create a particular factor node, which can later be queried, for example, for debugging purposes. 
Here's how it works:

```@example plugins-created-by-example
using GraphPPL, Distributions, Test #hide
import GraphPPL: @model #hide

@model function probabilistic_model()
    x ~ Beta(1, 1)
    for i in 1:10
        y[i] ~ Normal(x, 1)
    end
end

model = GraphPPL.create_model(
    GraphPPL.with_plugins(
        probabilistic_model(),
        GraphPPL.PluginsCollection(GraphPPL.NodeCreatedByPlugin())
    )
)
nothing #hide
```

We can now read the `:created_by` extra field for each individual node to see the expression that has created it.
To do that we need to call [`GraphPPL.get_extra`](@ref) on the [`GraphPPL.FactorNodeData`](@ref) of a node with the `:created_by` as the key.

```@example plugins-created-by-example
for label in GraphPPL.get_factors(model)
    nodedata = GraphPPL.get_factor_data(model, label)
    println("Node ", label, " has been created by ", GraphPPL.get_extra(nodedata, :created_by))
end
ctx = GraphPPL.get_context(model) #hide
@test repr(GraphPPL.get_extra(GraphPPL.get_factor_data(model, GraphPPL.get_factor_node(ctx, Beta, 1)), :created_by)) == "x ~ Beta(1, 1)" #hide
@test all(repr(GraphPPL.get_extra(GraphPPL.get_factor_data(model, GraphPPL.get_factor_node(ctx, Normal, i)), :created_by)) == "y[i] ~ Normal(x, 1)" for i in 1:10) #hide
nothing #hide
```

The nodes correctly identify the expressions, which have created them.

