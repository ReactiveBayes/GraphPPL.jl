# Plugin system

While `GraphPPL` is strategy agnostic, specific inference packages might require additional functionality or data saved in nodes. To accommodate these needs, `GraphPPL` exposes a plugin system that allows users to extend the functionality of the package. Plugins allow the core package to remain lightweight, as well as allowing package-specific functionality. For example, a node does not need to know by which line of code it was originally created. As an example, for debugging purposes, it might be useful to save this information in the node. `GraphPPL` [implements](@ref plugins-node-created-by) a plugin that, when enabled on a model, saves this information in every node. This allows for useful debugging, while switching this functionality off when not needed saves the memory footprint of the model.

## Creating a plugin

A plugin is any object in a [`GraphPPL.PluginsCollection`](@ref). A plugin type can subtype [`GraphPPL.AbstractPlugin`](@ref), but it does not have to. A plugin does two things:

1. It declares the extra fields that it writes in the node data, with their types.
2. It adds methods to the hooks that it needs. Each hook has a default method that does nothing.

```@docs
GraphPPL.AbstractPlugin
GraphPPL.variable_fields
GraphPPL.factor_fields
GraphPPL.edge_fields
GraphPPL.on_variable!
GraphPPL.on_factor!
GraphPPL.on_edge!
GraphPPL.on_model!
```

A plugin writes each declared field at most once, with [`GraphPPL.set_extra!`](@ref). A write to a field that no plugin declares is an error. A plugin cannot replace the node data or remove nodes. For example, the plugin below saves the `where { color = ... }` option of each factor node:

```@example plugin-overview
using GraphPPL, Distributions
import GraphPPL: @model

struct ColorPlugin <: GraphPPL.AbstractPlugin end

GraphPPL.factor_fields(::Type{ColorPlugin}) = @NamedTuple{color::Symbol}

function GraphPPL.on_factor!(::ColorPlugin, model, label, options)
    if haskey(options, :color)
        GraphPPL.set_extra!(GraphPPL.get_factor_data(model, label), :color, options[:color])
    end
    return nothing
end

@model function colored_model()
    x ~ Normal(0, 1) where { color = :red }
end

model = GraphPPL.create_model(GraphPPL.with_plugins(colored_model(), GraphPPL.PluginsCollection(ColorPlugin())))
```

```@example plugin-overview
node = GraphPPL.get_factor_node(GraphPPL.get_context(model), Normal, 1)
GraphPPL.get_extra(GraphPPL.get_factor_data(model, node), :color)
```

## Available plugins

The following plugins are available by default in `GraphPPL`:
- [`GraphPPL.VariationalConstraintsPlugin`](@ref): adds [constraints](@ref constraints-specification) to the model that are used in variational inference.
- [`GraphPPL.MetaPlugin`](@ref): adds arbitrary metadata to nodes in the model.
- [`GraphPPL.NodeCreatedByPlugin`](@ref): adds the statement that created the node to each factor node.
- [`GraphPPL.NodeStatementPlugin`](@ref): adds the statement, its line, and its loops to each factor node. The [pictures](@ref visualization) use it.
- [`GraphPPL.NodeTagPlugin`](@ref): allows attaching a `tag` to factor nodes and variable nodes for later inspection.
- [`GraphPPL.NodeIdPlugin`](@ref): allows attaching a unique `id` to factor nodes and variable nodes for later inspection.

## Using a plugin

To use a plugin, call the [`GraphPPL.with_plugins`](@ref) function when constructing a model.

The `PluginsCollection` is a collection of plugins that will be applied to the model. The model calls the hooks of the plugins in the order of the plugins in the collection.

## Reference

```@docs
GraphPPL.PluginsCollection
GraphPPL.add_plugin
```
