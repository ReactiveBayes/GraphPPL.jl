include("meta_engine.jl")
include("meta_macro.jl")

"""
    MetaPlugin(meta)

A plugin that adds meta information to the nodes of the model.
The plugin declares the extra field `meta` for variable nodes and factor nodes.
A `NamedTuple` meta object can also write other keys, but only keys that another plugin in the model declares.
"""
struct MetaPlugin{M} <: AbstractPlugin
    meta::M
end

const EmptyMeta = @meta begin end

MetaPlugin() = MetaPlugin(EmptyMeta)
MetaPlugin(::Nothing) = MetaPlugin(EmptyMeta)

variable_fields(::Type{<:MetaPlugin}) = @NamedTuple{meta::Any}
factor_fields(::Type{<:MetaPlugin}) = @NamedTuple{meta::Any}

# The option `where { meta = ... }` of a statement.
function on_factor!(::MetaPlugin, model, label::FactorNodeLabel, options)
    if haskey(options, :meta)
        set_extra!(get_factor_data(model, label), :meta, options[:meta])
    end
    return nothing
end

function on_model!(plugin::MetaPlugin, model)
    apply_meta!(model, plugin.meta)
    return nothing
end
