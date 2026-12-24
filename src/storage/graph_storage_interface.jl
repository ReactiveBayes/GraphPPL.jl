# The graph storage contract.
# Specification: architecture/05-building-blocks/graph-storage.md
# Conformance test: test/storage/graph_storage_conformance.jl

"""
    AbstractGraphStorage{V, F, E}

The supertype of all graph storages. A graph storage keeps a bipartite graph of variable nodes and
factor nodes. Each node and each edge holds one opaque data value, of type `V` (variable), `F` (factor)
or `E` (edge). The storage never reads these values.

See `architecture/05-building-blocks/graph-storage.md` for the functions and the invariants S1 to S12.
"""
abstract type AbstractGraphStorage{V, F, E} end

"""
    create_storage(::Type{S}, ::Type{V}, ::Type{F}, ::Type{E}) where {S <: AbstractGraphStorage}

Create an empty storage of kind `S` for variable data `V`, factor data `F` and edge data `E`.
"""
function create_storage(::Type{S}, ::Type{V}, ::Type{F}, ::Type{E}) where {S <: AbstractGraphStorage, V, F, E}
    throw(GraphPPLInterfaceNotImplemented(create_storage, S, AbstractGraphStorage))
end

variable_data_type(::AbstractGraphStorage{V, F, E}) where {V, F, E} = V
factor_data_type(::AbstractGraphStorage{V, F, E}) where {V, F, E} = F
edge_data_type(::AbstractGraphStorage{V, F, E}) where {V, F, E} = E

# The functions below have no default. Each storage must implement all of them.
for (f, args) in (
        (:add_variable!, (:data,)),
        (:add_factor!, (:data,)),
        (:add_edge!, (:variable, :factor, :data)),
        (:has_edge, (:variable, :factor)),
        (:get_variable_data, (:label,)),
        (:get_factor_data, (:label,)),
        (:get_edge_data, (:variable, :factor)),
        (:get_variables, ()),
        (:get_factors, ()),
        (:variable_neighbors, (:label,)),
        (:factor_neighbors, (:label,)),
        (:num_variables, ()),
        (:num_factors, ()),
        (:num_edges, ()),
    )
    @eval function $f(storage::S, $(args...)) where {S <: AbstractGraphStorage}
        throw(GraphPPLInterfaceNotImplemented($f, S, AbstractGraphStorage))
    end
end
