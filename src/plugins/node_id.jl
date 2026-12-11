"""
    NodeIdPlugin

A plugin that adds an `id` extra field to each variable node and each factor node.
The `id` is unique in the model: it is the number of nodes after the node was added (1, 2, 3, ...),
which is the same value as the 4.9 global counter of the label.
"""
struct NodeIdPlugin <: AbstractPlugin end

variable_fields(::Type{NodeIdPlugin}) = @NamedTuple{id::Int}
factor_fields(::Type{NodeIdPlugin}) = @NamedTuple{id::Int}

node_count(model) = num_variables(model) + num_factors(model)

function on_variable!(::NodeIdPlugin, model, label::VariableNodeLabel, options)
    set_extra!(get_variable_data(model, label), :id, node_count(model))
    return nothing
end

function on_factor!(::NodeIdPlugin, model, label::FactorNodeLabel, options)
    set_extra!(get_factor_data(model, label), :id, node_count(model))
    return nothing
end
