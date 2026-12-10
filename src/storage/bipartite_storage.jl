"""
    BipartiteStorage{V, F, E}

The default graph storage. A thin adapter over `BipartiteFactorGraphs.BipartiteFactorGraph`.

`BipartiteFactorGraph` keeps the neighbors of a node sorted by vertex ID. The contract requires the
edge insertion order (S4), so this adapter keeps its own ordered neighbor list for each node.
It also keeps the node lists in creation order (S3).
"""
# The concrete type of the wrapped graph. A field of type `BipartiteFactorGraph{V, F, E}` is not concrete.
# The node data is in a `VertexDict` (a vector indexed by the vertex ID), which is faster than a `Dict`.
const BipartiteStorageGraph{V, F, E} = BipartiteFactorGraph{
    V, F, E, BipartiteFactorGraphs.VertexDict{V}, BipartiteFactorGraphs.VertexDict{F}, Dict{BipartiteFactorGraphs.UnorderedPair{Int}, E}
}

struct BipartiteStorage{V, F, E} <: AbstractGraphStorage{V, F, E}
    graph::BipartiteStorageGraph{V, F, E}
    variables::Vector{VariableNodeLabel}
    factors::Vector{FactorNodeLabel}
    # The ordered neighbor lists, indexed by the vertex ID. Variables and factors share one ID counter,
    # so the slots of the other kind stay `#undef`. A vector is faster than a `Dict` here (no hashing).
    variable_to_factors::Vector{Vector{FactorNodeLabel}}
    factor_to_variables::Vector{Vector{VariableNodeLabel}}
end

function set_neighbor_list!(lists::Vector{T}, id::Int, list::T) where {T}
    length(lists) < id && resize!(lists, id)
    @inbounds lists[id] = list
    return list
end

get_neighbor_list(lists::Vector, id::Int) = (1 <= id <= length(lists) && isassigned(lists, id)) ? @inbounds(lists[id]) : nothing

function create_storage(::Type{BipartiteStorage}, ::Type{V}, ::Type{F}, ::Type{E}) where {V, F, E}
    return BipartiteStorage{V, F, E}(
        BipartiteFactorGraph(V, F, E; vertex_dict_type = BipartiteFactorGraphs.VertexDict, edge_dict_type = Dict)::BipartiteStorageGraph{V, F, E},
        VariableNodeLabel[],
        FactorNodeLabel[],
        Vector{FactorNodeLabel}[],
        Vector{VariableNodeLabel}[]
    )
end

function add_variable!(s::BipartiteStorage{V}, data::V) where {V}
    label = VariableNodeLabel(BipartiteFactorGraphs.add_variable!(s.graph, data))
    push!(s.variables, label)
    set_neighbor_list!(s.variable_to_factors, label.label, FactorNodeLabel[])
    return label
end

function add_factor!(s::BipartiteStorage{V, F}, data::F) where {V, F}
    label = FactorNodeLabel(BipartiteFactorGraphs.add_factor!(s.graph, data))
    push!(s.factors, label)
    set_neighbor_list!(s.factor_to_variables, label.label, VariableNodeLabel[])
    return label
end

function add_edge!(s::BipartiteStorage{V, F, E}, v::VariableNodeLabel, f::FactorNodeLabel, data::E) where {V, F, E}
    factors_of_v = get_neighbor_list(s.variable_to_factors, v.label)
    factors_of_v === nothing && throw(ArgumentError("The storage has no variable node with label $(v)."))
    variables_of_f = get_neighbor_list(s.factor_to_variables, f.label)
    variables_of_f === nothing && throw(ArgumentError("The storage has no factor node with label $(f)."))
    # `add_edge!` of the graph returns `false` if the edge exists (one search, not two)
    BipartiteFactorGraphs.add_edge!(s.graph, v.label, f.label, data) || return false
    push!(factors_of_v, f)
    push!(variables_of_f, v)
    return true
end

has_edge(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel) = BipartiteFactorGraphs.has_edge(s.graph, v.label, f.label)

get_variable_data(s::BipartiteStorage, v::VariableNodeLabel) = BipartiteFactorGraphs.get_variable_data(s.graph, v.label)
get_factor_data(s::BipartiteStorage, f::FactorNodeLabel) = BipartiteFactorGraphs.get_factor_data(s.graph, f.label)
get_edge_data(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel) = BipartiteFactorGraphs.get_edge_data(s.graph, v.label, f.label)

get_variables(s::BipartiteStorage) = s.variables
get_factors(s::BipartiteStorage) = s.factors

variable_neighbors(s::BipartiteStorage, f::FactorNodeLabel) = s.factor_to_variables[f.label]
factor_neighbors(s::BipartiteStorage, v::VariableNodeLabel) = s.variable_to_factors[v.label]

num_variables(s::BipartiteStorage) = length(s.variables)
num_factors(s::BipartiteStorage) = length(s.factors)
num_edges(s::BipartiteStorage) = BipartiteFactorGraphs.ne(s.graph)
