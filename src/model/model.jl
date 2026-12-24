# The model. Specification: architecture/05-building-blocks/model.md (invariants M1 to M7).

"""
    Model{S, T, P, X}

One factor graph. It holds the graph storage (`S`), the root context, the strategy (`T`),
the plugins (`P`), and the source code of the model (`X`).

The model is the only path to write to the graph: each write sends the data to the storage,
and then runs the hooks of the plugins (decision 0010).
"""
struct Model{S <: AbstractGraphStorage, T <: AbstractStrategy, P <: PluginsCollection, X}
    storage::S
    context::Context
    strategy::T
    plugins::P
    source::X
end

"""
    Model(::Type{S}, strategy, plugins::PluginsCollection, source, fform = identity)

Make an empty model with a new storage of kind `S`. The node data types come from the plugins (decision 0004).
The root context gets the functional form `fform`, the model function.
"""
function Model(
        ::Type{S}, strategy::T, plugins::P, source::X, fform::Function = identity
    ) where {S <: AbstractGraphStorage, T <: AbstractStrategy, P <: PluginsCollection, X}
    V, F, E = node_data_types(plugin_types(P))
    storage = create_storage(S, V, F, E)
    return Model(storage, Context(fform), strategy, plugins, source)
end

"""
    get_storage(model::Model)

The graph storage of the model, a subtype of [`AbstractGraphStorage`](@ref).
"""
get_storage(model::Model) = model.storage

"""
    get_context(model::Model)
    get_context(data::VariableNodeData)
    get_context(data::FactorNodeData)

The context of the top model, or the context in which a node was created.
"""
get_context(model::Model) = model.context

"""
    get_principal_submodel(model)

The context of the top model. Plugins apply their specifications from this context (as in 4.9).
"""
get_principal_submodel(model::Model) = get_context(model)

# `Graphs.savegraph(file, model)` and `Graphs.loadgraph(file, Model)` save and load a complete model.
# They are in the JLD2 extension (`ext/GraphPPLJLD2Ext.jl`, decision 0008): load JLD2 (`using JLD2`) to use them.

"""
    get_strategy(model::Model)
    get_strategy(generator::ModelGenerator)

The strategy, a subtype of [`AbstractStrategy`](@ref).
"""
get_strategy(model::Model) = model.strategy

"""
    get_plugins(model::Model)
    get_plugins(generator::ModelGenerator)

The [`PluginsCollection`](@ref) of the model or the generator.
"""
get_plugins(model::Model) = model.plugins

"""
    get_source(model::Model)
    get_source(generator::ModelGenerator)

The source code of the model as a `String`, or `nothing` if it is not known.
"""
get_source(model::Model) = model.source

# The read functions of the storage contract.

"""
    has_edge(model::Model, variable::VariableNodeLabel, factor::FactorNodeLabel)

`true` if the model has an edge between `variable` and `factor`.
"""
has_edge(model::Model, variable::VariableNodeLabel, factor::FactorNodeLabel) = has_edge(model.storage, variable, factor)

"""
    get_variable_data(model::Model, label::VariableNodeLabel)

The [`VariableNodeData`](@ref) of the variable node `label`.
"""
get_variable_data(model::Model, label::VariableNodeLabel) = get_variable_data(model.storage, label)

"""
    get_factor_data(model::Model, label::FactorNodeLabel)

The [`FactorNodeData`](@ref) of the factor node `label`.
"""
get_factor_data(model::Model, label::FactorNodeLabel) = get_factor_data(model.storage, label)

"""
    get_edge_data(model::Model, variable::VariableNodeLabel, factor::FactorNodeLabel)

The [`EdgeData`](@ref) of the edge between `variable` and `factor`.
"""
get_edge_data(model::Model, variable::VariableNodeLabel, factor::FactorNodeLabel) = get_edge_data(model.storage, variable, factor)

"""
    get_variables(model::Model)

The labels of all variable nodes of the model, in the order of creation.
"""
get_variables(model::Model) = get_variables(model.storage)

"""
    get_factors(model::Model)

The labels of all factor nodes of the model, in the order of creation.
"""
get_factors(model::Model) = get_factors(model.storage)

"""
    variable_neighbors(model::Model, label::FactorNodeLabel)

The labels of the variables of the factor node `label`, in the order of its edges.
"""
variable_neighbors(model::Model, label::FactorNodeLabel) = variable_neighbors(model.storage, label)

"""
    factor_neighbors(model::Model, label::VariableNodeLabel)

The labels of the factor nodes that use the variable `label`, in the order of the edge creation.
"""
factor_neighbors(model::Model, label::VariableNodeLabel) = factor_neighbors(model.storage, label)

"""
    num_variables(model::Model)

The number of variable nodes, including constants and data.
"""
num_variables(model::Model) = num_variables(model.storage)

"""
    num_factors(model::Model)

The number of factor nodes.
"""
num_factors(model::Model) = num_factors(model.storage)

"""
    num_edges(model::Model)

The number of edges.
"""
num_edges(model::Model) = num_edges(model.storage)

variable_data_type(model::Model) = variable_data_type(model.storage)
factor_data_type(model::Model) = factor_data_type(model.storage)
edge_data_type(model::Model) = edge_data_type(model.storage)

# The write functions. Only the model-construction layer calls them.

"""
    add_variable!(model::Model, data, options)

Add a variable node to the storage. Then run `on_variable!` of each plugin with the node creation `options`. Returns the label.
"""
function add_variable!(model::Model, data, options)
    label = add_variable!(model.storage, data)
    run_on_variable!(model.plugins, model, label, options)
    return label
end

"""
    add_factor!(model::Model, data, options)

Add a factor node to the storage. Then run `on_factor!` of each plugin with the node creation `options`. Returns the label.
"""
function add_factor!(model::Model, data, options)
    label = add_factor!(model.storage, data)
    run_on_factor!(model.plugins, model, label, options)
    return label
end

"""
    add_edge!(model::Model, variable::VariableNodeLabel, factor::FactorNodeLabel, data)

Add an edge to the storage. Then run `on_edge!` of each plugin.
Throws an error if the edge exists (invariant M4). Then the storage does not change and the hooks do not run.
"""
function add_edge!(model::Model, variable::VariableNodeLabel, factor::FactorNodeLabel, data)
    if has_edge(model.storage, variable, factor)
        vname = describe_variable(get_variable_data(model.storage, variable))
        fname = describe_factor(get_factor_data(model.storage, factor))
        ename = describe_interface(data)
        error(
            lazy"Trying to create duplicate edge `$(ename)` between variable `$(vname)` and factor node `$(fname)`. Make sure that all the arguments to the `~` operator are unique (both left hand side and right hand side)."
        )
    end
    add_edge!(model.storage, variable, factor, data)
    run_on_edge!(model.plugins, model, variable, factor)
    return nothing
end

# Names for error messages: the names that the user wrote (as in 4.9), not the labels.
describe_variable(data) = isnothing(get_index(data)) ? string(get_name(data)) : string(get_name(data), "[", join(get_index(data), ", "), "]")
describe_factor(data) = string(get_functional_form(data))
describe_interface(data) = isnothing(get_index(data)) ? string(get_name(data)) : string(get_name(data), "[", get_index(data), "]")

# New records of the types of this model.
new_variable_data(model::Model, context::Context; kwargs...) = variable_data_type(model)(; context = context, kwargs...)
new_factor_data(model::Model, context::Context, functional_form) = factor_data_type(model)(; functional_form = functional_form, context = context)
new_edge_data(model::Model, name::Symbol, index) = edge_data_type(model)(; name = name, index = index)

# The strategy functions on a model use the strategy of the model.
get_aliases(model::Model, fform) = get_aliases(model.strategy, fform)
get_factor_alias(model::Model, fform, interfaces) = get_factor_alias(model.strategy, fform, interfaces)
get_interfaces(model::Model, fform, ninterfaces) = get_interfaces(model.strategy, fform, ninterfaces)
get_interface_aliases(model::Model, fform) = get_interface_aliases(model.strategy, fform)
get_default_parametrization(model::Model, nodetype, fform, rhs) = get_default_parametrization(model.strategy, nodetype, fform, rhs)
get_pretty_name(model::Model, fform) = get_pretty_name(model.strategy, fform)
warnings_enabled(model::Model) = warnings_enabled(model.strategy)
get_node_type(model::Model, fform) = get_node_type(model.strategy, fform)
get_node_behaviour(model::Model, fform) = get_node_behaviour(model.strategy, fform)

function Base.show(io::IO, model::Model)
    return print(io, "Model(", num_variables(model), " variables, ", num_factors(model), " factors, ", num_edges(model), " edges)")
end
