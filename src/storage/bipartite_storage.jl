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

# A factor with more neighbors than this gets a position index (see `edge_position`),
# so that `has_edge` and `get_edge_data` do not scan a long neighbor list.
const EDGE_POSITION_INDEX_THRESHOLD = 32

"""
    BipartiteStorage{V, F, E}

The default graph storage: plain vectors. Variables and factors have separate numbers, each from 1 in the sequence of
creation (decision 0021), so a label is an index in the vectors of its kind.
"""
mutable struct BipartiteStorage{V, F, E} <: AbstractGraphStorage{V, F, E}
    const variables::Vector{VariableNodeLabel}
    const factors::Vector{FactorNodeLabel}
    const variable_data::Vector{V}
    const factor_data::Vector{F}
    # The neighbor lists, in the sequence in which the edges were added (S4)
    const variable_to_factors::Vector{Vector{FactorNodeLabel}}
    const factor_to_variables::Vector{Vector{VariableNodeLabel}}
    # `factor_edges[f][k]` is the data of the edge between `f` and `factor_to_variables[f][k]`.
    const factor_edges::Vector{Vector{E}}
    # For a factor with many neighbors: the variable => the position in the neighbor list.
    const edge_positions::Dict{FactorNodeLabel, Dict{VariableNodeLabel, Int}}
    num_edges::Int
end

function create_storage(::Type{BipartiteStorage}, ::Type{V}, ::Type{F}, ::Type{E}) where {V, F, E}
    return BipartiteStorage{V, F, E}(
        VariableNodeLabel[],
        FactorNodeLabel[],
        V[],
        F[],
        Vector{FactorNodeLabel}[],
        Vector{VariableNodeLabel}[],
        Vector{E}[],
        Dict{FactorNodeLabel, Dict{VariableNodeLabel, Int}}(),
        0
    )
end

has_node(s::BipartiteStorage, v::VariableNodeLabel) = checkbounds(Bool, s.variables, v.label)
has_node(s::BipartiteStorage, f::FactorNodeLabel) = checkbounds(Bool, s.factors, f.label)

function add_variable!(s::BipartiteStorage{V}, data::V) where {V}
    label = VariableNodeLabel(length(s.variables) + 1)
    push!(s.variables, label)
    push!(s.variable_data, data)
    push!(s.variable_to_factors, FactorNodeLabel[])
    return label
end

function add_factor!(s::BipartiteStorage{V, F, E}, data::F) where {V, F, E}
    label = FactorNodeLabel(length(s.factors) + 1)
    push!(s.factors, label)
    push!(s.factor_data, data)
    push!(s.factor_to_variables, VariableNodeLabel[])
    push!(s.factor_edges, E[])
    return label
end

function add_edge!(s::BipartiteStorage{V, F, E}, v::VariableNodeLabel, f::FactorNodeLabel, data::E) where {V, F, E}
    has_node(s, v) || throw(ArgumentError("The storage has no variable node with label $(v)."))
    has_node(s, f) || throw(ArgumentError("The storage has no factor node with label $(f)."))
    edge_position(s, v, f) === nothing || return false
    variables_of_f = s.factor_to_variables[f.label]
    push!(s.variable_to_factors[v.label], f)
    push!(variables_of_f, v)
    push!(s.factor_edges[f.label], data)
    s.num_edges += 1
    n = length(variables_of_f)
    if n == EDGE_POSITION_INDEX_THRESHOLD + 1
        s.edge_positions[f] = Dict{VariableNodeLabel, Int}(variables_of_f[k] => k for k in 1:n)
    elseif n > EDGE_POSITION_INDEX_THRESHOLD
        s.edge_positions[f][v] = n
    end
    return true
end

# The position of `v` in the neighbor list of `f`, or `nothing` if the storage has no such edge
function edge_position(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel)
    has_node(s, f) || return nothing
    variables_of_f = s.factor_to_variables[f.label]
    if length(variables_of_f) > EDGE_POSITION_INDEX_THRESHOLD
        return get(s.edge_positions[f], v, nothing)
    end
    return findfirst(==(v), variables_of_f)
end

has_edge(s::BipartiteStorage, v::VariableNodeLabel, f::FactorNodeLabel) = edge_position(s, v, f) !== nothing

get_variable_data(s::BipartiteStorage, v::VariableNodeLabel) = has_node(s, v) ? @inbounds(s.variable_data[v.label]) : throw(KeyError(v))
get_factor_data(s::BipartiteStorage, f::FactorNodeLabel) = has_node(s, f) ? @inbounds(s.factor_data[f.label]) : throw(KeyError(f))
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
num_edges(s::BipartiteStorage) = s.num_edges
