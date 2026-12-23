# The context. Specification: architecture/05-building-blocks/context.md (invariants C1 to C5).

"""
    factor_key(fform)

The key under which factors of `fform` are counted and identified in a context: a function or a type
is its own key, and any other object, such as a distribution instance on the right of `~`, is keyed by
its type, so its value is never hashed or compared. Hashing a value can be expensive, or impossible,
as for arrays traced by a compiler; and equal values, such as `Beta(1, 1)` and `Beta(1.0, 1.0)`, must
not share an identifier.
"""
factor_key(fform::Union{Function, Type}) = fform
factor_key(::F) where {F} = F

"""
    FactorID(fform, index)

Identifies a factor node or a child context in its parent context: the `index`-th call of `fform`.
Two identifiers are equal if their indices and their [`factor_key`](@ref)s are equal.
"""
struct FactorID{F}
    fform::F
    index::Int64
end

get_functional_form(id::FactorID) = id.fform
get_index(id::FactorID) = id.index

Base.show(io::IO, id::FactorID) = print(io, "(", get_functional_form(id), ", ", get_index(id), ")")
Base.:(==)(id1::FactorID, id2::FactorID) = id1.index == id2.index && factor_key(id1.fform) == factor_key(id2.fform)
Base.hash(id::FactorID, h::UInt) = hash(factor_key(id.fform), hash(id.index, h))

"""
    Context

Keeps the names and the hierarchy of one model call or submodel call: the variables by name,
the factor nodes and the child contexts by [`FactorID`](@ref), the node creation options of the call,
and its return value. See `architecture/05-building-blocks/context.md`.
"""
mutable struct Context
    const depth::Int64
    const fform::Function
    const prefix::String
    const parent::Union{Context, Nothing}
    const submodel_counts::UnorderedDictionary{Any, Int}
    const children::UnorderedDictionary{FactorID, Context}
    const factor_nodes::UnorderedDictionary{FactorID, FactorNodeLabel}
    const individual_variables::UnorderedDictionary{Symbol, VariableNodeLabel}
    const vector_variables::UnorderedDictionary{Symbol, ResizableArray{VariableNodeLabel, Vector{VariableNodeLabel}, 1}}
    const tensor_variables::UnorderedDictionary{Symbol, ResizableArray{VariableNodeLabel}}
    const proxies::UnorderedDictionary{Symbol, ProxyLabel}
    const returnval::Ref{Any}
    const options::FactorNodeCreationOptions
end

function Context(depth::Int, fform::Function, prefix::String, parent::Union{Context, Nothing}, options::FactorNodeCreationOptions)
    return Context(
        depth,
        fform,
        prefix,
        parent,
        UnorderedDictionary{Any, Int}(),
        UnorderedDictionary{FactorID, Context}(),
        UnorderedDictionary{FactorID, FactorNodeLabel}(),
        UnorderedDictionary{Symbol, VariableNodeLabel}(),
        UnorderedDictionary{Symbol, ResizableArray{VariableNodeLabel, Vector{VariableNodeLabel}, 1}}(),
        UnorderedDictionary{Symbol, ResizableArray{VariableNodeLabel}}(),
        UnorderedDictionary{Symbol, ProxyLabel}(),
        Ref{Any}(),
        options
    )
end

"""
    Context(fform = identity)

Make a root context for the model function `fform`.
"""
Context(fform::Function) = Context(0, fform, "", nothing, EmptyFactorNodeCreationOptions)
Context() = Context(identity)

# The next index of `fform` in `context`. Factor nodes and children of one `fform` share one counter (C2).
function next_factor_id!(context::Context, fform::F) where {F}
    # One hash lookup: `gettoken!` inserts the key if it is not there
    counts = context.submodel_counts
    (found, token) = gettoken!(counts, factor_key(fform))
    index = found ? gettokenvalue(counts, token) + 1 : 1
    settokenvalue!(counts, token, index)
    return FactorID(fform, index)
end

"""
    create_child_context(parent::Context, fform, options::FactorNodeCreationOptions, interfaces::NamedTuple)

Make the context of a submodel call of `fform` in `parent`, add it to the children of `parent` under the
next `FactorID`, and add a proxy for each `ProxyLabel` in `interfaces` (the Markov blanket of the call).
Other objects in `interfaces` are constants, and the child does not keep them.
"""
function create_child_context(parent::Context, fform::F, options::FactorNodeCreationOptions, interfaces::NamedTuple) where {F}
    prefix = isempty(parent.prefix) ? string(fform) : string(parent.prefix, "_", fform)
    child = Context(parent.depth + 1, fform, prefix, parent, options)
    set!(parent.children, next_factor_id!(parent, fform), child)
    # `map` over the two tuples is unrolled, so each call has a known type of the object
    map(keys(interfaces), values(interfaces)) do name_in_child, object_in_parent
        if object_in_parent isa ProxyLabel
            set!(child.proxies, name_in_child, object_in_parent)
        end
        return nothing
    end
    return child
end

# Properties

get_depth(context::Context) = context.depth
get_functional_form(context::Context) = context.fform
get_prefix(context::Context) = context.prefix

"""
    get_parent(context::Context)

The context of the parent model, or `nothing` for the top model.
"""
get_parent(context::Context) = context.parent
get_short_name(context::Context) = string(context.prefix)
get_options(context::Context) = context.options

"""
    get_return_value(context::Context)

The value that the model function returned. Variables in it are labels.
"""
get_return_value(context::Context) = context.returnval[]
set_return_value!(context::Context, value) = context.returnval[] = postprocess_return_value(value)

# The return value keeps labels, not `VariableRef`s or `ProxyLabel`s. The two types add methods in their files.
postprocess_return_value(value) = value
postprocess_return_value(value::Tuple) = map(postprocess_return_value, value)
postprocess_return_value(value::NamedTuple) = map(postprocess_return_value, value)

function get_path_to_root(context::Context)
    path = Context[context]
    while get_parent(context) !== nothing
        context = get_parent(context)
        push!(path, context)
    end
    return path
end

# Variables

individual_variables(context::Context) = context.individual_variables
vector_variables(context::Context) = context.vector_variables
tensor_variables(context::Context) = context.tensor_variables
proxies(context::Context) = context.proxies

# The dictionary of the tensor variables does not know the number of the dimensions of its arrays.
# These functions give the concrete type of the array for `N` indices, so that the callers are type stable.
tensor_variable_type(::Val{N}) where {N} = ResizableArray{VariableNodeLabel, recursive_vector_type(VariableNodeLabel, Val(N)), N}

"The tensor variable `name` with `N` dimensions. Throws an error if `name` has another number of dimensions."
get_tensor_variable(context::Context, name::Symbol, dims::Val) = context.tensor_variables[name]::tensor_variable_type(dims)

"""
    has_variable(context, name)
    has_variable(context, name, index)

Without `index`: `true` if `name` is a variable of any kind, or a proxy.
With `index` (`nothing`, an integer, or a tuple of integers): `true` if the variable `name` exists at `index`.
"""
function has_variable(context::Context, name::Symbol)
    return haskey(context.individual_variables, name) ||
           haskey(context.vector_variables, name) ||
           haskey(context.tensor_variables, name) ||
           haskey(context.proxies, name)
end

has_variable(context::Context, name::Symbol, ::Nothing) = haskey(context.individual_variables, name) || haskey(context.proxies, name)
has_variable(context::Context, name::Symbol, index::Integer) =
    haskey(context.vector_variables, name) && isassigned(context.vector_variables[name], index)
function has_variable(context::Context, name::Symbol, index::NTuple{N, Integer}) where {N}
    haskey(context.tensor_variables, name) || return false
    array = context.tensor_variables[name]
    return array isa tensor_variable_type(Val(N)) && isassigned(array, index...)
end

"""
    get_variable(context, name)
    get_variable(context, name, index)
    get_variable(context, ivar::IndexedVariable)

Without `index`: the label, the collection, or the proxy of `name`. With `index`: the label of `name` at `index`.
Throws a `KeyError` if `name` does not exist.
"""
function get_variable(context::Context, name::Symbol)
    if haskey(context.individual_variables, name)
        return context.individual_variables[name]
    elseif haskey(context.vector_variables, name)
        return context.vector_variables[name]
    elseif haskey(context.tensor_variables, name)
        return context.tensor_variables[name]
    elseif haskey(context.proxies, name)
        return context.proxies[name]
    end
    throw(KeyError(name))
end

function get_variable(context::Context, name::Symbol, ::Nothing)
    if haskey(context.individual_variables, name)
        return context.individual_variables[name]
    elseif haskey(context.proxies, name)
        return context.proxies[name]
    end
    throw(KeyError(name))
end
get_variable(context::Context, name::Symbol, index::Integer) = context.vector_variables[name][index]
get_variable(context::Context, name::Symbol, index::Tuple) = context.tensor_variables[name][index...]

get_variable(context::Context, ivar::IndexedVariable{Nothing}) = get_variable(context, get_name(ivar))
get_variable(context::Context, ivar::IndexedVariable) = get_element(get_variable(context, get_name(ivar)), ivar)

# The element of a collection that `x[i]` or `x[i, j]` selects in `@constraints` or `@meta`
get_element(collection, ivar::IndexedVariable) = collection[get_index(ivar)]
get_element(collection, ivar::IndexedVariable{<:Tuple}) = collection[get_index(ivar)...]
get_element(::VariableNodeLabel, ivar::IndexedVariable) =
    error(lazy"`$(get_name(ivar))` is a single variable, but `$ivar` uses an index. Remove the index.")

"""
    set_variable!(context, label::VariableNodeLabel, name, index)
    set_variable!(context, proxy::ProxyLabel, name)

Add `label` under `name` and `index` (`nothing`, an integer, or a tuple of integers). Makes the collection if necessary.
"""
set_variable!(context::Context, label::VariableNodeLabel, name::Symbol, ::Nothing) = set!(context.individual_variables, name, label)

function set_variable!(context::Context, label::VariableNodeLabel, name::Symbol, index::Integer)
    if !haskey(context.vector_variables, name)
        set!(context.vector_variables, name, ResizableArray(VariableNodeLabel, Val(1)))
    end
    context.vector_variables[name][index] = label
    return label
end

function set_variable!(context::Context, label::VariableNodeLabel, name::Symbol, index::NTuple{N, Integer}) where {N}
    if !haskey(context.tensor_variables, name)
        set!(context.tensor_variables, name, ResizableArray(VariableNodeLabel, Val(N)))
    end
    array = context.tensor_variables[name]
    if array isa tensor_variable_type(Val(N))
        array[index...] = label
    else
        array[index...] = label # `setindex!` throws the error for another number of dimensions
    end
    return label
end

set_variable!(context::Context, proxy::ProxyLabel, name::Symbol) = set!(context.proxies, name, proxy)
set_variable!(context::Context, proxy::ProxyLabel, name::Symbol, ::Nothing) = set_variable!(context, proxy, name)

throw_if_individual_variable(context::Context, name::Symbol) =
    haskey(context.individual_variables, name) ? error("Variable $name is already an individual variable in the model") : nothing
throw_if_vector_variable(context::Context, name::Symbol) =
    haskey(context.vector_variables, name) ? error("Variable $name is already a vector variable in the model") : nothing
throw_if_tensor_variable(context::Context, name::Symbol) =
    haskey(context.tensor_variables, name) ? error("Variable $name is already a tensor variable in the model") : nothing

# Factor nodes and children

"""
    factor_nodes(context::Context)

The factor nodes of the context (not of its children), as a dictionary from [`FactorID`](@ref) to `FactorNodeLabel`.
"""
factor_nodes(context::Context) = context.factor_nodes

"""
    children(context::Context)

The contexts of the submodels, as a dictionary from [`FactorID`](@ref) to `Context`.
"""
children(context::Context) = context.children

"""
    add_factor_node!(context, fform, label::FactorNodeLabel)

Add `label` under the next `FactorID` of `fform`. Returns the `FactorID`.
"""
function add_factor_node!(context::Context, fform::F, label::FactorNodeLabel) where {F}
    id = next_factor_id!(context, fform)
    set!(context.factor_nodes, id, label)
    return id
end

"""
    has_factor_node(context::Context, id::FactorID)
    has_factor_node(context::Context, fform, index::Integer)

`true` if [`get_factor_node`](@ref) with the same arguments finds a factor node.
"""
has_factor_node(context::Context, id::FactorID) = haskey(context.factor_nodes, id)
has_factor_node(context::Context, fform, index::Integer) = has_factor_node(context, FactorID(fform, index))
"""
    get_factor_node(context::Context, id::FactorID)
    get_factor_node(context::Context, fform, index::Integer)

The label of a factor node of the context, for example `get_factor_node(context, Normal, 1)` for the first `Normal` node.
Throws a `KeyError` if the context has no such factor node. For a submodel, use [`get_child`](@ref).
"""
get_factor_node(context::Context, id::FactorID) = has_factor_node(context, id) ? context.factor_nodes[id] : throw(KeyError(id))
get_factor_node(context::Context, fform, index::Integer) = get_factor_node(context, FactorID(fform, index))

"""
    has_child(context::Context, id::FactorID)
    has_child(context::Context, fform, index::Integer)

`true` if [`get_child`](@ref) with the same arguments finds a submodel.
"""
has_child(context::Context, id::FactorID) = haskey(context.children, id)
has_child(context::Context, fform, index::Integer) = has_child(context, FactorID(fform, index))
"""
    get_child(context::Context, id::FactorID)
    get_child(context::Context, fform, index::Integer)

The context of a submodel of the context, for example `get_child(context, submodel, 1)`.
Throws a `KeyError` if the context has no such submodel.
"""
get_child(context::Context, id::FactorID) = has_child(context, id) ? context.children[id] : throw(KeyError(id))
get_child(context::Context, fform, index::Integer) = get_child(context, FactorID(fform, index))

function Base.show(io::IO, mime::MIME"text/plain", context::Context)
    iscompact = get(io, :compact, false)::Bool

    if iscompact
        print(io, "Context(", get_short_name(context), " | ")
        nvariables =
            length(context.individual_variables) +
            length(context.vector_variables) +
            length(context.tensor_variables) +
            length(context.proxies)
        nfactornodes = length(context.factor_nodes)
        print(io, nvariables, " variables, ", nfactornodes, " factor nodes")
        if !isempty(context.children)
            print(io, ", ", length(context.children), " children")
        end
        print(io, ")")
    else
        indentation = get(io, :indentation, 0)::Int
        indentationstr = " "^indentation
        indentationstrp1 = " "^(indentation + 1)
        println(io, indentationstr, "Context(", get_short_name(context), ")")
        println(io, indentationstrp1, "Individual variables: ", keys(individual_variables(context)))
        println(io, indentationstrp1, "Vector variables: ", keys(vector_variables(context)))
        println(io, indentationstrp1, "Tensor variables: ", keys(tensor_variables(context)))
        println(io, indentationstrp1, "Proxies: ", keys(proxies(context)))
        println(io, indentationstrp1, "Factor nodes: ", collect(keys(factor_nodes(context))))
        if !isempty(context.children)
            println(io, indentationstrp1, "Children: ", map(get_short_name, values(context.children)))
        end
    end
end
