# The typed extras store of the node data.
# Specification: architecture/05-building-blocks/node-data.md (invariants N1 to N9)

"""
    NodeDataExtraKey{K, T}

A typed key for the extra field `K` of a node data record. A read with this key returns a value of type `T`.
"""
struct NodeDataExtraKey{K, T} end

get_key(::NodeDataExtraKey{K, T}) where {K, T} = K

# The marker of an empty slot. It is not `nothing`, so that `nothing` can be a value (N6).
struct EmptyExtra end

# One slot for each declared key. `T` is the declared type.
mutable struct ExtraSlot{T}
    value::Union{EmptyExtra, T}
    # Only this constructor: the default `ExtraSlot(value)` has an unbound `T` (Aqua)
    ExtraSlot{T}(value) where {T} = new{T}(value)
end

"""
    variable_fields(::Type{P})
    factor_fields(::Type{P})
    edge_fields(::Type{P})

The extra fields that the plugin type `P` adds to each variable node, factor node, or edge.
Returns a `NamedTuple` type, for example `@NamedTuple{init_msg::Any, hidden_constants::Int}`.
The default is `@NamedTuple{}`.
"""
variable_fields(::Type) = @NamedTuple{}

"See [`variable_fields`](@ref)."
factor_fields(::Type) = @NamedTuple{}

"See [`variable_fields`](@ref)."
edge_fields(::Type) = @NamedTuple{}

"""
    DuplicateExtraFieldError(key, first_plugin, second_plugin)

Two plugins declare the same extra field for the same record kind.
"""
struct DuplicateExtraFieldError <: Exception
    key::Symbol
    first_plugin::Any
    second_plugin::Any
end

function Base.showerror(io::IO, e::DuplicateExtraFieldError)
    print(io, "The plugins `", e.first_plugin, "` and `", e.second_plugin, "` both declare the extra field `", e.key, "`. ")
    return print(io, "Each extra field must be declared by one plugin only.")
end

# Merge the declarations of a tuple type of plugins into one schema.
# The function only uses types, so the compiler can fold it to a constant.
Base.@assume_effects :foldable function merge_extra_fields(fields, ::Type{Plugins}) where {Plugins <: Tuple}
    keys = Symbol[]
    types = Any[]
    owners = Any[]
    for P in fieldtypes(Plugins)
        declared = fields(P)
        for (k, T) in zip(fieldnames(declared), fieldtypes(declared))
            i = findfirst(==(k), keys)
            i === nothing || throw(DuplicateExtraFieldError(k, owners[i], P))
            push!(keys, k)
            push!(types, T)
            push!(owners, P)
        end
    end
    return NamedTuple{Tuple(keys), Tuple{types...}}
end

# The type of the extras store for a schema: a `NamedTuple` of slots.
extras_store_type(::Type{NamedTuple{K, T}}) where {K, T} = NamedTuple{K, Tuple{map(t -> ExtraSlot{t}, fieldtypes(T))...}}

# A new store with all slots empty (N2). Each record gets its own slots (N9).
@generated function new_extras_store(::Type{NamedTuple{K, S}}) where {K, S}
    slots = [:($(slot)(EmptyExtra())) for slot in fieldtypes(S)]
    return :(NamedTuple{$K, $S}(($(slots...),)))
end

"""
    UndeclaredExtraError(key, record)

A read or a write uses an extra field that no plugin declares (N1).
"""
struct UndeclaredExtraError <: Exception
    key::Symbol
    record::Any
end

function Base.showerror(io::IO, e::UndeclaredExtraError)
    fields = e.record <: VariableNodeData ? "variable_fields" : e.record <: FactorNodeData ? "factor_fields" : "edge_fields"
    print(io, "The extra field `", e.key, "` is not declared for `", e.record, "`. ")
    return print(io, "Declare it in a plugin with `GraphPPL.", fields, "(::Type{<:MyPlugin}) = @NamedTuple{", e.key, "::T}`.")
end

struct ExtraAlreadySetError <: Exception
    key::Symbol
end

Base.showerror(io::IO, e::ExtraAlreadySetError) = print(io, "The extra field `", e.key, "` already has a value. An extra field can be written only one time.")

struct EmptyExtraError <: Exception
    key::Symbol
end

Base.showerror(io::IO, e::EmptyExtraError) = print(io, "The extra field `", e.key, "` has no value.")

struct ExtraKeyTypeError <: Exception
    key::Symbol
    declared::Any
    requested::Any
end

function Base.showerror(io::IO, e::ExtraKeyTypeError)
    print(io, "The extra field `", e.key, "` is declared with the type `", e.declared, "`, ")
    return print(io, "but the key requests the type `", e.requested, "`. The declared type must be a subtype of the requested type.")
end

# The slot of the field `K`. Throws `UndeclaredExtraError` if the schema does not declare `K`.
@inline function extra_slot(record, extras::NamedTuple{Ks}, ::Val{K}) where {Ks, K}
    K in Ks || throw(UndeclaredExtraError(K, typeof(record)))
    return getfield(extras, K)
end

@inline function extra_slot(record, extras, key::NodeDataExtraKey{K, T}) where {K, T}
    slot = extra_slot(record, extras, Val(K))
    declared_extra_type(slot) <: T || throw(ExtraKeyTypeError(K, declared_extra_type(slot), T))
    return slot
end

declared_extra_type(::ExtraSlot{T}) where {T} = T

Base.@constprop :aggressive @inline extra_slot(record, extras, key::Symbol) = extra_slot(record, extras, Val(key))

# The slot of the field `K`, or `nothing` if the schema does not declare `K` (the reads of 4.9, N1).
# For a constant key, the compiler removes the branch.
@inline function find_extra_slot(record, extras::NamedTuple{Ks}, ::Val{K}) where {Ks, K}
    return K in Ks ? getfield(extras, K) : nothing
end

@inline function find_extra_slot(record, extras, key::NodeDataExtraKey{K, T}) where {K, T}
    slot = find_extra_slot(record, extras, Val(K))
    isnothing(slot) && return nothing
    declared_extra_type(slot) <: T || throw(ExtraKeyTypeError(K, declared_extra_type(slot), T))
    return slot
end

Base.@constprop :aggressive @inline find_extra_slot(record, extras, key::Symbol) = find_extra_slot(record, extras, Val(key))

@inline function slot_has_value(slot::ExtraSlot)
    return !(slot.value isa EmptyExtra)
end

@inline function slot_get(slot::ExtraSlot{T}, key) where {T}
    v = slot.value
    v isa EmptyExtra && throw(EmptyExtraError(key))
    return v::T
end

@inline slot_has_value(::Nothing) = false
@inline slot_get(::Nothing, key, default) = default

@inline function slot_get(slot::ExtraSlot{T}, key, default) where {T}
    v = slot.value
    return v isa EmptyExtra ? default : v::T
end

@inline function slot_set!(slot::ExtraSlot{T}, key, value) where {T}
    slot_has_value(slot) && throw(ExtraAlreadySetError(key))
    converted = convert(T, value)::T
    slot.value = converted
    return converted
end

extra_key_symbol(::NodeDataExtraKey{K}) where {K} = K
extra_key_symbol(key::Symbol) = key
