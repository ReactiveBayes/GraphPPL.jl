struct FactorMetaDescriptor{T}
    fform::Any
    fargs::T
end

get_functional_form(m::FactorMetaDescriptor) = m.fform
get_arguments(m::FactorMetaDescriptor) = m.fargs

Base.show(io::IO, m::FactorMetaDescriptor{Nothing}) = print(io, m.fform)

function Base.show(io::IO, m::FactorMetaDescriptor{<:Tuple})
    print(io, m.fform)
    return print(io, "(", join(m.fargs, ", "), ")")
end

struct VariableMetaDescriptor
    node_descriptor::IndexedVariable
end

Base.show(io::IO, m::VariableMetaDescriptor) = print(io, m.node_descriptor)

const NodeMetaDescriptor = Union{FactorMetaDescriptor, VariableMetaDescriptor}

struct MetaObject{S <: NodeMetaDescriptor, T}
    node_descriptor::S
    meta_object::T
end
function Base.show(io::IO, m::MetaObject)
    print(io, m.node_descriptor)
    print(io, " -> ")
    return print(io, m.meta_object)
end

get_node_descriptor(m::MetaObject) = m.node_descriptor
get_meta_info(m::MetaObject) = m.meta_object

struct MetaSpecification
    meta_objects::Vector
    submodel_meta::Vector
    source_code::String
end

function Base.show(io::IO, c::MetaSpecification)
    indent = get(io, :indent, 1)
    head = get(io, :head, true)
    if head
        print(io, "Meta: \n")
    else
        print(io, "\n")
    end
    for meta in get_meta_objects(c)
        print(io, "  "^indent)
        print(io, meta)
        print(io, "\n")
    end
    for submodel in get_submodel_meta(c)
        print(io, "  "^indent)
        print(io, submodel)
        print(io, "\n")
    end
    return
end

get_meta_objects(m::MetaSpecification) = m.meta_objects
get_submodel_meta(m::MetaSpecification) = m.submodel_meta
get_specific_submodel_meta(m::MetaSpecification) = filter(m -> is_specific_submodel_meta(m), get_submodel_meta(m))
get_general_submodel_meta(m::MetaSpecification) = filter(m -> is_general_submodel_meta(m), get_submodel_meta(m))

# TODO experiment with `findfirst` instead of `get` in benchmarks
get_specific_submodel_meta(m::MetaSpecification, tag::Any) = get(filter(m -> get_submodel(m) == tag, get_submodel_meta(m)), 1, nothing)
get_general_submodel_meta(m::MetaSpecification, fform::Any) = get(filter(m -> get_submodel(m) == fform, get_submodel_meta(m)), 1, nothing)

source_code(m::MetaSpecification) = m.source_code

struct SpecificSubModelMeta
    tag::FactorID
    meta_objects::MetaSpecification
end

get_submodel(c::SpecificSubModelMeta) = c.tag
get_meta_objects(c::SpecificSubModelMeta) = c.meta_objects
Base.push!(m::SpecificSubModelMeta, o) = push!(m.meta_objects, o)
SpecificSubModelMeta(tag::FactorID) = SpecificSubModelMeta(tag, MetaSpecification())
is_specific_submodel_meta(m::SpecificSubModelMeta) = true
is_specific_submodel_meta(m) = false
get_key(m::SpecificSubModelMeta) = get_submodel(m)

struct GeneralSubModelMeta
    fform::Any
    meta_objects::MetaSpecification
end

get_submodel(c::GeneralSubModelMeta) = c.fform
get_meta_objects(c::GeneralSubModelMeta) = c.meta_objects
Base.push!(m::GeneralSubModelMeta, o) = push!(m.meta_objects, o)
GeneralSubModelMeta(fform::Any) = GeneralSubModelMeta(fform, MetaSpecification())
is_general_submodel_meta(m::GeneralSubModelMeta) = true
is_general_submodel_meta(m) = false
get_key(m::GeneralSubModelMeta) = get_submodel(m)

const SubModelMeta = Union{GeneralSubModelMeta, SpecificSubModelMeta}

function Base.show(io::IO, constraint::SubModelMeta)
    return print(
        IOContext(io, (:indent => get(io, :indent, 0) + 2), (:head => false)),
        "Meta for submodel ",
        get_submodel(constraint),
        " = ",
        get_meta_objects(constraint)
    )
end

MetaSpecification() = MetaSpecification("")
MetaSpecification(source_code::String) = MetaSpecification(Vector{MetaObject}(), Vector{SubModelMeta}(), source_code)

Base.push!(m::MetaSpecification, o::MetaObject) = push!(m.meta_objects, o)
Base.push!(m::MetaSpecification, o::SubModelMeta) = push!(m.submodel_meta, o)

function apply_meta!(model::Model, meta::MetaSpecification)
    return apply_meta!(model, GraphPPL.get_principal_submodel(model), meta)
end

function apply_meta!(model::Model, context::Context, meta::MetaSpecification)
    for meta_obj in get_meta_objects(meta)
        apply_meta!(model, context, meta_obj)
    end
    for (factor_id, child) in pairs(children(context))
        if (submodel = get_specific_submodel_meta(meta, factor_id)) !== nothing
            apply_meta!(model, child, get_meta_objects(submodel))
        elseif (submodel = get_general_submodel_meta(meta, get_functional_form(factor_id))) !== nothing
            apply_meta!(model, child, get_meta_objects(submodel))
        end
    end
    return
end

function apply_meta!(model::Model, context::Context, meta::MetaObject{S, T} where {S <: VariableMetaDescriptor, T})
    nodes = unroll(get_variable(context, get_node_descriptor(meta).node_descriptor))
    return apply_meta!(model, context, meta, nodes)
end

apply_meta!(model::Model, context::Context, meta::MetaObject{S, T} where {S <: VariableMetaDescriptor, T}, node::VariableNodeLabel) =
    save_meta!(model, node, meta)

function apply_meta!(model::Model, context::Context, meta::MetaObject{S, T} where {S <: VariableMetaDescriptor, T}, nodes::AbstractArray)
    for node in nodes
        save_meta!(model, node, meta)
    end
    return
end

# The context's own factor nodes, those the descriptor's function names: a pass over the context,
# not over every node of the model.
context_factor_nodes(model::Model, context::Context, predicate) =
    Iterators.filter(node -> apply(predicate, model, node), values(factor_nodes(context)))

function apply_meta!(model::Model, context::Context, meta::MetaObject{S, T} where {S <: FactorMetaDescriptor{<:Tuple}, T})
    applicable_nodes = context_factor_nodes(model, context, as_node(get_functional_form(get_node_descriptor(meta))))
    for node in applicable_nodes
        neighborhood = variable_neighbors(model, node)
        save = true
        for variable in get_arguments(get_node_descriptor(meta))
            if !any(vertex -> vertex ∈ neighborhood, unroll(get_variable(context, variable)))
                save = false
            end
        end
        if save
            save_meta!(model, node, meta)
        end
    end
    return
end

function apply_meta!(model::Model, context::Context, meta::MetaObject{S, T} where {S <: FactorMetaDescriptor{Nothing}, T})
    applicable_nodes = context_factor_nodes(model, context, as_node(get_functional_form(get_node_descriptor(meta))))
    for node in applicable_nodes
        save_meta!(model, node, meta)
    end
    return
end

const MetaExtraKey = NodeDataExtraKey{:meta, Any}()

meta_node_data(model::Model, node::VariableNodeLabel) = get_variable_data(model, node)
meta_node_data(model::Model, node::FactorNodeLabel) = get_factor_data(model, node)

"""
    UndeclaredMetaKeyError(key, meta)

A `NamedTuple` meta object has a key that no plugin in the model declares.
"""
struct UndeclaredMetaKeyError <: Exception
    key::Symbol
    meta::Any
end

function Base.showerror(io::IO, e::UndeclaredMetaKeyError)
    print(io, "The meta object `", e.meta, "` has the key `", e.key, "`, but no plugin in the model declares the extra field `", e.key, "`. ")
    return print(io, "The `MetaPlugin` declares only `meta`. Declare `", e.key, "` in a plugin with `GraphPPL.variable_fields` or `GraphPPL.factor_fields`.")
end

# A `NamedTuple` meta object writes each of its keys (4.9). A key other than `meta` must be declared by a plugin
# of the model (decision 0004). A value that the node already has stays.
function save_meta!(model::Model, node, meta::MetaObject{S, T} where {S, T <: NamedTuple})
    data = get_meta_info(meta)
    if !haskey(data, :meta) && warnings_enabled(model)
        @warn "Meta object $(meta) does not have a meta field"
    end
    nodedata = meta_node_data(model, node)
    for key in keys(data)
        is_extra_declared(nodedata, key) || throw(UndeclaredMetaKeyError(key, meta))
        if !has_extra(nodedata, key)
            set_extra!(nodedata, key, data[key])
        end
    end
    return
end

function save_meta!(model::Model, node, meta::MetaObject{S, T} where {S, T})
    nodedata = meta_node_data(model, node)
    return if !has_extra(nodedata, MetaExtraKey)
        set_extra!(nodedata, MetaExtraKey, get_meta_info(meta))
    end
end
