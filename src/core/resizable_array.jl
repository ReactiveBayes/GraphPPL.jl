import Base: size, setindex!, getindex, show, vec

"""
    ResizableArray{T, V, N} <: AbstractArray{T, N}

A ResizableArray is an array that can grow in any dimension. It handles like a regular AbstractArray when calling `getindex`, but for `setindex!` 
it will automatically resize the array if the index is out of bounds. It is also possible to iterate over the array in the same way as for a regular array.
The data is stored internally as a recursive vector. The depth of the recursion is fixed at construction time and cannot be changed. 

# Constructor
- `ResizableArray(::Type{T})`: Create an empty resizable array of type `T` with depth 1, similar to a vector.
- `ResizableArray(::Type{T}, ::Val{N})`: Create an empty resizable array of type `T` with depth `N`, similar to AbstractArray{T, N}.
"""
struct ResizableArray{T, V <: AbstractVector, N} <: AbstractArray{T, N}
    data::V
end

ResizableArray(::Type{T}) where {T} = ResizableArray{T, Vector{T}, 1}(T[])

similar(::ResizableArray{T, V, N}) where {T, V, N} = ResizableArray(T, Val(N))

function ResizableArray(::Type{T}, ::Val{N}) where {T, N}
    data = make_recursive_vector(T, Val(N))
    V = typeof(data)
    return ResizableArray{T, V, N}(data)
end

function get_recursive_depth(v::AbstractVector)
    return 1 + get_recursive_depth(first(v))
end

get_recursive_depth(any) = 0

function recursive_eltype(::Type{<:AbstractVector{<:T}}) where {T <: AbstractArray}
    return recursive_eltype(T)
end

function recursive_eltype(::Type{<:AbstractVector{T}}) where {T}
    return T
end

function ResizableArray(array::AbstractVector{T}) where {T}
    V = recursive_eltype(typeof(array))
    return ResizableArray{V, Vector{T}, get_recursive_depth(array)}(array)
end

function make_recursive_vector(::Type{T}, ::Val{1}) where {T}
    return T[]
end

function make_recursive_vector(::Type{T}, ::Val{N}) where {T, N}
    return fill(make_recursive_vector(T, Val(N - 1)), 0)
end

# The type of `make_recursive_vector(T, Val(N))`
recursive_vector_type(::Type{T}, ::Val{1}) where {T} = Vector{T}
recursive_vector_type(::Type{T}, ::Val{N}) where {T, N} = Vector{recursive_vector_type(T, Val(N - 1))}

function Base.size(array::ResizableArray{T, V, N}) where {T, V, N}
    return recursive_size(Val(N), array.data)
end

function recursive_size(::Val{1}, vector::Vector{T}) where {T}
    return (length(vector),)
end

function recursive_size(::Val{N}, vector::Vector{T}) where {N, T <: Vector}
    l = length(vector)
    sz = map((v) -> recursive_size(Val(N - 1), v), vector)
    msz = reduce((a, b) -> max.(a, b), sz; init = ntuple(_ -> 0, N - 1))
    return (l, msz...)
end

function setindex!(array::ResizableArray{T, V, N}, value, index...) where {T, V, N}
    if !(N === length(index))
        error(lazy"Invalid index $(index) for $(array)")
    end
    recursive_setindex!(Val(N), array.data, value, index...)
    return array
end

"""
    unassigned_value(::Type{T})

The value that marks an empty slot of a `ResizableArray` with elements of type `T`, or `nothing` (the default).
An empty slot of a vector of an `isbits` type holds a random value, and `isassigned` is `true` for it.
Thus an `isbits` element type must give an unassigned value that is never a real element.
"""
unassigned_value(::Type) = nothing

# `isassigned` for one slot of an inner vector: also `false` for the unassigned value of the element type.
slot_isassigned(array::Vector{T}, index) where {T} = isassigned(array, index) && !is_unassigned(unassigned_value(T), @inbounds(array[index]))
slot_isassigned(array, index) = isassigned(array, index)
is_unassigned(::Nothing, value) = false
is_unassigned(marker, value) = value === marker

function recursive_setindex!(::Val{1}, array::Vector{T}, value::T, index) where {T}
    if index == length(array) + 1
        push!(array, value)
    elseif index > length(array) + 1
        oldlength = length(array)
        resize!(array, index)
        marker = unassigned_value(T)
        if !isnothing(marker)
            fill!(view(array, (oldlength + 1):(index - 1)), marker)
        end
        array[index] = value
    else
        array[index] = value
    end
    return nothing
end

function recursive_setindex!(::Val{N}, array::Vector{V}, value::T, findex, index...) where {N, V <: Vector, T}
    if findex > length(array)
        oldlength = length(array)
        resize!(array, findex)
        for i in (oldlength + 1):findex
            array[i] = make_recursive_vector(T, Val(N - 1))
        end
    end
    recursive_setindex!(Val(N - 1), array[findex], value, index...)
    return nothing
end

function Base.isassigned(array::ResizableArray{T, V, N}, index::Integer...)::Bool where {T, V, N}
    if length(index) !== N
        return false
    else
        return recursive_isassigned(Val(N), array.data, index)::Bool
    end
end

function recursive_isassigned(::Val{N}, array, indices)::Bool where {N}
    findex = first(indices)
    tindices = Base.tail(indices)
    if isassigned(array, findex)::Bool
        return recursive_isassigned(Val(N - 1), @inbounds(array[findex]), tindices)::Bool
    else
        return false
    end
end

function recursive_isassigned(::Val{1}, array, index::Tuple{Integer})::Bool
    return slot_isassigned(array, first(index))::Bool
end

function getindex(array::ResizableArray{T, V, N}, index::UnitRange) where {T, V, N}
    return ResizableArray(array.data[index])
end

function getindex(array::ResizableArray{T, V, N}, index::Vararg{UnitRange}) where {T, V, N}
    return ResizableArray(recursive_getindex(Val(length(index)), array.data, index...))
end

function getindex(array::ResizableArray{T, V, N}, index::Vararg{Int}) where {T, V, N}
    if !(N >= length(index))
        error(lazy"Invalid index $(index) for $(array) of shape $(size(array)))")
    end
    return recursive_getindex(Val(length(index)), array.data, index...)
end

function getindex(array::ResizableArray{T, V, N}, index::Vararg{CartesianIndex}) where {T, V, N}
    return getindex(array, first(index).I...)
end

function recursive_getindex(::Val{1}, array::Vector, index)
    return array[index]
end

# An empty slot of an `isbits` element type holds the unassigned value (for example `VariableNodeLabel(0)`).
# Reading it is an error, as reading an empty slot of a vector of a non-`isbits` type (4.9 behaviour).
function recursive_getindex(::Val{1}, array::Vector{T}, index::Integer) where {T}
    value = array[index]
    if is_unassigned(unassigned_value(T), value)
        throw(UndefRefError())
    end
    return value
end

function recursive_getindex(::Val{1}, array::Vector, index::UnitRange)
    return array[index]
end

function recursive_getindex(::Val{N}, array::Vector{V}, findex, index...) where {N, V}
    return recursive_getindex(Val(N - 1), array[findex], index...)
end

function recursive_getindex(::Val{N}, array::Vector{V}, findex::UnitRange, index...) where {N, V}
    return [recursive_getindex(Val(N - 1), array[i], index...) for i in findex]
end

function Base.show(io::IO, array::ResizableArray{T, V, N}) where {T, V, N}
    print(io, "ResizableArray{$T,$N}(")
    show(io, array.data)
    return print(io, ")")
end

function vec(array::ResizableArray{T, V, N}) where {T, V, N}
    result = T[]
    for index in CartesianIndices(size(array))
        if isassigned(array, index.I...)::Bool
            push!(result, array[index.I...])
        end
    end
    return result
end

# `ResizableArray` is an `AbstractArray`, so `length` (and thus `collect`, `map`, broadcasting, ...)
# reports the maximum extent, not the number of assigned elements. Silently skipping unassigned slots
# would therefore break the iteration protocol and leave uninitialized memory in the result, so
# iteration over a ragged or sparsely filled array fails loudly instead. Use `vec` to traverse
# only the assigned elements.
function __resizable_array_checked_getindex(array::ResizableArray, index::CartesianIndex)
    if !(isassigned(array, index.I...)::Bool)
        error(
            lazy"Cannot iterate over `ResizableArray` at index $(index.I) because this slot is unassigned. Ragged or sparsely filled arrays cannot be iterated densely, use `GraphPPL.vec(array)` to iterate over the assigned elements only."
        )
    end
    return array[index.I...]
end

function Base.iterate(array::ResizableArray)
    # We want to emulate the same iteration protocol as for the `Array` structure
    # which iterates over the last dimension first
    indx = CartesianIndices(size(array))
    piterate = iterate(indx)
    # An empty array has nothing to iterate over
    if isnothing(piterate)
        return nothing
    end
    pindex, pstate = piterate
    return (__resizable_array_checked_getindex(array, pindex), isnothing(pstate) ? nothing : (indx, pstate))
end

function Base.iterate(array::ResizableArray, state)
    if isnothing(state)
        return nothing
    end
    indx, pstate = state
    niterate = iterate(indx, pstate)
    if isnothing(niterate)
        return nothing
    end
    nindex, nstate = niterate
    return (__resizable_array_checked_getindex(array, nindex), isnothing(nstate) ? nothing : (indx, nstate))
end

__length(array::ResizableArray{T, V, N}) where {T, V, N} = __recursive_length(Val(N), array.data)

function __recursive_length(::Val{N}, array) where {N}
    if length(array) == 0
        return 0
    end
    return sum((arr) -> __recursive_length(Val(N - 1), arr), array)
end

__recursive_length(::Val{1}, array) = length(array) == 0 ? 0 : sum((x) -> slot_isassigned(array, x), 1:length(array))

function flattened_index(array::ResizableArray{T, V, N}, index::NTuple{N, Int}) where {T, V, N}
    return __flattened_index(Val(N), array.data, index...)
end

flattened_index(array::ResizableArray{T, V, 1}, index::Int) where {T, V} = __flattened_index(Val(1), array.data, index)

function __flattened_index(::Val{1}, array::Vector{T}, index) where {T}
    if slot_isassigned(array, index)
        return index
    else
        return sum((x) -> slot_isassigned(array, x), 1:index)
    end
end

function __flattened_index(::Val{N}, array::Vector{V}, findex, index...) where {N, V}
    if findex == 1
        return __flattened_index(Val(N - 1), array[findex], index...)
    else
        return sum(i -> __recursive_length(Val(N - 1), array[i]), 1:(findex - 1)) + __flattened_index(Val(N - 1), array[findex], index...)
    end
end

# `flattened_index` sums the lengths of every slice before `index`, so resolving the index of each
# element of an array is quadratic in its size. While constraints are applied the model is complete,
# so the plugin binds a cache of those prefix sums per array (see `with_flattened_index_cache`).
const FLATTENED_INDEX_CACHE_KEY = :graphppl_flattened_index_cache

with_flattened_index_cache(f) = task_local_storage(f, FLATTENED_INDEX_CACHE_KEY, IdDict{Any, Vector{Int}}())

function cached_flattened_index(array::ResizableArray{T, V, N}, index::NTuple{N, Int}) where {T, V, N}
    cache = get(task_local_storage(), FLATTENED_INDEX_CACHE_KEY, nothing)
    cache === nothing && return flattened_index(array, index)
    prefix = get!(cache::IdDict{Any, Vector{Int}}, array.data) do
        counts = map(slice -> __recursive_length(Val(N - 1), slice), array.data)
        return pushfirst!(cumsum(counts), 0)
    end
    findex = first(index)
    return prefix[findex] + __flattened_index(Val(N - 1), array.data[findex], Base.tail(index)...)
end
cached_flattened_index(array::ResizableArray{T, V, 1}, index::NTuple{1, Int}) where {T, V} = flattened_index(array, first(index))

function Base.first(array::ResizableArray{T, V, N}) where {T, V, N}
    for index in CartesianIndices(size(array)) #TODO improve performance of this function since it uses splatting
        if isassigned(array, index.I...)::Bool
            return array[index.I...]
        end
    end
    return
end

function first_with_index(array::ResizableArray{T, V, N}) where {T, V, N}
    for index in CartesianIndices(size(array)) #TODO improve performance of this function since it uses splatting
        if isassigned(array, index.I...)::Bool
            return (index, array[index.I...])
        end
    end
    return
end

function last_with_index(array::ResizableArray{T, V, N}) where {T, V, N}
    for index in reverse(CartesianIndices(reverse(size(array)))) #TODO improve performance of this function since it uses splatting
        if isassigned(array, reverse(index.I)...)::Bool
            return (CartesianIndex(reverse(index.I)), array[reverse(index.I)...])
        end
    end
    return
end
