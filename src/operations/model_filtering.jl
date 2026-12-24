abstract type AbstractModelFilterPredicate end
struct FactorNodePredicate{N} <: AbstractModelFilterPredicate end

function apply(::FactorNodePredicate{N}, model, something) where {N}
    return apply(IsFactorNode(), model, something) && get_functional_form(get_factor_data(model, something)) ∈ get_aliases(model, N)
end

struct IsFactorNode <: AbstractModelFilterPredicate end

function apply(::IsFactorNode, model, something)
    return something isa FactorNodeLabel
end

struct VariableNodePredicate{V} <: AbstractModelFilterPredicate end

function apply(::VariableNodePredicate{N}, model, something) where {N}
    return apply(IsVariableNode(), model, something) && get_name(get_variable_data(model, something)) === N
end

struct IsVariableNode <: AbstractModelFilterPredicate end

function apply(::IsVariableNode, model, something)
    return something isa VariableNodeLabel
end

struct SubmodelPredicate{S, C} <: AbstractModelFilterPredicate end

node_context(model, label::VariableNodeLabel) = get_context(get_variable_data(model, label))
node_context(model, label::FactorNodeLabel) = get_context(get_factor_data(model, label))

function apply(::SubmodelPredicate{S, False}, model, something) where {S}
    return get_functional_form(node_context(model, something)) === S
end

function apply(::SubmodelPredicate{S, True}, model, something) where {S}
    return S ∈ map(get_functional_form, get_path_to_root(node_context(model, something)))
end

struct AndNodePredicate{L, R} <: AbstractModelFilterPredicate
    left::L
    right::R
end

function apply(and::AndNodePredicate, model, something)
    return apply(and.left, model, something) && apply(and.right, model, something)
end

struct OrNodePredicate{L, R} <: AbstractModelFilterPredicate
    left::L
    right::R
end

function apply(or::OrNodePredicate, model, something)
    return apply(or.left, model, something) || apply(or.right, model, something)
end

Base.:(|)(left::AbstractModelFilterPredicate, right::AbstractModelFilterPredicate) = OrNodePredicate(left, right)
Base.:(&)(left::AbstractModelFilterPredicate, right::AbstractModelFilterPredicate) = AndNodePredicate(left, right)

"""
    as_node()
    as_node(fform)

A predicate that matches each factor node, or each factor node with the functional form `fform`, for example `as_node(Normal)`.
Combine predicates with `&` and `|`, and use them in [`filter_factors`](@ref) and [`filter_nodes`](@ref).
"""
as_node(any) = FactorNodePredicate{any}()
as_node() = IsFactorNode()

"""
    as_variable()
    as_variable(name::Symbol)

A predicate that matches each variable node, or each variable node with the name `name`, for example `as_variable(:x)`.
Combine predicates with `&` and `|`, and use them in [`filter_variables`](@ref) and [`filter_nodes`](@ref).
"""
as_variable(any) = VariableNodePredicate{any}()
as_variable() = IsVariableNode()

"""
    as_context(submodel; children = false)

A predicate that matches the nodes that were created in the submodel `submodel`. With `children = true`, it also matches the nodes of the submodels inside it.
"""
as_context(any; children = false) = SubmodelPredicate{any, typeof(static(children))}()

"""
    filter_variables(predicate, model)

An iterator of the labels of the variable nodes that match `predicate`, in the sequence of creation. Examples of a predicate:
`as_variable(:x)`, `as_context(submodel)`, and combinations with `&` and `|`. See also [`filter_factors`](@ref) and [`filter_nodes`](@ref).
"""
filter_variables(predicate::AbstractModelFilterPredicate, model::Model) =
    Iterators.filter(label -> apply(predicate, model, label), get_variables(model))

"""
    filter_factors(predicate, model)

An iterator of the labels of the factor nodes that match `predicate`, in the sequence of creation. Examples of a predicate:
`as_node(Normal)`, `as_context(submodel)`, and combinations with `&` and `|`. See also [`filter_variables`](@ref) and [`filter_nodes`](@ref).
"""
filter_factors(predicate::AbstractModelFilterPredicate, model::Model) =
    Iterators.filter(label -> apply(predicate, model, label), get_factors(model))

"""
    filter_nodes(predicate, model)

An iterator of the labels of all nodes that match `predicate`: first the variables, then the factors, each in the sequence of creation.
"""
filter_nodes(predicate::AbstractModelFilterPredicate, model::Model) =
    Iterators.filter(label -> apply(predicate, model, label), Iterators.flatten((get_variables(model), get_factors(model))))
