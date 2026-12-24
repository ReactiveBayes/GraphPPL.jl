"""
    add_atomic_factor_node!(model::Model, context::Context, options::FactorNodeCreationOptions, fform)

Add an atomic factor node to the model.
The function makes a new `FactorNodeData`, adds it to the model (this runs the `on_factor!` hooks of the plugins),
and adds the new label to the context.

Args:
    - `model::Model`: The model to which the node is added.
    - `context::Context`: The context to which the symbol is added.
    - `options::FactorNodeCreationOptions`: The options for the creation process, used by plugins.
    - `fform::Any`: The functional form of the node.

Returns:
    - A tuple `(label, nodedata)`: the new `FactorNodeLabel` and its `FactorNodeData`.
"""
function add_atomic_factor_node! end

function add_atomic_factor_node!(
        model::Model, context::Context, options::FactorNodeCreationOptions, fform::F
    ) where {F}
    nodedata = new_factor_data(model, context, fform)
    label = add_factor!(model, nodedata, options)
    add_factor_node!(context, fform, label)
    return label, nodedata
end

"""
    connect_interface!(model, factor::FactorNodeLabel, variable, interface_name::Symbol[, index])

Connect the interface `interface_name` of the factor node to `variable`: a label, a proxy, a `VariableRef`, or a collection of them.
A collection gets one edge for each element, with the indices 1, 2, ... Each edge goes through the model write function
`add_edge!(model, variable, factor, data)` (invariants M1 and M4). In 4.9 this function was the `add_edge!` method with the factor first.
"""
function connect_interface!(
        model::Model,
        factor_node_id::FactorNodeLabel,
        variable_node_id::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
        interface_name::Symbol
    )
    return connect_interface!(model, factor_node_id, variable_node_id, interface_name, nothing)
end

function connect_interface!(
        model::Model,
        factor_node_id::FactorNodeLabel,
        variable_node_id::Union{AbstractArray, Tuple, NamedTuple},
        interface_name::Symbol
    )
    return connect_interface!(model, factor_node_id, variable_node_id, interface_name, 1)
end

connect_interface!(
    model::Model,
    factor_node_id::FactorNodeLabel,
    variable_node_id::Union{<:ProxyLabel, <:VariableNodeLabel},
    interface_name::Symbol,
    index
) = connect_interface!(model, factor_node_id, unroll(variable_node_id), interface_name, index)

function connect_interface!(
        model::Model, factor_node_id::FactorNodeLabel, variable_node_id::VariableNodeLabel, interface_name::Symbol, index
    )
    edgedata = new_edge_data(model, interface_name, index)
    # The model throws an error for a duplicate edge (invariant M4).
    add_edge!(model, variable_node_id, factor_node_id, edgedata)
    return true
end

function connect_interface!(
        model::Model,
        factor_node_id::FactorNodeLabel,
        variable_nodes::Union{AbstractArray, Tuple, NamedTuple},
        interface_name::Symbol,
        index
    )
    for element in variable_nodes
        # A proxy can stand for a collection, which takes one index for each of its elements
        variable_node = element isa VariableRef ? get_if_created(model, element.context, element) : unroll(element)
        connect_interface!(model, factor_node_id, variable_node, interface_name, index)
        index += increase_index(variable_node)
    end
    return
end

increase_index(any) = 1
increase_index(x::AbstractArray) = length(x)

struct MixedArguments{A <: Tuple, K <: NamedTuple}
    args::A
    kwargs::K
end

"""
    StaticInterfaces{I}

A type that represents a statically defined set of interfaces for a node in a probabilistic graphical model.
The interfaces are encoded in the type parameter `I` as a tuple of symbols, enabling compile-time reasoning
about interface names and structure.

This implementation provides better performance through type stability and compile-time validation,
but requires that interface names are known at compile time.
"""
struct StaticInterfaces{I} end

StaticInterfaces(I::Tuple) = StaticInterfaces{I}()
Base.getindex(::StaticInterfaces{I}, index) where {I} = I[index]

function Base.convert(::Type{NamedTuple}, ::StaticInterfaces{I}, t::Tuple) where {I}
    return NamedTuple{I}(t)
end

"""
    StaticInterfaceAliases{A}

A type that represents a statically defined set of interface aliases for a node in a probabilistic graphical model.
The aliases are encoded in the type parameter `A` as a tuple of pairs of symbols, where each pair maps an alias
to its corresponding interface name.

This implementation provides better performance through type stability and compile-time validation,
but requires that interface aliases are known at compile time.
"""
struct StaticInterfaceAliases{A} end

StaticInterfaceAliases(A::Tuple) = StaticInterfaceAliases{A}()

get_interface_aliases(model::Model, fform::F, interfaces::StaticInterfaces) where {F} =
    get_interface_aliases(get_interface_aliases(model, fform), interfaces)

function get_interface_aliases(::StaticInterfaceAliases{aliases}, ::StaticInterfaces{interfaces}) where {aliases, interfaces}
    return StaticInterfaces(
        reduce(aliases; init = interfaces) do acc, alias
            from, to = alias
            return replace(acc, from => to)
        end
    )
end

"""
    missing_interfaces(model::Model, fform, val, known_interfaces::NamedTuple)

Returns the interfaces that are missing for a node. This is used when inferring the interfaces for a node that is composite.

# Arguments
- `model::Model`: The model. Its strategy gives the interfaces of `fform`.
- `fform`: The functional form of the node.
- `val`: The value of the amount of interfaces the node is supposed to have. This is a `Static.StaticInt` object.
- `known_interfaces`: The known interfaces for the node.

# Returns
- `missing_interfaces`: A `StaticInterfaces` object with the missing interfaces.
"""
function missing_interfaces(model::Model, fform::F, val, known_interfaces::NamedTuple) where {F}
    return missing_interfaces(get_interfaces(model, fform, val), StaticInterfaces(keys(known_interfaces)))
end

function missing_interfaces(
        ::StaticInterfaces{all_interfaces}, ::StaticInterfaces{present_interfaces}
    ) where {all_interfaces, present_interfaces}
    return StaticInterfaces(filter(interface -> interface ∉ present_interfaces, all_interfaces))
end

function prepare_interfaces(model::Model, fform::F, lhs_interface, rhs_interfaces::NamedTuple) where {F}
    missing_interface = missing_interfaces(model, fform, static(length(rhs_interfaces)) + static(1), rhs_interfaces)
    return prepare_interfaces(missing_interface, fform, lhs_interface, rhs_interfaces)
end

function prepare_interfaces(::StaticInterfaces{I}, fform::F, lhs_interface, rhs_interfaces::NamedTuple) where {I, F}
    if length(I) == 0
        n = "\n"
        error(
            lazy"Node '$(fform)' needs to be defined with one unspecified interface.$(n)$(n)Node '$(fform)' is currently specified with all interfaces: $(keys(rhs_interfaces)), but one needs to be left out."
        )
    elseif length(I) > 1
        n = "\n"
        error(
            lazy"Node '$(fform)' is defined with too few interfaces (arguments), you need $(length(I)-1) more.$(n)$(n)Currently specified interfaces are: $(keys(rhs_interfaces)). Possible missing interfaces are: $(I), but check the documentation to see the specification options."
        )
    end
    missing_interface = first(I)
    return NamedTuple{(missing_interface, keys(rhs_interfaces)...)}((lhs_interface, values(rhs_interfaces)...))
end

# Multi-output: lhs_interfaces is a Tuple of multiple interfaces (positional)
function prepare_interfaces(model::Model, fform::F, lhs_interfaces::Tuple, rhs_interfaces::NamedTuple) where {F}
    n_lhs = length(lhs_interfaces)
    missing = missing_interfaces(model, fform, static(length(rhs_interfaces) + n_lhs), rhs_interfaces)
    return prepare_interfaces_multi(missing, fform, lhs_interfaces, rhs_interfaces)
end

function prepare_interfaces_multi(::StaticInterfaces{I}, fform::F, lhs_interfaces::Tuple, rhs_interfaces::NamedTuple) where {I, F}
    if length(I) != length(lhs_interfaces)
        error(lazy"`$(fform)` needs a value for the interfaces $(I), but the left side of `~` has $(length(lhs_interfaces)) variables. The keyword arguments are $(keys(rhs_interfaces)).")
    end
    all_keys = (I..., keys(rhs_interfaces)...)
    all_vals = (lhs_interfaces..., values(rhs_interfaces)...)
    return NamedTuple{all_keys}(all_vals)
end

# Named-output: lhs_interfaces is a NamedTuple (kwarg-style, e.g. (a = m_a, b = m_b) ~ sub(x = x))
function prepare_interfaces(model::Model, fform::F, lhs_interfaces::NamedTuple, rhs_interfaces::NamedTuple) where {F}
    for k in keys(lhs_interfaces)
        if k ∈ keys(rhs_interfaces)
            error(lazy"Interface ':$(k)' of '$(fform)' is specified on both LHS and RHS.")
        end
    end
    merged = merge(lhs_interfaces, rhs_interfaces)
    all_ifaces = get_interfaces(model, fform, static(length(merged)))
    valid_names = interface_names(all_ifaces)
    for k in keys(lhs_interfaces)
        if k ∉ valid_names
            error(lazy"Interface ':$(k)' does not exist in '$(fform)'. Valid interfaces are: $(valid_names).")
        end
    end
    return merged
end

interface_names(::StaticInterfaces{I}) where {I} = I

function materialize_interface(model, context, interface)
    return get_if_created(model, context, unroll(interface))
end

function materialize_interfaces(model, context, interfaces)
    return map(interface -> materialize_interface(model, context, interface), interfaces)
end

function sort_interfaces(model::Model, fform::F, defined_interfaces::NamedTuple) where {F}
    return sort_interfaces(get_interfaces(model, fform, static(length(defined_interfaces))), defined_interfaces)
end

function sort_interfaces(::StaticInterfaces{I}, defined_interfaces::NamedTuple) where {I}
    return defined_interfaces[I]
end

function materialize_factor_node!(
        model::Model, context::Context, options::FactorNodeCreationOptions, fform::F, interfaces::NamedTuple
    ) where {F}
    factor_node_id, factor_node_data = add_atomic_factor_node!(model, context, options, fform)
    # `map` over the two tuples is unrolled, so each call has a known type of the interface
    map(keys(interfaces), values(interfaces)) do interface_name, interface
        connect_interface!(model, factor_node_id, interface, interface_name)
        return nothing
    end
    return factor_node_id, factor_node_data
end

# maybe change name
is_node_label(x) = false
is_node_label(x::AbstractArray) = any(element -> is_node_label(element), x)
# An array of numbers, or of arrays of numbers, holds no label; its elements are not visited, which a
# compiler tracing the array may not allow
is_node_label(x::AbstractArray{<:Number}) = false
is_node_label(x::AbstractArray{<:AbstractArray{<:Number}}) = false
is_node_label(x::VariableNodeLabel) = true
is_node_label(x::ProxyLabel) = true
is_node_label(x::VariableRef) = true
is_node_label(x::NamedTuple) = any(is_node_label, values(x))

function contains_node_label(collection::Tuple)
    return any(element -> is_node_label(element), collection) ? True() : False()
end

function contains_node_label(collection::NamedTuple)
    return any(element -> is_node_label(element), values(collection)) ? True() : False()
end

function contains_node_label(collection::MixedArguments)
    return contains_node_label(collection.args) | contains_node_label(collection.kwargs)
end

# TODO improve documentation

function make_node!(model::Model, ctx::Context, fform::F, lhs_interfaces, rhs_interfaces) where {F}
    return make_node!(model, ctx, EmptyFactorNodeCreationOptions, fform, lhs_interfaces, rhs_interfaces)
end

make_node!(
    model::Model, ctx::Context, options::FactorNodeCreationOptions, fform::F, lhs_interface, rhs_interfaces
) where {F} = make_node!(get_node_type(model, fform), model, ctx, options, fform, lhs_interface, rhs_interfaces)

# if it is composite, we assume it should be materialized and it is stochastic
# TODO: shall we not assume that the `Composite` node is necessarily stochastic?
make_node!(
    nodetype::Composite,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface,
    rhs_interfaces
) where {F} = make_node!(True(), nodetype, Stochastic(), model, ctx, options, fform, lhs_interface, rhs_interfaces)

# If a node is an object and not a function, we materialize it as a stochastic atomic node
make_node!(
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface,
    rhs_interfaces::Nothing
) where {F} = make_node!(True(), Atomic(), Stochastic(), model, ctx, options, fform, lhs_interface, NamedTuple{}())

# If node is Atomic, check stochasticity
make_node!(
    ::Atomic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface,
    rhs_interfaces
) where {F} = make_node!(Atomic(), get_node_behaviour(model, fform), model, ctx, options, fform, lhs_interface, rhs_interfaces)

# If a node is deterministic, we check if there are any node labels in the rhs_interfaces (direct check if node should be materialized)
make_node!(
    atomic::Atomic,
    deterministic::Deterministic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface,
    rhs_interfaces
) where {F} =
    make_node!(contains_node_label(rhs_interfaces), atomic, deterministic, model, ctx, options, fform, lhs_interface, rhs_interfaces)

# If the node should not be materialized (if it's Atomic, Deterministic and contains no node labels), we return the `fform` evaluated at the interfaces
# This works only if the `lhs_interface` is `AnonymousVariable` (or the corresponding `ProxyLabel` with `AnonymousVariable` as the proxied variable)
__evaluate_functional_form(fform::F, args::Tuple) where {F} = fform(args...)
__evaluate_functional_form(fform::F, args::NamedTuple) where {F} = fform(; args...)
__evaluate_functional_form(fform::F, args::MixedArguments) where {F} = fform(args.args...; args.kwargs...)

make_node!(
    ::False,
    ::Atomic,
    ::Deterministic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Union{AnonymousVariable, ProxyLabel{<:T, <:AnonymousVariable} where {T}},
    rhs_interfaces::Union{Tuple, NamedTuple, MixedArguments}
) where {F} = (nothing, __evaluate_functional_form(fform, rhs_interfaces))

# In case if the `lhs_interface` is something else we throw an error saying that `fform` cannot be instantiated since
# arguments are not stochastic and the `fform` is not stochastic either, thus the usage of `~` is invalid
make_node!(
    ::False,
    ::Atomic,
    ::Deterministic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface,
    rhs_interfaces::Union{Tuple, NamedTuple, MixedArguments}
) where {F} = error("`$(fform)` cannot be used as a factor node. Both the arguments and the node are not stochastic.")

# If a node is Stochastic, we always materialize.
make_node!(
    ::Atomic,
    ::Stochastic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface,
    rhs_interfaces
) where {F} = make_node!(True(), Atomic(), Stochastic(), model, ctx, options, fform, lhs_interface, rhs_interfaces)

function make_node!(
        materialize::True,
        node_type::NodeType,
        behaviour::NodeBehaviour,
        model::Model,
        ctx::Context,
        options::FactorNodeCreationOptions,
        fform::F,
        lhs_interface::AnonymousVariable,
        rhs_interfaces
    ) where {F}
    (noderequired, lhs_materialized) = materialize_anonymous_variable!(lhs_interface, fform, rhs_interfaces)::Tuple{Bool, VariableNodeLabel}
    node_materialized = if noderequired
        node, _ = make_node!(materialize, node_type, behaviour, model, ctx, options, fform, lhs_materialized, rhs_interfaces)
        node
    else
        nothing
    end
    return node_materialized, lhs_materialized
end

# If we have to materialize but the rhs_interfaces argument is not a NamedTuple, we convert it
make_node!(
    materialize::True,
    node_type::NodeType,
    behaviour::NodeBehaviour,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
    rhs_interfaces::Tuple
) where {F} = make_node!(
    materialize,
    node_type,
    behaviour,
    model,
    ctx,
    options,
    fform,
    lhs_interface,
    GraphPPL.get_default_parametrization(model, node_type, fform, rhs_interfaces)
)

# A number on the left side of `~`, for example `y ~ Normal(x, 1)` in a top model created with `m(y = 1.0)`.
# 4.9 gave a `MethodError` here. To condition the model on data, create the argument with `data_label` in `create_model`.
make_node!(
    ::True,
    node_type::NodeType,
    behaviour::NodeBehaviour,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Number,
    rhs_interfaces
) where {F} = error(
    lazy"The left side of `~ $(fform)(...)` is the number `$(lhs_interface)`, but it must be a variable of the model. If this is an argument of the top model, create it with `data_label` in `create_model`, for example `create_model(m()) do model, ctx; (; y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, $(lhs_interface))); end`."
)

make_node!(
    ::True,
    node_type::NodeType,
    behaviour::NodeBehaviour,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
    rhs_interfaces::MixedArguments
) where {F} = error(
    lazy"MixedArguments not supported for `$(fform)`: a node that has to be materialized cannot be called with both positional and keyword arguments. Got $(length(rhs_interfaces.args)) positional argument(s) and the keyword argument(s) $(keys(rhs_interfaces.kwargs)). Use either all positional or all keyword arguments."
)

make_node!(
    materialize::True,
    node_type::Composite,
    behaviour::Stochastic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
    rhs_interfaces::Tuple{}
) where {F} = make_node!(materialize, node_type, behaviour, model, ctx, options, fform, lhs_interface, NamedTuple{}())

make_node!(
    materialize::True,
    node_type::Composite,
    behaviour::Stochastic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
    rhs_interfaces::Tuple
) where {F} = error(lazy"Composite node $fform cannot should be called with explicitly naming the interface names")

make_node!(
    materialize::True,
    node_type::Composite,
    behaviour::Stochastic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
    rhs_interfaces::NamedTuple
) where {F} = make_node!(Composite(), model, ctx, options, fform, lhs_interface, rhs_interfaces, static(length(rhs_interfaces) + 1))

# Multi-output: Tuple LHS for composite nodes (positional)
make_node!(
    materialize::True,
    node_type::Composite,
    behaviour::Stochastic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::Tuple,
    rhs_interfaces::NamedTuple
) where {F} = make_node!(Composite(), model, ctx, options, fform, lhs_interface, rhs_interfaces, static(length(rhs_interfaces) + length(lhs_interface)))

# Named-output: NamedTuple LHS for composite nodes (kwarg-style)
make_node!(
    materialize::True,
    node_type::Composite,
    behaviour::Stochastic,
    model::Model,
    ctx::Context,
    options::FactorNodeCreationOptions,
    fform::F,
    lhs_interface::NamedTuple,
    rhs_interfaces::NamedTuple
) where {F} = make_node!(Composite(), model, ctx, options, fform, lhs_interface, rhs_interfaces, static(length(rhs_interfaces) + length(lhs_interface)))

# A multi-output submodel call must provide exactly as many outputs on the left-hand side as there are
# interfaces left unspecified on the right-hand side. When it does not, the total arity does not match the
# `StaticInt{N}` of any generated `make_node!` method and dispatch fails with a `MethodError` that says
# nothing about the real problem, so this less specific fallback reports it instead.
function make_node!(
        ::Composite,
        model::Model,
        ctx::Context,
        options::FactorNodeCreationOptions,
        fform::F,
        lhs_interface::Union{Tuple, NamedTuple},
        rhs_interfaces::NamedTuple,
        ::StaticInt{N}
    ) where {F, N}
    n = "\n"
    error(
        lazy"Node '$(fform)' cannot be called with $(length(lhs_interface)) output(s) on the left-hand side and $(length(rhs_interfaces)) interface(s) on the right-hand side, $(N) in total.$(n)$(n)The number of outputs on the left-hand side must be equal to the number of interfaces of '$(fform)' that are left unspecified on the right-hand side. Currently specified interfaces are: $(keys(rhs_interfaces)), but check the documentation to see the specification options."
    )
end

"""
    make_node!

Make a new factor node in the Model and specified Context, attach it to the specified interfaces, and return a tuple `(label, lhs)`:
the label of the new factor node (the child `Context` for a submodel, or `nothing` if no node is made) and the interface that is on the lhs of the `~` operator.

# Arguments
- `model::Model`: The model to add the node to.
- `ctx::Context`: The context in which to add the node.
- `options::FactorNodeCreationOptions`: The options for the new node. The plugins read them.
- `fform`: The function that the node represents.
- `lhs_interface`: The interface that is on the lhs of the `~` operator.
- `rhs_interfaces`: The interfaces that are the arguments of fform on the rhs of the `~` operator.
"""
function make_node!(
        materialize::True,
        node_type::Atomic,
        behaviour::NodeBehaviour,
        model::Model,
        context::Context,
        options::FactorNodeCreationOptions,
        fform::F,
        lhs_interface::Union{<:VariableNodeLabel, <:ProxyLabel, <:VariableRef},
        rhs_interfaces::NamedTuple
    ) where {F}
    aliased_rhs_interfaces = convert(
        NamedTuple, get_interface_aliases(model, fform, StaticInterfaces(keys(rhs_interfaces))), values(rhs_interfaces)
    )
    aliased_fform = get_factor_alias(model, fform, StaticInterfaces(keys(aliased_rhs_interfaces)))
    prepared_interfaces = prepare_interfaces(model, aliased_fform, lhs_interface, aliased_rhs_interfaces)
    sorted_interfaces = sort_interfaces(model, aliased_fform, prepared_interfaces)
    interfaces = materialize_interfaces(model, context, sorted_interfaces)
    nodeid, _ = materialize_factor_node!(model, context, options, aliased_fform, interfaces)
    return nodeid, unroll(lhs_interface)
end

function add_terminated_submodel!(model::Model, context::Context, fform, interfaces::NamedTuple)
    return add_terminated_submodel!(
        model, context, FactorNodeCreationOptions((; created_by = () -> :($QuoteNode(fform)))), fform, interfaces
    )
end

function add_terminated_submodel!(
        model::Model, context::Context, options::FactorNodeCreationOptions, fform, interfaces::NamedTuple
    )
    returnval = add_terminated_submodel!(model, context, options, fform, interfaces, static(length(interfaces)))
    set_return_value!(context, returnval)
    return returnval
end

"""
Add the `fform` as the toplevel model to the `model` and `context` with the specified `interfaces`,
then run the model hooks (`on_model!`) of the plugins (step 6 of `create_model`, invariant M5), as in 4.9.
Should be called only once for a given `Model` object.
"""
function add_toplevel_model! end

function add_toplevel_model!(model::Model, fform, interfaces)
    return add_toplevel_model!(model, get_context(model), fform, interfaces)
end

function add_toplevel_model!(model::Model, context::Context, fform, interfaces)
    add_terminated_submodel!(model, context, fform, interfaces)
    run_on_model!(get_plugins(model), model)
    return model
end