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

as_node(any) = FactorNodePredicate{any}()
as_node() = IsFactorNode()
as_variable(any) = VariableNodePredicate{any}()
as_variable() = IsVariableNode()
as_context(any; children = false) = SubmodelPredicate{any, typeof(static(children))}()

"""
    CreationOrderNodes(variables, factors)

All nodes of a model, variables and factors mixed, in the sequence of creation (as `labels(model)` in 4.9).
Each input is in the sequence of creation (storage invariant S3), and the node numbers come from one shared counter (S13),
so the iterator merges the two sequences by `node_number`. It allocates nothing.
"""
struct CreationOrderNodes{V, F}
    variables::V
    factors::F
end

Base.IteratorSize(::Type{<:CreationOrderNodes}) = Base.HasLength()
Base.length(nodes::CreationOrderNodes) = length(nodes.variables) + length(nodes.factors)
Base.eltype(::Type{<:CreationOrderNodes}) = Union{VariableNodeLabel, FactorNodeLabel}

function Base.iterate(nodes::CreationOrderNodes, state = (iterate(nodes.variables), iterate(nodes.factors)))
    vnext, fnext = state
    if vnext === nothing && fnext === nothing
        return nothing
    elseif fnext === nothing || (vnext !== nothing && node_number(vnext[1]) < node_number(fnext[1]))
        return vnext[1], (iterate(nodes.variables, vnext[2]), fnext)
    else
        return fnext[1], (vnext, iterate(nodes.factors, fnext[2]))
    end
end

# Reverse iteration (for example `last(filter(predicate, model))`, as in 4.9): merge from the end, the larger number first.
function Base.iterate(
    r::Iterators.Reverse{<:CreationOrderNodes},
    state = (iterate(Iterators.reverse(r.itr.variables)), iterate(Iterators.reverse(r.itr.factors)))
)
    vnext, fnext = state
    if vnext === nothing && fnext === nothing
        return nothing
    elseif fnext === nothing || (vnext !== nothing && node_number(vnext[1]) > node_number(fnext[1]))
        return vnext[1], (iterate(Iterators.reverse(r.itr.variables), vnext[2]), fnext)
    else
        return fnext[1], (vnext, iterate(Iterators.reverse(r.itr.factors), fnext[2]))
    end
end

function Base.filter(predicate::AbstractModelFilterPredicate, model::Model)
    return Iterators.filter(something -> apply(predicate, model, something), CreationOrderNodes(get_variables(model), get_factors(model)))
end