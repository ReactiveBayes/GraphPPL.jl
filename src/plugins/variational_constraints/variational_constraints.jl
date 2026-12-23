export MeanField, BetheFactorization

using Unrolled
using BitSetTuples

"""
    MeanField

Generic factorisation constraint used to specify a mean-field factorisation for recognition distribution `q`.
This constraint ignores `default_constraints` from submodels and forces everything to be factorized.

See also: [`BetheFactorization`](@ref)
"""
struct MeanField end

source_code(::MeanField) = "MeanField"

struct NoConstraints end

source_code(::NoConstraints) = "NoConstraints"

include("variational_constraints_macro.jl")
include("variational_constraints_engine.jl")

"""
    VariationalConstraintsPlugin(constraints)

A plugin that adds a VI related properties to the factor node for the variational inference procedure.
It declares these extra fields:
- variable nodes: `factorized`, `marginal_form_constraint`, `messages_form_constraint`;
- factor nodes: `factorization_constraint_bitset`, `factorization_constraint_indices`.
"""
struct VariationalConstraintsPlugin{C} <: AbstractPlugin
    constraints::C
end

const UnspecifiedConstraints = Constraints((), (), (), (;), (;), "UnspecifiedConstraints")

default_constraints(::Any) = UnspecifiedConstraints

"""
    BetheFactorization

Generic factorisation constraint used to specify the Bethe factorisation for recognition distribution `q`.
An alias to `UnspecifiedConstraints`.

See also: [`MeanField`](@ref)
"""
BetheFactorization() = UnspecifiedConstraints

VariationalConstraintsPlugin() = VariationalConstraintsPlugin(NoConstraints())
VariationalConstraintsPlugin(::Nothing) = VariationalConstraintsPlugin(NoConstraints())

variable_fields(::Type{<:VariationalConstraintsPlugin}) =
    @NamedTuple{factorized::Bool, marginal_form_constraint::Any, messages_form_constraint::Any}
factor_fields(::Type{<:VariationalConstraintsPlugin}) =
    @NamedTuple{factorization_constraint_bitset::BoundedBitSetTuple, factorization_constraint_indices::Tuple}

# The option `factorized` of a variable (for example from `data_label`).
function on_variable!(::VariationalConstraintsPlugin, model, label::VariableNodeLabel, options)
    if haskey(options, :factorized)
        set_extra!(get_variable_data(model, label), :factorized, options[:factorized])
    end
    return nothing
end

# Attach a `BoundedBitSetTuple` according to the number of neighbours of each factor node
function attach_factorization_bitsets!(model::Model)
    for flabel in get_factors(model)
        number_of_neighbours = length(variable_neighbors(model, flabel))
        set_extra!(
            get_factor_data(model, flabel),
            VariationalConstraintsFactorizationBitSetKey,
            BoundedBitSetTuple(trues(number_of_neighbours, number_of_neighbours))
        )
    end
end

# The type of the model holds the types of its plugins. With `VariationalConstraintsPlugin{Any}(constraints)`, models with
# different constraints have the same type and share compiled code, and only this hook depends on the type of the constraints.
on_model!(plugin::VariationalConstraintsPlugin{Any}, model::Model) = on_model!(VariationalConstraintsPlugin(plugin.constraints), model)

## Applies the constraints in `constraints` to `model`. This function materializes the constraints in `constraints` and applies them to `model`.
function on_model!(plugin::VariationalConstraintsPlugin{NoConstraints}, model::Model)
    return apply_and_materialize_constraints!(model, default_constraints(get_functional_form(get_context(model))))
end

on_model!(plugin::VariationalConstraintsPlugin, model::Model) = apply_and_materialize_constraints!(model, plugin.constraints)

function apply_and_materialize_constraints!(model::Model, constraints)
    attach_factorization_bitsets!(model)
    with_flattened_index_cache() do
        apply_constraints!(model, get_principal_submodel(model), constraints)
    end
    materialize_constraints!(model)
    return nothing
end
