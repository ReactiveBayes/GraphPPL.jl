"""
    get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name, index)

Get or create a variable (name) from a factor graph model and context, using an index if provided.

This function searches for a variable (name) in the factor graph model and context specified by the arguments `model` and `context`. If the variable exists, 
it returns it. Otherwise, it creates a new variable and returns it.

# Arguments
- `model::Model`: The factor graph model to search for or create the variable in.
- `context::Context`: The context to search for or create the variable in.
- `options::VariableNodeCreationOptions`: The options for a new variable (for example `kind`). The plugins can read them.
- `name`: The variable (name) to search for or create. Must be a symbol.
- `index`: Optional index for the variable. Can be an integer, a collection of integers, or `nothing`. If the index is `nothing` creates a single variable. 
If the index is an integer creates a vector-like variable. If the index is a collection of integers creates a tensor-like variable.

# Returns
The variable (name) found or created in the factor graph model and context.
"""
function get_or_create! end

get_or_create!(::Model, ::Context, name::Symbol) =
    error("Index is required in the `get_or_create!` function for variable `$(name)`")
get_or_create!(::Model, ::Context, ::VariableNodeCreationOptions, name::Symbol) =
    error("Index is required in the `get_or_create!` function for variable `$(name)`")

# Without options, the variable gets the empty options (a random variable).
get_or_create!(model::Model, context::Context, name::Symbol, index...) =
    get_or_create!(model, context, EmptyVariableNodeCreationOptions, name, index...)

"""
    get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, index)

Get or create a variable with the given name and index. As in 4.9:

- If `index` is `nothing`, returns the individual variable.
- If `index` is one integer, returns the vector collection of `name`.
- If `index` is more integers, returns the tensor collection of `name`.

# Arguments
- `model::Model`: The model interface
- `context::Context`: The context interface
- `options::VariableNodeCreationOptions`: The options for a new variable (`kind`, `value`, `link`, and keys of plugins)
- `name::Symbol`: Variable name
- `index`: `nothing`, or one or more integers

# Throws
- Error if a variable with the same name but another dimensionality already exists
"""
function get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, index::Nothing)
    throw_if_vector_variable(context, name)
    throw_if_tensor_variable(context, name)
    # As in 4.9, only an individual variable counts here (not a proxy with the same name).
    # Read from the typed dictionary (`individual_variables`): a read through `get_variable` can also give a proxy, so its result type is not concrete.
    if haskey(individual_variables(context), name)
        return individual_variables(context)[name]
    end
    return add_variable_node!(model, context, options, name, index)
end

function get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, index::Integer)
    throw_if_individual_variable(context, name)
    throw_if_tensor_variable(context, name)
    if !has_variable(context, name, index)
        add_variable_node!(model, context, options, name, index)
    end
    # The collection exists now. Read it from the typed dictionary, so that the result type is concrete (as in 4.9).
    return vector_variables(context)[name]
end

function get_or_create!(
        model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, i1::Integer, is::Vararg{Integer, M}
    ) where {M}
    throw_if_individual_variable(context, name)
    throw_if_vector_variable(context, name)
    index = (i1, is...)
    if !has_variable(context, name, index)
        add_variable_node!(model, context, options, name, index)
    end
    return get_tensor_variable(context, name, Val(M + 1))
end

"""
    get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, range::AbstractRange)

Get or create multiple vector variables for each index in the provided range.

# Arguments
- `model::Model`: The model interface
- `context::Context`: The context interface
- `name::Symbol`: Variable name
- `range::AbstractRange`: Range of indices to create variables for

# Returns
The collection of variables with the name `name` (a `ResizableArray` of labels).

# Throws
- Error if the range is empty
"""
function get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, range::AbstractRange)
    isempty(range) && error("Empty range is not allowed in the `get_or_create!` function for variable `$(name)`")
    foreach(range) do i
        get_or_create!(model, context, options, name, i)
    end
    return get_or_create!(model, context, options, name, first(range))
end

"""
    get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, r1::AbstractRange, rs::Vararg{AbstractRange})

Get or create multiple tensor variables for each combination of indices in the provided ranges.

# Arguments
- `model::Model`: The model interface
- `context::Context`: The context interface
- `name::Symbol`: Variable name
- `r1::AbstractRange`: First range of indices
- `rs::Vararg{AbstractRange}`: Remaining ranges of indices

# Returns
The collection of variables with the name `name` (a `ResizableArray` of labels).

# Throws
- Error if any of the ranges are empty
"""
function get_or_create!(
        model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, r1::AbstractRange, rs::Vararg{AbstractRange}
    )
    (isempty(r1) || any(isempty, rs)) && error("Empty range is not allowed in the `get_or_create!` function for variable `$(name)`")
    foreach(Iterators.product(r1, rs...)) do i
        get_or_create!(model, context, options, name, i...)
    end
    return get_or_create!(model, context, options, name, first(r1), first.(rs)...)
end

"""
    get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, indices...)

Fallback method for get_or_create! that handles non-standard indices. Checks if the key is in the context, otherwise throws.

# Arguments
- `model::Model`: The model interface
- `context::Context`: The context interface
- `name::Symbol`: Variable name
- `indices...`: Variable indices (any type)

# Returns
The existing variable if found in the context.

# Throws
- Error if the variable doesn't exist and cannot be created with the given indices
"""
function get_or_create!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, indices...)
    if has_variable(context, name)
        var = get_variable(context, name)
        return var
    end
    error(lazy"Cannot create a variable named `$(name)` with non-standard indices $(indices)")
end

"""
    get_if_created(model::Model, context::Context, var)

Get a variable if it already exists as a node, or create a constant node if it's a raw value.
This function handles different variable types differently:
- `VariableNodeLabel`, `ProxyLabel`, `ResizableArray`: Returns as-is
- Collections of labels: Maps `get_if_created` over each element
- Any other value: Creates a new constant node

# Arguments
- `model::Model`: The model interface
- `context::Context`: The context interface
- `var`: The variable to process

# Returns
The variable node or nodes, either as-is or newly created.
"""
get_if_created(model::Model, context::Context, var::VariableNodeLabel) = var
get_if_created(model::Model, context::Context, var::ResizableArray) = var
get_if_created(model::Model, context::Context, var::ProxyLabel) = var

get_if_created(
    model::Model,
    context::Context,
    var::Union{Tuple, AbstractArray{T}} where {T <: Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef}}
) = map((v) -> get_if_created(model, context, v), var)
# An array of any other type is a constant, unless variables of the model are among its elements, as in `[a, 1.0]`
get_if_created(model::Model, context::Context, var::Union{AbstractArray, NamedTuple}) =
    is_node_label(var) ? map(v -> get_if_created(model, context, v), var) : create_constant!(model, context, var)
get_if_created(model::Model, context::Context, var) = create_constant!(model, context, var)

create_constant!(model::Model, context::Context, var) =
    add_unique_variable_node!(model, context, VariableNodeCreationOptions(kind = VariableKindConstant, value = var), :constvar)

"""
    add_variable_node!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, index)

Add a variable node to the model, and register it in the context under `name` and `index`.
The node data gets the core fields `kind`, `value`, and `link` from `options`. The model runs the plugin hooks
with `options` (`model.md`). This function does not check if the variable exists.

Returns the label of the new variable node.
"""
function add_variable_node! end

"""
    add_local_variable_node!(model, context, name)

A new variable for a `local name ~ ...` statement. Each execution of the statement creates a new variable, also in a loop.
The context keeps it under a key such as `Symbol("x#12")`, which cannot be the name of another variable in the code of a model.
"""
function add_local_variable_node!(model::Model, context::Context, name::Symbol)
    label = new_variable_node!(model, context, EmptyVariableNodeCreationOptions, name, nothing)
    set_variable!(context, label, Symbol(name, "#", node_number(label)), nothing)
    return label
end

"""
    add_local_variable_nodes!(model, context, name, axes)

New variables for a `local name .~ ...` statement, one for each index in `axes`. See [`GraphPPL.add_local_variable_node!`](@ref).
"""
add_local_variable_nodes!(model::Model, context::Context, name::Symbol, axes) =
    map(_ -> add_local_variable_node!(model, context, name), CartesianIndices(axes))

add_variable_node!(model::Model, context::Context, name::Symbol, index) =
    add_variable_node!(model, context, EmptyVariableNodeCreationOptions, name, index)

function add_variable_node!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, index)
    label = new_variable_node!(model, context, options, name, index)
    set_variable!(context, label, name, index)
    return label
end

# Make the node data from the options and add the node to the model. The caller registers the label in the context.
function new_variable_node!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol, index)
    nodedata = new_variable_data(
        model,
        context;
        name = name,
        index = index,
        kind = get(options, :kind, VariableKindRandom),
        link = get(options, :link, nothing),
        value = get(options, :value, nothing)
    )
    return add_variable!(model, nodedata, options)
end
