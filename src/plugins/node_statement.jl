"""
    NodeStatementPlugin

A plugin that keeps the [`StatementInfo`](@ref) of each factor node: the statement that created it, its source location,
and the loops around it. The model view uses it to put repeated nodes together.
"""
struct NodeStatementPlugin <: AbstractPlugin end

factor_fields(::Type{NodeStatementPlugin}) = @NamedTuple{statement::StatementInfo}

function on_factor!(::NodeStatementPlugin, model, label::FactorNodeLabel, options)
    statement = get(options, :__statement__, nothing)
    isnothing(statement) || set_extra!(get_factor_data(model, label), :statement, statement)
    return nothing
end
