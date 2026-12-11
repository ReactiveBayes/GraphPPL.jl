"""
    PluginsCollection(plugins...)

A collection of plugins. The model runs the hooks of the plugins in the sequence of the collection.
The type of the collection holds the types of the plugins, so that the schema of the node data is known to the compiler.
"""
struct PluginsCollection{T <: Tuple}
    collection::T
end

PluginsCollection() = PluginsCollection(())
PluginsCollection(plugin, plugins...) = PluginsCollection((plugin, plugins...))

Base.isempty(collection::PluginsCollection) = isempty(collection.collection)
Base.iterate(collection::PluginsCollection) = iterate(collection.collection)
Base.iterate(collection::PluginsCollection, state) = iterate(collection.collection, state)
Base.length(collection::PluginsCollection) = length(collection.collection)

Base.:(+)(left::PluginsCollection, right) = add_plugin(left, right)
Base.:(+)(left::PluginsCollection, right::PluginsCollection) = PluginsCollection((left.collection..., right.collection...))

"""
    add_plugin(collection::PluginsCollection, plugin)

Returns a new collection with `plugin` at the end.
"""
add_plugin(collection::PluginsCollection, plugin) = PluginsCollection((collection.collection..., plugin))

"The tuple type of the plugin types in a collection type."
plugin_types(::Type{PluginsCollection{T}}) where {T} = T

# `foreach` over a tuple unrolls, so each call has a known plugin type.
run_on_variable!(plugins::PluginsCollection, model, label, options) = foreach(p -> on_variable!(p, model, label, options), plugins.collection)
run_on_factor!(plugins::PluginsCollection, model, label, options) = foreach(p -> on_factor!(p, model, label, options), plugins.collection)
run_on_edge!(plugins::PluginsCollection, model, variable, factor) = foreach(p -> on_edge!(p, model, variable, factor), plugins.collection)
run_on_model!(plugins::PluginsCollection, model) = foreach(p -> on_model!(p, model), plugins.collection)
