"""
    ReadOnlyVector{T}

A read-only view of a vector. The storage reads return their internal vectors wrapped in it, so that a caller
cannot change the storage by mistake (for example with `push!` or `sort!`). It is a view: a later write to the
storage is visible in it.
"""
struct ReadOnlyVector{T, V <: AbstractVector{T}} <: AbstractVector{T}
    parent::V
end

Base.size(v::ReadOnlyVector) = size(v.parent)
Base.@propagate_inbounds Base.getindex(v::ReadOnlyVector, i::Int) = v.parent[i]
Base.IndexStyle(::Type{<:ReadOnlyVector}) = IndexLinear()
Base.iterate(v::ReadOnlyVector, state...) = iterate(v.parent, state...)
Base.parent(v::ReadOnlyVector) = v.parent

# The concrete type of the wrapped graph. A field of type `BipartiteFactorGraph{V, F, E}` is not concrete.
# The node data is in a `VertexDict` (a vector indexed by the vertex ID), which is faster than a `Dict`.
# The edge data type of the graph is `Nothing`: the graph then stores no edge data (no hash table).
# This adapter keeps the edge data next to the ordered neighbor list of each factor.
const BipartiteStorageGraph{V, F} = BipartiteFactorGraph{
    V, F, Nothing, BipartiteFactorGraphs.VertexDict{V}, BipartiteFactorGraphs.VertexDict{F}, Dict{BipartiteFactorGraphs.UnorderedPair{Int}, Nothing}
}

# A factor with more neighbors than this gets a position index (see `edge_position`),
# so that `get_edge_data` does not scan a long neighbor list.
const EDGE_POSITION_INDEX_THRESHOLD = 32

"""
    BipartiteStorage{V, F, E}

The default graph storage. A thin adapter over `BipartiteFactorGraphs.BipartiteFactorGraph`.

`BipartiteFactorGraph` keeps the neighbors of a node sorted by vertex ID. The contract requires the
edge insertion order (S4), so this adapter keeps its own ordered neighbor list for each node.
It also keeps the node lists in creation order (S3).
"""
struct BipartiteStorage{V, F, E} <: AbstractGraphStorage{V, F, E}
    graph::BipartiteStorageGraph{V, F}
    variables::Vector{VariableNodeLabel}
    factors::Vector{FactorNodeLabel}
    # The ordered neighbor lists, indexed by the vertex ID. Variables and factors share one ID counter,
    # so the slots of the other kind stay `#undef`. A vector is faster than a `Dict` here (no hashing).
    variable_to_factors::Vector{Vector{FactorNodeLabel}}
    factor_to_variables::Vector{Vector{VariableNodeLabel}}
    # `factor_edges[f][k]` is the data of the edge between `f` and `factor_to_variables[f][k]`.
    factor_edges::Vector{Vector{E}}
    # For a factor with many neighbors: the vertex ID of the variable => the position in the neighbor list.
    edge_positions::Dict{Int, Dict{Int, Int}}
end

function set_neighbor_list!(lists::Vector{T}, id::Int, list::T) where {T}
    length(lists) < id && resize!(lists, id)
    @inbounds lists[id] = list
    return list
end

get_neighbor_list(lists::Vector, id::Int) = (1 <= id <= length(lists) && isassigned(lists, id)) ? @inbounds(lists[id]) : nothing

function create_storage(::Type{BipartiteStorage}, ::Type{V}, ::Type{F}, ::Type{E}) where {V, F, E}
    return BipartiteStorage{V, F, E}(
        BipartiteFactorGraph(V, F, Nothing; vertex_dict_type = BipartiteFactorGraphs.VertexDict, edge_dict_type = Dict)::BipartiteStorageGraph{V, F},
        VariableNodeLabel[],
        FactorNodeLabel[],
        Vector{FactorNodeLabel}[],
        Vector{VariableNodeLabel}[],
        Vector{E}[],
        Dict{Int, Dict{Int, Int}}()
    )
end

function add_variable!(s::BipartiteStorage{V}, data::V) where {V}
    label = VariableNodeLabel(BipartiteFactorGraphs.add_variable!(s.graph, data))
    push!(s.variables, label)
    set_neighbor_list!(s.variable_to_factors, label.label, FactorNodeLabel[])
    return label
end

function add_factor!(s::BipartiteStorage{V, F, E}, data::F) where {V, F, E}
    label = FactorNodeLabel(BipartiteFactorGraphs.add_factor!(s.graph, data))
    push!(s.factors, label)
    set_neighbor_list!(s.factor_to_variables, label.label, VariableNodeLabel[])
    set_neighbor_list!(s.factor_edges, label.label, E[])
    return label
end

function add_edge!(s::BipartiteStorage{V, F, E}, v::VariableNodeLabel, f::FactorNodeLabel, data::E) where {V, F, E}
    factors_of_v = get_neighbor_list(s.variable_to_factors, v.label)
    factors_of_v === nothing && throw(ArgumentError("The storage has no variable node with label $(v)."))
    variables_of_f = get_neighbor_list(s.factor_to_variables, f.label)
    variables_of_f === nothing && throw(ArgumentError("The storage has no factor node with label $(f)."))
    # `add_edge!` of the graph returns `false` if the edge exists (one search, not two)
    BipartiteFactorGraphs.add_edge!(s.graph, v.label, f.label, nothing) || return false
    push!(factors_of_v, f)
    push!(variables_of_f, v)
    push!(@inbounds(s.factor_edges[f.label]), data)
    n = length(variables_of_f)
    if n > EDGE_POSITION_INDEX_THRESHOLD
        positions = get(s.edge_positions, f.label, nothing)
        if positions === nothing
            s.edge_positions[f.label] = Dict{Int, Int}(variables_of_f[k].label => k for k in 1:n)
        else
            positions[v.label] = n
        end
    end
    return true
end

# The position of `v` in the neighbor list of `f`, or `nothing` if the storage has no such edge
function edge_position(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel)
    variables_of_f = get_neighbor_list(s.factor_to_variables, f.label)
    variables_of_f === nothing && return nothing
    if length(variables_of_f) > EDGE_POSITION_INDEX_THRESHOLD
        return get(s.edge_positions[f.label], v.label, nothing)
    end
    return findfirst(==(v), variables_of_f)
end

has_edge(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel) = BipartiteFactorGraphs.has_edge(s.graph, v.label, f.label)

get_variable_data(s::BipartiteStorage, v::VariableNodeLabel) = BipartiteFactorGraphs.get_variable_data(s.graph, v.label)
get_factor_data(s::BipartiteStorage, f::FactorNodeLabel) = BipartiteFactorGraphs.get_factor_data(s.graph, f.label)
function get_edge_data(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel)
    k = edge_position(s, v, f)
    k === nothing && throw(KeyError((v, f)))
    return @inbounds s.factor_edges[f.label][k]
end

get_variables(s::BipartiteStorage) = ReadOnlyVector(s.variables)
get_factors(s::BipartiteStorage) = ReadOnlyVector(s.factors)

variable_neighbors(s::BipartiteStorage, f::FactorNodeLabel) = ReadOnlyVector(s.factor_to_variables[f.label])
factor_neighbors(s::BipartiteStorage, v::VariableNodeLabel) = ReadOnlyVector(s.variable_to_factors[v.label])

num_variables(s::BipartiteStorage) = length(s.variables)
num_factors(s::BipartiteStorage) = length(s.factors)
num_edges(s::BipartiteStorage) = BipartiteFactorGraphs.ne(s.graph)
