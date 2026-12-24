# The node data records.
# Specification: architecture/05-building-blocks/node-data.md

"The name of each anonymous variable. `is_anonymous` checks for this name."
const VariableNameAnonymous = :anonymous_var_graphppl

"Defines a `random` (or `latent`) kind for a variable in a probabilistic graphical model."
const VariableKindRandom = :random
"Defines a `data` kind for a variable in a probabilistic graphical model."
const VariableKindData = :data
"Defines a `constant` kind for a variable in a probabilistic graphical model."
const VariableKindConstant = :constant
"Placeholder for a variable kind in a probabilistic graphical model."
const VariableKindUnknown = :unknown

"""
    VariableNodeData{X}

The data of a variable node. `X` is the type of the extras store, made from the schema of the plugins.
The core fields are immutable. The extras are written with [`set_extra!`](@ref).
"""
struct VariableNodeData{X <: NamedTuple}
    name::Symbol
    index::Any
    kind::Symbol
    link::Any
    value::Any
    context::Context
    extras::X
end

"""
    FactorNodeData{X}

The data of a factor node. `X` is the type of the extras store, made from the schema of the plugins.
"""
struct FactorNodeData{X <: NamedTuple}
    functional_form::Any
    context::Context
    extras::X
end

"""
    EdgeData{X}

The data of an edge. `name` is the interface name on the factor node. `X` is the type of the extras store.
"""
struct EdgeData{X <: NamedTuple}
    name::Symbol
    index::Any
    extras::X
end

# The concrete record types for a schema.
variable_record_type(::Type{S}) where {S <: NamedTuple} = VariableNodeData{extras_store_type(S)}
factor_record_type(::Type{S}) where {S <: NamedTuple} = FactorNodeData{extras_store_type(S)}
edge_record_type(::Type{S}) where {S <: NamedTuple} = EdgeData{extras_store_type(S)}

"""
    node_data_types(::Type{Plugins}) where {Plugins <: Tuple}

The concrete types `(V, F, E)` of the node data for a tuple type of plugins.
Throws `DuplicateExtraFieldError` if two plugins declare the same field for the same record kind.
"""
function node_data_types(::Type{Plugins}) where {Plugins <: Tuple}
    V = variable_record_type(merge_extra_fields(variable_fields, Plugins))
    F = factor_record_type(merge_extra_fields(factor_fields, Plugins))
    E = edge_record_type(merge_extra_fields(edge_fields, Plugins))
    return (V, F, E)
end

const VariableKinds = (VariableKindRandom, VariableKindData, VariableKindConstant, VariableKindUnknown)

function VariableNodeData{X}(;
        name::Symbol, index = nothing, kind::Symbol = VariableKindRandom, link = nothing, value = nothing, context::Context
    ) where {X}
    if !(kind in VariableKinds)
        throw(ArgumentError(lazy"The kind of the variable `$(name)` is `:$(kind)`. The kind must be one of `:random`, `:data`, `:constant`, or `:unknown`."))
    end
    return VariableNodeData{X}(name, index, kind, link, value, context, new_extras_store(X))
end

FactorNodeData{X}(; functional_form, context::Context) where {X} = FactorNodeData{X}(functional_form, context, new_extras_store(X))

EdgeData{X}(; name::Symbol, index = nothing) where {X} = EdgeData{X}(name, index, new_extras_store(X))

const NodeDataRecord = Union{VariableNodeData, FactorNodeData, EdgeData}

# Core accessors. GraphPPL names split words with an underscore (`architecture/README.md`, rule 8).

"""
    get_name(data::VariableNodeData)
    get_name(data::EdgeData)
    get_name(data::FactorNodeData)

The name of the variable or of the interface, as a `Symbol`. For a factor node, its functional form as a `String`.
"""
get_name(data::VariableNodeData) = data.name
get_name(data::EdgeData) = data.name
# The name of a factor node is a `String` (the other `get_name` methods give a `Symbol`): the functional form can be any object.
get_name(data::FactorNodeData) = string(data.functional_form)

"""
    get_index(data::VariableNodeData)
    get_index(data::EdgeData)

The index of the variable or of the interface, or `nothing`.
"""
get_index(data::VariableNodeData) = data.index
get_index(data::EdgeData) = data.index

"""
    get_link(data::VariableNodeData)

The node data of the arguments of the deterministic call that made this anonymous variable, or `nothing`.
"""
get_link(data::VariableNodeData) = data.link

"""
    get_value(data::VariableNodeData)

The value of a constant. For an anonymous variable that is computed from data, the function and its arguments. Otherwise `nothing`.
"""
get_value(data::VariableNodeData) = data.value

"""
    get_kind(data::VariableNodeData)

The kind of the variable: `:random`, `:data`, `:constant`, or `:unknown`. See also [`is_random`](@ref), [`is_data`](@ref), and [`is_constant`](@ref).
"""
get_kind(data::VariableNodeData) = data.kind
get_context(data::VariableNodeData) = data.context
get_context(data::FactorNodeData) = data.context
get_functional_form(data::FactorNodeData) = data.functional_form

is_kind(data::VariableNodeData, kind::Symbol) = data.kind === kind
is_kind(data::VariableNodeData, ::Val{kind}) where {kind} = data.kind === kind

"""
    is_random(data::VariableNodeData)

`true` if the kind of the variable is `:random`.
"""
is_random(data::VariableNodeData) = is_kind(data, Val(VariableKindRandom))

"""
    is_data(data::VariableNodeData)

`true` if the kind of the variable is `:data`.
"""
is_data(data::VariableNodeData) = is_kind(data, Val(VariableKindData))

"""
    is_constant(data::VariableNodeData)

`true` if the kind of the variable is `:constant`.
"""
is_constant(data::VariableNodeData) = is_kind(data, Val(VariableKindConstant))

"""
    is_anonymous(data::VariableNodeData)

`true` if GraphPPL created the variable for a nested call, so that it has no name in the model.
"""
is_anonymous(data::VariableNodeData) = data.name === VariableNameAnonymous

# Extras. `key` is a `NodeDataExtraKey{K, T}` or a `Symbol`.
# With a `Symbol` key, the result is inferred when the symbol is a constant at the call site.
# As in 4.9, `has_extra` is false and `get_extra` with a default gives the default for an undeclared key (N1).
# True if a plugin of the model declares the extra field `key` for this record, with or without a value.
Base.@constprop :aggressive is_extra_declared(data::NodeDataRecord, key) = !isnothing(find_extra_slot(data, data.extras, key))
"""
    has_extra(data, key)

True if the extra field `key` of the node data has a value. False for a field that no plugin declares.
`key` is a `Symbol` or a [`NodeDataExtraKey`](@ref).
"""
function has_extra end

"""
    get_extra(data, key)
    get_extra(data, key, default)

The value of the extra field `key` of the node data. Without `default`, an error if the field has no value.
With `default`, the default if the field has no value or if no plugin declares it.
With a typed key [`NodeDataExtraKey`](@ref), the result and the default have the type of the key.
"""
function get_extra end

"""
    set_extra!(data, key, value)

Sets the extra field `key` of the node data. A plugin declares the field with `variable_fields`, `factor_fields`, or `edge_fields`.
An error if no plugin declares the field, or if the field already has a value.
"""
function set_extra! end

Base.@constprop :aggressive has_extra(data::NodeDataRecord, key) = slot_has_value(find_extra_slot(data, data.extras, key))
Base.@constprop :aggressive get_extra(data::NodeDataRecord, key) = slot_get(extra_slot(data, data.extras, key), extra_key_symbol(key))
Base.@constprop :aggressive get_extra(data::NodeDataRecord, key, default) =
    slot_get(find_extra_slot(data, data.extras, key), extra_key_symbol(key), default)
Base.@constprop :aggressive set_extra!(data::NodeDataRecord, key, value) =
    slot_set!(extra_slot(data, data.extras, key), extra_key_symbol(key), value)

# `get_extra` with a typed key returns the type of the key (N5).
get_extra(data::NodeDataRecord, key::NodeDataExtraKey{K, T}) where {K, T} =
    slot_get(extra_slot(data, data.extras, key), K)::T
# As in 4.9, the default of a typed key must have the type of the key. Thus the result has the type `T`.
get_extra(data::NodeDataRecord, key::NodeDataExtraKey{K, T}, default::T) where {K, T} =
    slot_get(find_extra_slot(data, data.extras, key), K, default)::T
get_extra(data::NodeDataRecord, key::NodeDataExtraKey, default) = throw(MethodError(get_extra, (data, key, default)))

function Base.show(io::IO, data::VariableNodeData)
    print(io, "VariableNodeData(", data.name)
    data.index === nothing || print(io, "[", data.index, "]")
    return print(io, ", ", data.kind, ")")
end

Base.show(io::IO, data::FactorNodeData) = print(io, "FactorNodeData(", data.functional_form, ")")

function Base.show(io::IO, data::EdgeData)
    print(io, "EdgeData(", data.name)
    data.index === nothing || print(io, "[", data.index, "]")
    return print(io, ")")
end
