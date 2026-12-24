"""
    AnonymousVariable(model, context)

Defines a lazy structure for anonymous variables.
The actual anonymous variables materialize only in `make_node!` upon calling, because it needs arguments to the `make_node!` in order to create proper links.
"""
struct AnonymousVariable{M, C}
    model::M
    context::C
end

Base.broadcastable(v::AnonymousVariable) = Ref(v)

create_anonymous_variable!(model::Model, context::Context) = AnonymousVariable(model, context)

function materialize_anonymous_variable!(anonymous::AnonymousVariable, fform, args)
    model = anonymous.model
    return materialize_anonymous_variable!(get_node_behaviour(model, fform), model, anonymous.context, fform, args)
end

"""
    add_unique_variable_node!(model, context, options::VariableNodeCreationOptions, name)

Add a variable node that the context keeps under a unique key (`name` and the label), so that it does not
replace an earlier variable with the same name. GraphPPL uses it for anonymous variables and constants
(main, commit b7c46d8).
"""
function add_unique_variable_node!(model::Model, context::Context, options::VariableNodeCreationOptions, name::Symbol)
    label = new_variable_node!(model, context, options, name, nothing)
    set_variable!(context, label, unique_variable_key(name, label), nothing)
    return label
end

add_anonymous_variable_node!(model::Model, context::Context, options::VariableNodeCreationOptions) =
    add_unique_variable_node!(model, context, options, VariableNameAnonymous)

"The key of a variable that must not replace another variable with the same name in the context."
unique_variable_key(name::Symbol, label::VariableNodeLabel) = Symbol(String(name), "_", string(node_number(label)))

# Deterministic nodes can create links to variables in the model
# This might be important for better factorization constraints resolution
function materialize_anonymous_variable!(::Deterministic, model::Model, context::Context, fform, args)
    linked = linked_variables(model, filter(is_node_label, args))

    # Check if all links are either `data` or `constants`
    # In this case it is not necessary to create a new random variable, but rather a data variable
    # with `value = fform`
    link_const, link_const_or_data = reduce(linked; init = (true, true)) do accum, link
        check_is_all_constant, check_is_all_constant_or_data = accum
        check_is_all_constant = check_is_all_constant && anonymous_arg_is_constant(link)
        check_is_all_constant_or_data = check_is_all_constant_or_data && anonymous_arg_is_constant_or_data(link)
        return (check_is_all_constant, check_is_all_constant_or_data)
    end

    return if !link_const && !link_const_or_data
        # Most likely case goes first, we need to create a new factor node and a new random variable
        (true, add_anonymous_variable_node!(model, context, VariableNodeCreationOptions(link = linked)))
    elseif link_const
        # If all `links` are constant nodes we can evaluate the `fform` here and create another constant rather than creating a new factornode
        val = fform(map(arg -> arg isa VariableNodeLabel ? get_value(get_variable_data(model, arg)) : arg, unroll.(args))...)
        (false, add_anonymous_variable_node!(model, context, VariableNodeCreationOptions(kind = VariableKindConstant, value = val, link = linked)))
    elseif link_const_or_data
        # If all `links` are constant or data we can create a new data variable with `fform` attached to it as a value rather than creating a new factornode
        (false, add_anonymous_variable_node!(model, context, VariableNodeCreationOptions(kind = VariableKindData, value = (fform, unroll.(args)), link = linked)))
    else
        # This should not really happen
        error("Unreachable reached in `materialize_anonymous_variable!` for `Deterministic` node behaviour.")
    end
end

# The data of all variables in the arguments. A tuple if each argument is one variable, which is the usual case.
# A collection, such as `x` in `sum(x)`, adds the data of each of its elements.
function linked_variables(model::Model, args::Tuple)
    variables = map(unroll, args)
    all(v -> v isa VariableNodeLabel, variables) && return map(label -> get_variable_data(model, label), variables)
    return collect_linked!(VariableNodeData[], model, variables)
end

collect_linked!(linked, model::Model, label::VariableNodeLabel) = push!(linked, get_variable_data(model, label))
collect_linked!(linked, model::Model, label::ProxyLabel) = collect_linked!(linked, model, unroll(label))
collect_linked!(linked, model::Model, labels::Union{Tuple, AbstractArray}) = foldl((l, label) -> collect_linked!(l, model, label), labels; init = linked)
collect_linked!(linked, model::Model, value) = linked # an ordinary value next to variables, as in `sum([x, 1.0])`

anonymous_arg_is_constant(data::VariableNodeData) = is_constant(data)
anonymous_arg_is_constant_or_data(data::VariableNodeData) = is_constant(data) || is_data(data)

"""
    KeywordCall(fform, names)

Calls `fform` with keyword arguments that come as positional values, in the order of `names`. A nested call of data and constants,
such as `Normal(mean = gap(to = b, from = a), var = 1)`, stores its function and the values of its arguments separately.
"""
struct KeywordCall{K, F} <: Function
    fform::F
end

KeywordCall(fform::F, names::Tuple) where {F} = KeywordCall{names, F}(fform)
(call::KeywordCall{K})(args...) where {K} = call.fform(; NamedTuple{K}(args)...)

function materialize_anonymous_variable!(::Deterministic, model::Model, context::Context, fform, args::NamedTuple)
    return materialize_anonymous_variable!(Deterministic(), model, context, KeywordCall(fform, keys(args)), values(args))
end

function materialize_anonymous_variable!(::Stochastic, model::Model, context::Context, fform, _)
    return (true, add_anonymous_variable_node!(model, context, EmptyVariableNodeCreationOptions))
end
