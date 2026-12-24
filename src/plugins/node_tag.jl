"""
    NodeTagPlugin

A plugin that adds a `tag` extra field to each node (factor or variable) that has the option `tag`.
This field can be used to find a node given its `tag` with the `GraphPPL.by_node_tag` filter.
"""
struct NodeTagPlugin <: AbstractPlugin end

variable_fields(::Type{NodeTagPlugin}) = @NamedTuple{tag::Any}
factor_fields(::Type{NodeTagPlugin}) = @NamedTuple{tag::Any}

function on_variable!(::NodeTagPlugin, model, label::VariableNodeLabel, options)
    if haskey(options, :tag)
        set_extra!(get_variable_data(model, label), :tag, options[:tag])
    end
    return nothing
end

function on_factor!(::NodeTagPlugin, model, label::FactorNodeLabel, options)
    if haskey(options, :tag)
        set_extra!(get_factor_data(model, label), :tag, options[:tag])
    end
    return nothing
end

struct FilterByTag <: AbstractModelFilterPredicate
    tag
end

"""
    by_node_tag(tag)

A filter predicate that can be used to find a node given its `tag` in a model.
"""
by_node_tag(tag) = FilterByTag(tag)

apply(predicate::FilterByTag, model, label::VariableNodeLabel) = has_tag(get_variable_data(model, label), predicate.tag)
apply(predicate::FilterByTag, model, label::FactorNodeLabel) = has_tag(get_factor_data(model, label), predicate.tag)
apply(::FilterByTag, model, something) = false

has_tag(data, tag) = has_extra(data, :tag) && isequal(get_extra(data, :tag), tag)
