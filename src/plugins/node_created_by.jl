"""
    NodeCreatedByPlugin

A plugin that adds a `created_by` property to the factor node. This field is used to
track the expression that created the node.
"""
struct NodeCreatedByPlugin <: AbstractPlugin end

const EmptyCreatedBy = Expr(:line, 0)


# The `created_by` field is used to track the expression that created the node.
# The field can be a lambda function in which case it must be evaluated to get the expression.
struct CreatedBy
    created_by
end

Base.show(io::IO, createdby::CreatedBy) = show_created_by(io, createdby.created_by)

show_created_by(io::IO, created_by::Expr) = print(io, created_by)
show_created_by(io::IO, created_by::Function) = show_created_by(io, created_by())

factor_fields(::Type{NodeCreatedByPlugin}) = @NamedTuple{created_by::CreatedBy}

function on_factor!(::NodeCreatedByPlugin, model, label::FactorNodeLabel, options)
    created_by = get(options, :created_by, EmptyCreatedBy)
    set_extra!(get_factor_data(model, label), :created_by, CreatedBy(created_by))
    return nothing
end
