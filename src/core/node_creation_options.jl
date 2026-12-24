"""
    FactorNodeCreationOptions(namedtuple)

Options for creating a factor node in a probabilistic graphical model. These are typically coming from the `where {}` block
in the `@model` macro, but can also be created manually. Expects a `NamedTuple` as an input.
The model gives the options to `on_factor!` of each plugin.

# Fields
- `options::N`: A NamedTuple or `nothing`.

# Examples
```julia
options = FactorNodeCreationOptions(created_by = :(x ~ Normal(0, 1)))

# Create empty options
empty_options = FactorNodeCreationOptions(nothing)
```
"""
struct FactorNodeCreationOptions{N}
    options::N
end

"""
    VariableNodeCreationOptions(namedtuple)

Options for creating a variable node in a probabilistic graphical model. Expects a `NamedTuple` as an input.
The model reads the core fields `kind`, `value`, and `link` from the options. The model gives the options to
`on_variable!` of each plugin, so a plugin can read its own keys, for example `factorized`.

# Fields
- `options::N`: A NamedTuple or `nothing`.

# Examples
```julia
options = VariableNodeCreationOptions(kind = :data, factorized = true)

# Create empty options
empty_options = VariableNodeCreationOptions(nothing)
```
"""
struct VariableNodeCreationOptions{N}
    options::N
end

const EmptyFactorNodeCreationOptions = FactorNodeCreationOptions{Nothing}(nothing)
const EmptyVariableNodeCreationOptions = VariableNodeCreationOptions{Nothing}(nothing)

for T in (:FactorNodeCreationOptions, :VariableNodeCreationOptions)
    @eval begin
        $T(; kwargs...) = convert($T, kwargs)

        Base.convert(::Type{$T}, ::@Kwargs{}) = $T(nothing)
        Base.convert(::Type{$T}, options) = $T(NamedTuple(options))
        Base.convert(::Type{$T}, options::$T) = options

        Base.haskey(options::$T, key::Symbol) = haskey(options.options, key)
        Base.getindex(options::$T, keys...) = getindex(options.options, keys...)
        Base.getindex(options::$T, keys::NTuple{N, Symbol}) where {N} = $T(getindex(options.options, keys))
        Base.keys(options::$T) = keys(options.options)
        Base.get(options::$T, key::Symbol, default) = get(options.options, key, default)

        # Fast fallback for empty options
        Base.haskey(::$T{Nothing}, key::Symbol) = false
        Base.getindex(::$T{Nothing}, keys...) = error("type `$($T){Nothing}` has no field $(keys)")
        Base.keys(::$T{Nothing}) = ()
        Base.get(::$T{Nothing}, key::Symbol, default) = default

        with_options(::$T{Nothing}, options::NamedTuple) = $T(options)
        with_options(options::$T, extra::NamedTuple) = $T((; options.options..., extra...))

        without_options(::$T{Nothing}, ::Val) = $T(nothing)

        function without_options(options::$T, ::Val{K}) where {K}
            newoptions = options.options[filter(key -> key ∉ K, keys(options.options))]
            # Should be compiled out, there are tests for it
            if isempty(newoptions)
                return $T(nothing)
            else
                return $T(newoptions)
            end
        end
    end
end

"""
    with_options(options, extra::NamedTuple)

Combine the node creation `options` with the additional options in `extra`.
Returns new options of the same type.

# Examples
```julia
original = FactorNodeCreationOptions(created_by = :(x ~ Normal(0, 1)))
extended = with_options(original, (tag = :prior,))
```
"""
function with_options end

"""
    without_options(options, ::Val{K})

Returns new node creation options of the same type, without the keys `K`.

# Examples
```julia
options = VariableNodeCreationOptions(kind = :random, value = 0.5)
filtered = without_options(options, Val((:value,)))  # Removes the :value key
```
"""
function without_options end
