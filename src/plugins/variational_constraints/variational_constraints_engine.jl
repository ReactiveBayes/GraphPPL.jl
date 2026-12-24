import Base: showerror, Exception

struct UnresolvableFactorizationConstraintError <: Exception
    message::String
end

Base.showerror(io::IO, e::UnresolvableFactorizationConstraintError) = println(io, "Unresolvable factorization constraint: " * e.message)

const VariationalConstraintsFactorizationIndicesKey = NodeDataExtraKey{:factorization_constraint_indices, Tuple}()
const VariationalConstraintsFactorizationBitSetKey = NodeDataExtraKey{:factorization_constraint_bitset, BoundedBitSetTuple}()
const VariationalConstraintsMarginalFormConstraintKey = NodeDataExtraKey{:marginal_form_constraint, Any}()
const VariationalConstraintsMessagesFormConstraintKey = NodeDataExtraKey{:messages_form_constraint, Any}()

"""
    CombinedRange{L, R}

`CombinedRange` represents a range of combined variable in factorization specification language. Such variables specified to be in the same factorization cluster.

See also: [`GraphPPL.SplittedRange`](@ref)
"""
struct CombinedRange{L, R}
    from::L
    to::R
end

Base.firstindex(range::CombinedRange) = range.from
Base.lastindex(range::CombinedRange) = range.to
Base.in(item, range::CombinedRange) = firstindex(range) <= item <= lastindex(range)
Base.length(range::CombinedRange) = lastindex(range) - firstindex(range) + 1

Base.show(io::IO, range::CombinedRange) = print(io, repr(range.from), ":", repr(range.to))

"""
    SplittedRange{L, R}

`SplittedRange` represents a range of splitted variable in factorization specification language. Such variables specified to be **not** in the same factorization cluster.

See also: [`GraphPPL.CombinedRange`](@ref)
"""
struct SplittedRange{L, R}
    from::L
    to::R
end

Base.firstindex(range::SplittedRange) = range.from
Base.lastindex(range::SplittedRange) = range.to
Base.in(item, range::SplittedRange) = firstindex(range) <= item <= lastindex(range)
Base.in(item::NTuple{N, Int} where {N}, range::SplittedRange) = CartesianIndex(item...) ∈ firstindex(range):lastindex(range)
Base.length(range::SplittedRange) = lastindex(range) - firstindex(range) + 1

Base.show(io::IO, range::SplittedRange) = print(io, repr(range.from), "..", repr(range.to))

# This function materializes index from constraints specification to something we can use `Base.in` function to. For example constraint specification index may return `begin` or `end`
# placeholders in a form of the `FunctionalIndex` structure. This function correctly resolves all indices and check bounds as an extra step.
function __factorization_specification_resolve_index end

# In 5.0 a label has no name, so the caller passes the `name` of the variable for the error messages.
__factorization_specification_resolve_index(index::Any, collection::VariableNodeLabel, name) = error(
    "Attempt to access a single variable $(name) at index [$(index)]."
) # `index` here is guaranteed to be not `nothing`, because of dispatch. `Nothing, Nothing` version will dispatch on the method below
__factorization_specification_resolve_index(index::Nothing, collection::VariableNodeLabel, name) = nothing
__factorization_specification_resolve_index(index::Nothing, collection::AbstractArray{<:VariableNodeLabel}, name) = nothing
__factorization_specification_resolve_index(index::Integer, collection::AbstractArray{<:VariableNodeLabel}, name) =
if (firstindex(collection) <= index <= lastindex(collection))
    index
else
    error(
        "Index out of bounds happened during indices resolution in factorization constraints. Attempt to access collection $(collection) of variable $(name) at index [$(index)]."
    )
end
__factorization_specification_resolve_index(index::FunctionalIndex, collection::AbstractArray{<:VariableNodeLabel}, name) = __factorization_specification_resolve_index(
    index(collection)::Integer, collection, name
)::Integer
__factorization_specification_resolve_index(index::CombinedRange, collection::AbstractArray{<:VariableNodeLabel}, name) = CombinedRange(
    __factorization_specification_resolve_index(firstindex(index), collection, name)::Integer,
    __factorization_specification_resolve_index(lastindex(index), collection, name)::Integer
)
__factorization_specification_resolve_index(index::SplittedRange, collection::AbstractArray{<:VariableNodeLabel, N}, name) where {N} = throw(
    NotImplementedError("Splitted ranges are not supported for more than 1 dimension.")
)
__factorization_specification_resolve_index(index::SplittedRange, collection::AbstractArray{<:VariableNodeLabel, 1}, name) = SplittedRange(
    __factorization_specification_resolve_index(firstindex(index), collection, name)::Integer,
    __factorization_specification_resolve_index(lastindex(index), collection, name)::Integer
)

# Only these combinations are allowed to be merged
__factorization_split_merge_range(a::Int, b::Int) = SplittedRange(a, b)
__factorization_split_merge_range(a::FunctionalIndex, b::Int) = SplittedRange(a, b)
__factorization_split_merge_range(a::Int, b::FunctionalIndex) = SplittedRange(a, b)
__factorization_split_merge_range(a::FunctionalIndex, b::FunctionalIndex) = SplittedRange(a, b)
__factorization_split_merge_range(a::NTuple{N, Int}, b::NTuple{N, Int}) where {N} = throw(
    NotImplementedError("q(var[firstindex])..q(var[lastindex]) for index dimension $N (constraint specified with $a and $b as endpoints)")
)
__factorization_split_merge_range(a::Any, b::Any) = error("Cannot merge $(a) and $(b) indexes in `factorization_split`")

"""
    FactorizationConstraintEntry

A `FactorizationConstraintEntry` is a group of variables (represented as a `Vector` of `IndexedVariable` objects) that represents a factor group in a factorization constraint.

See also: [`GraphPPL.FactorizationConstraint`](@ref)
"""
struct FactorizationConstraintEntry{E}
    entries::E
end

entries(entry::FactorizationConstraintEntry) = entry.entries
get_variables(entry::FactorizationConstraintEntry) = map(get_variable, entries(entry))
get_names(entry::FactorizationConstraintEntry) = map(get_name, entries(entry))
get_indices(entry::FactorizationConstraintEntry) = map(get_index, entries(entry))

# These functions convert the multiplication in q(x)q(y) to a collection of `FactorizationConstraintEntry`s
Base.:(*)(left::FactorizationConstraintEntry, right::FactorizationConstraintEntry) = (left, right)
Base.:(*)(left::NTuple{N, FactorizationConstraintEntry} where {N}, right::FactorizationConstraintEntry) = (left..., right)
Base.:(*)(left::FactorizationConstraintEntry, right::NTuple{N, FactorizationConstraintEntry} where {N}) = (left, right...)
Base.:(*)(left::NTuple{N, FactorizationConstraintEntry} where {N}, right::NTuple{N, FactorizationConstraintEntry} where {N}) = (
    left..., right...,
)

# Because of a parsing issue, q(x)(q(y)) is not parsed as q(x) * q(y), but as (q(x))(q(y)) (function call). So we implement the function call as multiplication.
(left::FactorizationConstraintEntry)(right::FactorizationConstraintEntry) = left * right
(left::NTuple{N, FactorizationConstraintEntry} where {N})(right::FactorizationConstraintEntry) = left * right
(left::NTuple{N, FactorizationConstraintEntry} where {N})(right::NTuple{M, FactorizationConstraintEntry} where {M}) = left * right
(left::FactorizationConstraintEntry)(right::NTuple{M, FactorizationConstraintEntry} where {M}) = left * right

function Base.show(io::IO, constraint_entry::FactorizationConstraintEntry)
    print(io, "q(")
    print(io, join(constraint_entry.entries, ", "))
    return print(io, ")")
end

Base.iterate(e::FactorizationConstraintEntry, state::Int = 1) = iterate(e.entries, state)

Base.:(==)(lhs::FactorizationConstraintEntry, rhs::FactorizationConstraintEntry) =
    length(lhs.entries) == length(rhs.entries) && all(pair -> pair[1] == pair[2], zip(lhs.entries, rhs.entries))

"""
    factorization_split(left, right)

Creates a new `FactorizationConstraintEntry` that contains a `SplittedRange` splitting `left` and `right`. 
This function is used to convert two `FactorizationConstraintEntry`s (for example `q(x[begin])..q(x[end])`) into a single `FactorizationConstraintEntry` containing the `SplittedRange`.

    See also: [`GraphPPL.SplittedRange`](@ref)
"""
function factorization_split(left::FactorizationConstraintEntry, right::FactorizationConstraintEntry)
    (get_names(left) == get_names(right)) || error("Cannot split $(left) and $(right). Names or their order does not match.")
    (length(get_names(left)) === length(Set(get_names(left)))) || error("Cannot split $(left) and $(right). Names should be unique.")
    lindices = get_indices(left)
    rindices = get_indices(right)
    split_merged = map(__factorization_split_merge_range, lindices, rindices)
    return FactorizationConstraintEntry(Tuple([IndexedVariable(var, split) for (var, split) in zip(get_names(left), split_merged)]))
end

function factorization_split(left::NTuple{N, FactorizationConstraintEntry} where {N}, right::FactorizationConstraintEntry)
    left_last = last(left)
    entry = factorization_split(left_last, right)
    return (left[1:(end - 1)]..., entry)
end

function factorization_split(left::FactorizationConstraintEntry, right::NTuple{N, FactorizationConstraintEntry} where {N})
    right_first = first(right)
    entry = factorization_split(left, right_first)
    return (entry, right[(begin + 1):end]...)
end

function factorization_split(
        left::NTuple{N, FactorizationConstraintEntry} where {N}, right::NTuple{N, FactorizationConstraintEntry} where {N}
    )
    left_last = last(left)
    right_first = first(right)
    entry = factorization_split(left_last, right_first)

    return (left[1:(end - 1)]..., entry, right[(begin + 1):end]...)
end

"""
    FactorizationConstraint{V, F}

A `FactorizationConstraint` represents a single factorization constraint in a variational posterior constraint specification. We use type parametrization 
to dispatch on different types of constraints, for example `q(x, y) = MeanField()` is treated different from `q(x, y) = q(x)q(y)`. 

The `FactorizationConstraint` constructor checks for obvious errors, such as duplicate variables in the constraint specification and checks if the left hand side and right hand side contain the same variables.

    See also: [`GraphPPL.FactorizationConstraintEntry`](@ref)
"""
struct FactorizationConstraint{V, F}
    variables::V
    constraint::F

    function FactorizationConstraint(variables::V, constraint::Tuple) where {V}
        if !issetequal(Set(get_name.(variables)), unique(collect(Iterators.flatten(get_names.(constraint)))))
            error("Names of the variables should be the same")
        end
        rhs_variables = collect(Iterators.flatten(constraint))
        if length(rhs_variables) != length(unique(rhs_variables))
            error("Variables in right hand side of constraint ($(constraint...)) can only occur once")
        end
        return new{V, typeof(constraint)}(variables, constraint)
    end

    function FactorizationConstraint(variables::V, constraint::F) where {V, F}
        return new{V, F}(variables, constraint)
    end
end

FactorizationConstraint(variables::V, constriant::FactorizationConstraintEntry) where {V} = FactorizationConstraint(
    variables, (constriant,)
)

Base.:(==)(left::FactorizationConstraint, right::FactorizationConstraint) =
    left.variables == right.variables && left.constraint == right.constraint

function Base.show(io::IO, constraint::FactorizationConstraint{V, F} where {V, F <: Union{Tuple, FactorizationConstraintEntry}})
    print(io, "q(")
    print(io, join(get_variables(constraint), ", "))
    print(io, ") = ")
    return print(io, join(get_constraint(constraint), ""))
end

function Base.show(io::IO, constraint::FactorizationConstraint{V, F} where {V, F})
    print(io, "q(")
    print(io, join(get_variables(constraint), ", "))
    print(io, ") = ")
    return print(io, get_constraint(constraint))
end

"""
A `MarginalFormConstraint` represents a single functional form constraint in a variational marginal constraint specification. We use type parametrization
to dispatch on different types of constraints, for example `q(x, y) :: MvNormal` should be treated different from `q(x) :: Normal`.
"""
struct MarginalFormConstraint{V, F}
    variables::V
    constraint::F
end

Base.show(io::IO, constraint::MarginalFormConstraint{V, F} where {V <: AbstractArray, F}) = print(
    io, "q(", join(get_variables(constraint), ", "), ") :: ", constraint.constraint
)
Base.show(io::IO, constraint::MarginalFormConstraint{V, F} where {V <: IndexedVariable, F}) = print(
    io, "q(", get_variables(constraint), ") :: ", constraint.constraint
)

"""
A `MessageFormConstraint` represents a single constraint on the messages in a message passing schema. 
These constraints closely resemble the `MarginalFormConstraint` but are used to specify constraints on the messages in a message passing schema.
"""
struct MessageFormConstraint{V, F}
    variables::V
    constraint::F
end

Base.show(io::IO, constraint::MessageFormConstraint{V, F} where {V <: AbstractArray, F}) = print(
    io, "μ(", join(get_variables(constraint), ", "), ") :: ", constraint.constraint
)
Base.show(io::IO, constraint::MessageFormConstraint{V, F} where {V <: IndexedVariable, F}) = print(
    io, "μ(", get_variables(constraint), ") :: ", constraint.constraint
)

const MaterializedConstraints = Union{FactorizationConstraint, MarginalFormConstraint, MessageFormConstraint}

get_variables(c::MaterializedConstraints) = c.variables
get_constraint(c::MaterializedConstraints) = c.constraint

"""
    GeneralSubModelConstraints

A `GeneralSubModelConstraints` represents a set of constraints to be applied to a set of submodels. The submodels are specified by the `fform` field, which contains the identifier of the submodel. 
The `constraints` field contains the constraints to be applied to all instances of this submodel on this level in the model hierarchy.

See also: [`GraphPPL.SpecificSubModelConstraints`](@ref)
"""
struct GeneralSubModelConstraints
    fform::Function
    constraints::Any
end

GeneralSubModelConstraints(fform::Function) = GeneralSubModelConstraints(fform, Constraints())

get_functional_form(c::GeneralSubModelConstraints) = c.fform

get_submodel(c::GeneralSubModelConstraints) = c.fform
get_constraint(c::GeneralSubModelConstraints) = c.constraints

"""
    SpecificSubModelConstraints

A `SpecificSubModelConstraints` represents a set of constraints to be applied to a specific submodel. The submodel is specified by the `tag` field, which contains the identifier of the submodel. 

See also: [`GraphPPL.GeneralSubModelConstraints`](@ref)
"""
struct SpecificSubModelConstraints
    submodel::FactorID
    constraints::Any
end

SpecificSubModelConstraints(submodel::FactorID) = SpecificSubModelConstraints(submodel, Constraints())

function Base.show(io::IO, constraint::Union{SpecificSubModelConstraints, GeneralSubModelConstraints})
    return print(
        IOContext(io, (:indent => get(io, :indent, 0) + 2), (:head => false)),
        "q(",
        get_submodel(constraint),
        ") = ",
        get_constraint(constraint)
    )
end

get_submodel(c::SpecificSubModelConstraints) = c.submodel
get_constraint(c::SpecificSubModelConstraints) = c.constraints

"""
    Constraints

An instance of `Constraints` represents a set of constraints to be applied to a variational posterior in a factor graph model.
"""
struct Constraints{F, P, M, G, S, C}
    factorization_constraints::F
    marginal_form_constraints::P
    message_form_constraints::M
    general_submodel_constraints::G
    specific_submodel_constraints::S
    source_code::C
end

factorization_constraints(c::Constraints) = c.factorization_constraints
marginal_form_constraints(c::Constraints) = c.marginal_form_constraints
message_form_constraints(c::Constraints) = c.message_form_constraints
general_submodel_constraints(c::Constraints) = c.general_submodel_constraints
specific_submodel_constraints(c::Constraints) = c.specific_submodel_constraints
source_code(c::Constraints) = c.source_code

# By default `Constraints` are being created with an empty source code
Constraints() = Constraints("")

Constraints(source_code::String) = Constraints(
    Vector{FactorizationConstraint}(),
    Vector{MarginalFormConstraint}(),
    Vector{MessageFormConstraint}(),
    Dict{Function, GeneralSubModelConstraints}(),
    Dict{FactorID, SpecificSubModelConstraints}(),
    source_code
)

Constraints(constraints::Vector) = begin
    c = Constraints()
    for constraint in constraints
        Base.push!(c, constraint)
    end
    return c
end

function Base.show(io::IO, c::Constraints)
    indent = get(io, :indent, 1)
    head = get(io, :head, true)
    if head
        print(io, "Constraints: \n")
    else
        print(io, "\n")
    end
    for constraint in get_constraints(c)
        print(io, "  "^indent)
        print(io, constraint)
        print(io, "\n")
    end
    return
end

# These methods do not specialize on the constraint: each number of variables makes a new type
Base.@nospecializeinfer function Base.push!(c::Constraints, @nospecialize(constraint::FactorizationConstraint))
    if any(other -> issetequal(get_variables(other), get_variables(constraint)), c.factorization_constraints)
        error("Cannot add $(constraint) to constraint set as this combination of variable names is already in use.")
    end
    push!(c.factorization_constraints, constraint)
end

Base.@nospecializeinfer function Base.push!(c::Constraints, @nospecialize(constraint::MarginalFormConstraint))
    if any(other -> issetequal(get_variables(other), get_variables(constraint)), c.marginal_form_constraints)
        error("Cannot add $(constraint) to constraint set as these variables already have a functional form constraint applied.")
    end
    push!(c.marginal_form_constraints, constraint)
end

Base.@nospecializeinfer function Base.push!(c::Constraints, @nospecialize(constraint::MessageFormConstraint))
    if any(other -> get_variables(other) == get_variables(constraint), c.message_form_constraints)
        error("Cannot add $(constraint) to constraint set as message on edge $(get_variables(constraint)) is already defined.")
    end
    push!(c.message_form_constraints, constraint)
end

function Base.push!(c::Constraints, constraint::GeneralSubModelConstraints)
    if any(keys(general_submodel_constraints(c)) .== Ref(get_submodel(constraint)))
        error(
            "Cannot add $(constraint) to constraint set as constraints are already specified for submodels of type $(get_submodel(constraint))."
        )
    end
    return general_submodel_constraints(c)[get_submodel(constraint)] = constraint
end

function Base.push!(c::Constraints, constraint::SpecificSubModelConstraints)
    if any(keys(specific_submodel_constraints(c)) .== Ref(get_submodel(constraint)))
        error(
            "Cannot add $(constraint) to $(c) to constraint set as constraints are already specified for submodel $(get_submodel(constraint))."
        )
    end
    return specific_submodel_constraints(c)[get_submodel(constraint)] = constraint
end

Base.:(==)(left::Constraints, right::Constraints) =
    left.factorization_constraints == right.factorization_constraints &&
    left.marginal_form_constraints == right.marginal_form_constraints &&
    left.message_form_constraints == right.message_form_constraints &&
    left.general_submodel_constraints == right.general_submodel_constraints &&
    left.specific_submodel_constraints == right.specific_submodel_constraints

get_constraints(c::Constraints) = Iterators.flatten(
    (
        factorization_constraints(c),
        marginal_form_constraints(c),
        message_form_constraints(c),
        values(general_submodel_constraints(c)),
        values(specific_submodel_constraints(c)),
    )
)

Base.push!(c_set::GeneralSubModelConstraints, c) = push!(get_constraint(c_set), c)
Base.push!(c_set::SpecificSubModelConstraints, c) = push!(get_constraint(c_set), c)

struct ResolvedIndexedVariable{T}
    variable::IndexedVariable{T}
    context::Context
end

ResolvedIndexedVariable(variable::Symbol, index, context::Context) = ResolvedIndexedVariable(IndexedVariable(variable, index), context)

get_variable(var::ResolvedIndexedVariable) = var.variable
get_name(var::ResolvedIndexedVariable) = get_name(get_variable(var))
get_index(var::ResolvedIndexedVariable) = get_index(get_variable(var))
get_context(var::ResolvedIndexedVariable) = var.context

Base.show(io::IO, var::ResolvedIndexedVariable{T}) where {T} = print(io, get_variable(var))

# Is the variable node `nodedata` a part of `var`? The checks compare the name, the context, and the index.
function Base.in(nodedata::VariableNodeData, var::ResolvedIndexedVariable)
    (get_name(nodedata) === get_name(var) && get_context(nodedata) === get_context(var)) || return false
    # The index field has type `Any`. Branch on the common types to avoid a dynamic dispatch.
    i = get_index(nodedata)
    if i isa Int || i isa Nothing || i isa Tuple{Int, Int}
        return contains_index(var, i)
    end
    return contains_index(var, i)::Bool
end

# Is the variable at the index `i` a part of `var`, for a variable with the name and the context of `var`?
contains_index(::ResolvedIndexedVariable{Nothing}, i) = true
contains_index(var::ResolvedIndexedVariable{<:Union{Int, NTuple{N, Int} where {N}}}, i::Union{Int, Nothing}) = get_index(var) == i
contains_index(var::ResolvedIndexedVariable{<:Union{SplittedRange, CombinedRange, UnitRange}}, i::Int) = i ∈ get_index(var)
contains_index(var::ResolvedIndexedVariable{<:Union{SplittedRange, CombinedRange, UnitRange}}, ::Nothing) = false
contains_index(var::ResolvedIndexedVariable{<:Union{Int, Tuple, SplittedRange, CombinedRange, UnitRange}}, i::NTuple{N, Int}) where {N} =
    cached_flattened_index(get_tensor_variable(get_context(var), get_name(var), Val(N)), i) ∈ get_index(var)

struct ResolvedConstraintLHS{V}
    variables::V
end

get_variables(var::ResolvedConstraintLHS) = var.variables

Base.in(nodedata::VariableNodeData, var::ResolvedConstraintLHS) = any(map(v -> (nodedata ∈ v)::Bool, get_variables(var)))

Base.:(==)(left::ResolvedConstraintLHS, right::ResolvedConstraintLHS) = get_variables(left) == get_variables(right)

struct ResolvedFactorizationConstraintEntry{V}
    variables::V
end

get_variables(var::ResolvedFactorizationConstraintEntry) = var.variables

Base.in(nodedata::VariableNodeData, var::ResolvedFactorizationConstraintEntry) = any(map(v -> (nodedata ∈ v)::Bool, get_variables(var)))

struct ResolvedFactorizationConstraint{V <: ResolvedConstraintLHS, F}
    lhs::V
    rhs::F
end

Base.:(==)(
    left::ResolvedFactorizationConstraint{V, F} where {V <: ResolvedConstraintLHS, F},
    right::ResolvedFactorizationConstraint{V, F} where {V <: ResolvedConstraintLHS, F}
) = left.lhs == right.lhs && left.rhs == right.rhs

lhs(constraint::ResolvedFactorizationConstraint) = constraint.lhs
rhs(constraint::ResolvedFactorizationConstraint) = constraint.rhs

function in_lhs(constraint::ResolvedFactorizationConstraint, node::VariableNodeData)
    return (in(node, lhs(constraint)) || !isnothing(get_link(node)) && any(l -> in_lhs(constraint, l), get_link(node)))::Bool
end

struct ResolvedFunctionalFormConstraint{V <: ResolvedConstraintLHS, F}
    lhs::V
    rhs::F
end

lhs(constraint::ResolvedFunctionalFormConstraint) = constraint.lhs
rhs(constraint::ResolvedFunctionalFormConstraint) = constraint.rhs

const ResolvedConstraint = Union{ResolvedFactorizationConstraint, ResolvedFunctionalFormConstraint}

# A `Vector` used as a stack, read from the top as `DataStructures.Stack` iterates: a `Stack`
# allocates a 1024-element block on creation, once per model even without constraints.
struct ConstraintStack
    constraints::Vector{ResolvedConstraint}
    context_counts::Dict{Context, Int}
    # The functional form of a factor => `true` if the node is stochastic. `get_node_behaviour` is a runtime dispatch
    # on the functional form (type `Any` in the node data), so the pass computes it once for each form.
    stochastic::IdDict{Any, Bool}
end

constraints(stack::ConstraintStack) = Iterators.reverse(stack.constraints)
context_counts(stack::ConstraintStack) = stack.context_counts
Base.getindex(stack::ConstraintStack, context::Context) = context_counts(stack)[context]

ConstraintStack() = ConstraintStack(ResolvedConstraint[], Dict{Context, Int}(), IdDict{Any, Bool}())

function is_stochastic_node!(stack::ConstraintStack, model::Model, fform)
    cached = get(stack.stochastic, fform, nothing)
    cached === nothing || return cached::Bool
    stochastic = get_node_behaviour(model, fform) isa Stochastic
    stack.stochastic[fform] = stochastic
    return stochastic
end

function Base.push!(stack::ConstraintStack, constraint::Any, context::Context)
    push!(stack.constraints, constraint)
    return if haskey(context_counts(stack), context)
        context_counts(stack)[context] += 1
    else
        context_counts(stack)[context] = 1
    end
end

function Base.pop!(stack::ConstraintStack, context::Context)
    if haskey(context_counts(stack), context)
        if context_counts(stack)[context] == 0
            return false
        end
        context_counts(stack)[context] -= 1
        pop!(stack.constraints)
        return true
    end
    return false
end

Base.iterate(stack::ConstraintStack, state...) = iterate(constraints(stack), state...)
Base.length(stack::ConstraintStack) = length(stack.constraints)
Base.eltype(::Type{ConstraintStack}) = ResolvedConstraint

function mean_field_constraint!(constraint::BoundedBitSetTuple)
    fill!(contents(constraint), false)
    for i in 1:length(constraint)
        constraint[i, i] = true
    end
    return constraint
end

function mean_field_constraint!(constraint::BoundedBitSetTuple, index::Int)
    return mean_field_constraint!(constraint, (index,))
end

function mean_field_constraint!(constraint::BoundedBitSetTuple, referenced_indices::NTuple{N, Int} where {N})
    for i in referenced_indices
        constraint[i, :] = false
        constraint[:, i] = false
        constraint[i, i] = true
    end
    return constraint
end

"""
    materialize_constraints!(model::Model)

Materializes all constraints in `Model`. This function should be called before running inference as it converts the BitSet representation of a constraint in individual nodes to the tuple representation containing all interface names.

# Arguments
- `model::Model`: The probabilistic model to materialize constraints for.

"""
function materialize_constraints!(model::Model)
    for node in get_factors(model)
        materialize_constraints!(model, node)
    end
    return
end

# The node data of the variables of a factor node, in the sequence of the edges (4.9 `neighbor_data(properties)`)
factor_neighbor_data(model::Model, node::FactorNodeLabel) = map(v -> get_variable_data(model, v), variable_neighbors(model, node))

"""
    materialize_constraints!(model::Model, node::FactorNodeLabel)

Materializes the factorization constraint of the factor node `node` in `model`.
This function converts the BitSet representation of a constraint in the node data to the tuple representation containing all interface names.
"""
function materialize_constraints!(model::Model, node::FactorNodeLabel)
    node_data = get_factor_data(model, node)
    constraint_bitset = get_extra(node_data, VariationalConstraintsFactorizationBitSetKey)

    # Factorize out `neighbors` for which `is_factorized` is `true`
    materialize_is_factorized_neighbors!(model, constraint_bitset, variable_neighbors(model, node))

    # No factorisation at all, the common case: one cluster of every interface.
    if all(contents(constraint_bitset))
        set_extra!(node_data, VariationalConstraintsFactorizationIndicesKey, (collect(1:size(contents(constraint_bitset), 1)),))
        return nothing
    end

    clusters = partition_clusters(contents(constraint_bitset))
    if isnothing(clusters)
        error(
            lazy"Factorization constraint set at node $(node_data) is not a valid constraint set. Please check your model definition and constraint specification. (Constraint set: $constraint_bitset)"
        )
    end
    # `ntuple` has a type stable branch for a small number of clusters, `Tuple(clusters)` does not
    set_extra!(node_data, VariationalConstraintsFactorizationIndicesKey, ntuple(k -> clusters[k], length(clusters)))
    return nothing
end

"""
    partition_clusters(contents::AbstractMatrix{Bool})

The clusters of a factorization matrix, in the sequence of their first interface: one vector of indices for each distinct column.
Gives `nothing` if the distinct columns are not a partition, that is, if an index is not in exactly one of them.
"""
function partition_clusters(contents::AbstractMatrix{Bool})
    clusters = Vector{Int}[]
    for j in axes(contents, 2)
        k = findfirst(cluster -> j in cluster, clusters)
        if isnothing(k)
            contents[j, j] || return nothing
            push!(clusters, findall(view(contents, :, j)))
        elseif view(contents, :, j) != view(contents, :, first(clusters[k]))
            return nothing
        end
    end
    # Each index is in a cluster, so the clusters have no common index if their lengths add up
    return sum(length, clusters; init = 0) == size(contents, 1) ? clusters : nothing
end

materialize_constraints!(model::Model, node::VariableNodeLabel) = nothing

function materialize_is_factorized_neighbors!(constraint_bitset::BoundedBitSetTuple, neighbors)
    for (i, neighbor) in enumerate(neighbors)
        if is_factorized(neighbor)
            mean_field_constraint!(constraint_bitset, i)
        end
    end
    return constraint_bitset
end

# The same for the labels of the neighbors: reads the node data of each neighbor without a vector of node data
function materialize_is_factorized_neighbors!(model::Model, constraint_bitset::BoundedBitSetTuple, neighbors::AbstractVector{VariableNodeLabel})
    for (i, neighbor) in enumerate(neighbors)
        if is_factorized(get_variable_data(model, neighbor))
            mean_field_constraint!(constraint_bitset, i)
        end
    end
    return constraint_bitset
end

__resolve_index_consistency(model, labels, findex::Int, lindex::Int) = (findex, lindex)
function __resolve_index_consistency(model, labels, findex::NTuple{N, Int}, lindex::NTuple{N, Int}) where {N}
    differing_indices = findall(map(indices -> indices[1] != indices[2], zip(findex, lindex)))
    if length(differing_indices) == 1 && first(differing_indices) == N
        # The full array of the sliced variable, from the context in the node data
        fdata = get_variable_data(model, first(labels))
        full_array = get_variable(get_context(fdata), get_name(fdata))
        return flattened_index(full_array, findex), flattened_index(full_array, lindex)
    else
        throw(
            NotImplementedError(
                "Congratulations, you tried to define a factorization constraint for a >2 dimensional random variable where there is either more than one differing index between the endpoints of the constraint, or you've sliced the random variable in more than 1 dimension. We've thought about this
edge case but don't know how we can resolve this, let alone efficiently. Please open an issue on GitHub if you need this feature, or consider changing your model definition. Furthermore, PR's are always welcome!"
            )
        )
    end
end

__resolve(model::Model, label::VariableRef) = __resolve(model, get_if_created(model, label.context, label))
__resolve(model::Model, label::AbstractArray{T}) where {T <: VariableRef} = __resolve(
    model, map(l -> get_if_created(model, l.context, l), label)
)

function __resolve(model::Model, label::VariableNodeLabel)
    data = get_variable_data(model, label)
    # The index field has type `Any`. Branch on the common types to avoid a dynamic dispatch.
    i = get_index(data)
    if i isa Nothing
        return __resolve(model, data, i)
    elseif i isa Int
        return __resolve(model, data, i)
    else
        return __resolve(model, data, i)
    end
end

function __resolve(::Model, data::VariableNodeData, i::Union{Nothing, Int})
    # The variable is either a single variable or in a vector, then we don't really care.
    return ResolvedIndexedVariable(get_name(data), i, get_context(data))
end

function __resolve(model::Model, data::VariableNodeData, i::NTuple{N, Int} where {N})
    full_array = get_variable(get_context(data), get_name(data))
    return ResolvedIndexedVariable(get_name(data), flattened_index(full_array, i), get_context(data))
end

function __resolve(model::Model, labels::AbstractArray{T, 1}) where {T <: VariableNodeLabel}
    fdata = get_variable_data(model, first(labels))
    ldata = get_variable_data(model, last(labels))
    if get_name(fdata) != get_name(ldata)
        throw(UnresolvableFactorizationConstraintError("Cannot resolve factorization constraint for $(get_name(fdata)) and $(get_name(ldata))."))
    end
    # If we make a slice of a matrix in the constraints, we end up here (for example, q(x[1], x[2]) = q(x[1])q(x[2]) for matrix valued x).
    # Then the indices of `fdata` and `ldata` will be `Tuple`, and we need to resolve this to a single `Int` in the dimension in which they differ
    findex, lindex = __resolve_index_consistency(model, labels, get_index(fdata), get_index(ldata))
    return ResolvedIndexedVariable(get_name(fdata), CombinedRange(findex, lindex), get_context(fdata))
end

function __resolve(model::Model, labels::AbstractArray{T, N} where {T <: VariableNodeLabel}) where {N}
    findex, flabel = first_with_index(labels)
    lindex, llabel = last_with_index(labels)

    fdata = get_variable_data(model, flabel)
    ldata = get_variable_data(model, llabel)

    # We have to test whether or not the `ResizableArray` of labels passed is a slice. If it is, we throw because the constraint is unresolvable
    if CartesianIndex(get_index(fdata)) != findex || CartesianIndex(get_index(ldata)) != lindex
        throw(
            UnresolvableFactorizationConstraintError(
                lazy"Did you pass a slice of the variable to a submodel ($(get_name(fdata))), and then tried to factorize it? These partial factorization constraints cannot be resolved and are not supported."
            )
        )
    end

    return ResolvedIndexedVariable(get_name(fdata), CombinedRange(flattened_index(labels, findex.I), flattened_index(labels, lindex.I)), get_context(fdata))
end

function resolve(model::Model, context::Context, variable::IndexedVariable{<:SplittedRange})
    global_label = unroll(get_variable(context, get_name(variable)))
    resolved_indices = __factorization_specification_resolve_index(get_index(variable), global_label, get_name(variable))
    firstdata = get_variable_data(model, global_label[firstindex(resolved_indices)])
    lastdata = get_variable_data(model, global_label[lastindex(resolved_indices)])
    if get_name(firstdata) != get_name(lastdata)
        error("Cannot resolve factorization constraint for $(get_name(firstdata)) and $(get_name(lastdata)).")
    end
    return ResolvedIndexedVariable(get_name(firstdata), SplittedRange(get_index(firstdata), get_index(lastdata)), get_context(firstdata))
end

# The variational constraints plugin should not attempt to create new variables in the model
# Even if the `maycreate` flag was set to `True` at this point we assume that the variable has been created already
unroll_no_create(something) = unroll(set_may_create(something, False()))

function resolve(model::Model, context::Context, variable::IndexedVariable{Nothing})
    # Fast path: a single variable of this context (type-stable, no proxy to unroll)
    label = get(individual_variables(context), get_name(variable), nothing)
    label !== nothing && return __resolve(model, label)
    global_label = unroll_no_create(get_variable(context, get_name(variable)))
    return __resolve(model, global_label)
end

function resolve(model::Model, context::Context, variable::IndexedVariable)
    global_label = unroll_no_create(get_variable(context, get_name(variable)))
    global_label isa VariableNodeLabel && return get_element(global_label, variable)
    global_label = global_label[get_index(variable)...]
    return __resolve(model, global_label)
end

resolve(model::Model, context::Context, variable::IndexedVariable{CombinedRange{NTuple{N, Int}, NTuple{N, Int}}}) where {N} = throw(
    UnresolvableFactorizationConstraintError("Cannot resolve factorization constraint for a combined range of dimension > 2.")
)

function resolve(model::Model, context::Context, variable::IndexedVariable{<:CombinedRange})
    global_label = view(unroll_no_create(get_variable(context, get_name(variable))), firstindex(get_index(variable)):lastindex(get_index(variable)))
    return __resolve(model, global_label)
end

function resolve(model::Model, context::Context, constraint::FactorizationConstraint)
    vfiltered = filter(variable -> has_variable(context, get_name(variable)), get_variables(constraint))
    if length(vfiltered) != length(get_variables(constraint)) && warnings_enabled(model)
        @warn "Some variables in factorization constraint $constraint are not present in the context: $(absent_names_text(context, get_variables(constraint)))"
    end
    lhs = map(variable -> resolve(model, context, variable), vfiltered)
    rhs = map(
        entry -> begin
            fentries = filter(var -> has_variable(context, get_name(var)), entries(entry))
            ResolvedFactorizationConstraintEntry(map(variable -> resolve(model, context, variable), fentries))
        end,
        get_constraint(constraint)
    )
    return ResolvedFactorizationConstraint(ResolvedConstraintLHS(lhs), rhs)
end

resolve(model::Model, context::Context, variable::VariableNodeLabel, ::MeanField) = __resolve(model, variable)
resolve(model::Model, context::Context, variable::AbstractArray{<:VariableNodeLabel, N}, ::MeanField) where {N} = begin
    firstdata = get_variable_data(model, first(variable))
    ResolvedIndexedVariable(get_name(firstdata), SplittedRange(firstindex(variable), lastindex(variable)), get_context(firstdata))
end

function resolve(model::Model, context::Context, constraint::FactorizationConstraint{V, <:MeanField} where {V})
    vfiltered = filter(variable -> has_variable(context, get_name(variable)), get_variables(constraint))
    if length(vfiltered) != length(get_variables(constraint)) && warnings_enabled(model)
        @warn "Some variables in factorization constraint $constraint are not present in the context: $(absent_names_text(context, get_variables(constraint)))"
    end
    lhs = map(variable -> resolve(model, context, variable), vfiltered)
    rhs = map(
        variable -> ResolvedFactorizationConstraintEntry(
            (
                resolve(model, context, unroll_no_create(get_variable(context, get_name(variable))), MeanField()),
            )
        ),
        vfiltered
    )
    return ResolvedFactorizationConstraint(ResolvedConstraintLHS(lhs), rhs)
end

function is_factorized(nodedata::VariableNodeData)
    if is_constant(nodedata)
        return true
    end
    _factorized = get_extra(nodedata, :factorized, false)
    if _factorized
        return true
    end
    if !isnothing(get_link(nodedata))
        return all(link -> is_factorized(link), get_link(nodedata))::Bool
    end
    return false
end

function is_applicable(neighbors, constraint::ResolvedFactorizationConstraint)
    lhsc = lhs(constraint)
    return any(neighbors) do neighbor
        # The constraint is potentially applicable if any of the neighbor is directly listed in the LHS of the constraint
        # OR if any of its links
        plink = get_link(neighbor)
        return neighbor ∈ lhsc || (!isnothing(plink) && any(link -> link ∈ lhsc, plink))
    end
end

function is_decoupled(var_1::VariableNodeData, var_2::VariableNodeData, constraint::ResolvedFactorizationConstraint)::Bool
    if !in_lhs(constraint, var_1) || !in_lhs(constraint, var_2)
        return false
    end

    linkvar_1 = get_link(var_1)
    linkvar_2 = get_link(var_2)

    if !isnothing(linkvar_1)
        return is_decoupled_one_linked(linkvar_1, var_2, constraint)
    elseif !isnothing(linkvar_2)
        return is_decoupled_one_linked(linkvar_2, var_1, constraint)
    end

    # `map` over a tuple of entries of different types is type stable, `any` over it is not
    return any(map(entry -> var_1 ∈ entry && is_decoupled(var_2, entry), rhs(constraint)))
end

function is_decoupled_one_linked(links, unlinked::VariableNodeData, constraint::ResolvedFactorizationConstraint)::Bool
    # Check only links that are actually relevant to the factorization constraint,
    # We skip links that are already factorized explicitly since there is no need to check them again
    flinks = Iterators.filter(link -> !is_factorized(link), links)
    # Check if all linked variables have exactly the same "is_decoupled" output
    # Otherwise we are being a bit conservative here and throw an ambiguity error
    allequal, result = lazy_bool_all_equal(link -> is_decoupled(link, unlinked, constraint), flinks)
    if allequal
        return result
    else
        # Perhaps, this is possible to resolve automatically, but that would required
        # quite some difficult graph traversal logic, so for now we just throw an error
        throw(UnresolvableFactorizationConstraintError(unnamed_expression_text(links, constraint)))
    end
end

function unnamed_expression_text(links, constraint::ResolvedFactorizationConstraint)
    names = unique!(named_links!(String[], links))
    clusters = map(entry -> join(unique(map(get_name, entry.variables)), ", "), rhs(constraint))
    left = join(unique(map(get_name, get_variables(lhs(constraint)))), ", ")
    constraint_text = "q($left) = " * join(map(cluster -> "q($cluster)", clusters))
    return """
    The constraint `$constraint_text` does not say to which cluster an expression without a name belongs. The expression depends on $(join(map(name -> "`$name`", names), ", ", " and ")), and the constraint does not treat them in the same way.

      What to try:
        • give the expression a name in the model, for example `m := A * x + B * u` in place of `A * x + B * u` inside another statement
        • add this name to one of the clusters in the constraint, for example `q(x, m, u) = q(x, m)q(u)`"""
end

# The names of the variables in `links`. An expression inside another expression has no name, so its own links take its place.
function named_links!(names, links)
    for link in links
        if is_anonymous(link) && !isnothing(get_link(link))
            named_links!(names, get_link(link))
        elseif !is_constant(link)
            push!(names, describe_variable(link))
        end
    end
    return names
end

__is_splitted_range(::ResolvedIndexedVariable{<:SplittedRange}) = true
__is_splitted_range(::ResolvedIndexedVariable) = false

function is_decoupled(var::VariableNodeData, entry::ResolvedFactorizationConstraintEntry)::Bool
    # This function checks if the `variable` is not a part of the `entry`
    return all(map(entryvar -> var ∉ entryvar || __is_splitted_range(entryvar), entry.variables))
end

# In comparison to the standard `allequal` also supports `f -> Bool`
# and returns the result of the very first invocation
# throws an error if the itr is empty
function lazy_bool_all_equal(f, itr)::Tuple{Bool, Bool}
    started::Bool = false
    result::Bool = false
    for item in itr
        if !started
            result = f(item)::Bool
            started = true
        else
            if result !== f(item)::Bool
                return false, result
            end
        end
    end
    started || error("Empty iterator in the `lazy_bool_all_equal` fucntion is not supported.")
    return true, result
end

function convert_to_bitsets(::Model, ::FactorNodeLabel, neighbors, constraint::ResolvedFactorizationConstraint)
    return decouple_neighbors!(BoundedBitSetTuple(length(neighbors)), neighbors, constraint)
end

# Removes from `bitset` each pair of neighbors that `constraint` puts in different clusters
function decouple_neighbors!(bitset::BoundedBitSetTuple, neighbors, constraint::ResolvedFactorizationConstraint)
    for (i, v1) in enumerate(neighbors)
        for (j, v2) in enumerate(neighbors)
            if j > i && is_decoupled(v1, v2, constraint)
                delete!(bitset, i, j)
                delete!(bitset, j, i)
            end
        end
    end
    return bitset
end

# The constraints on a stack have different types. This function is the only dynamic dispatch for each factor and constraint.
function apply_factorization_constraint!(bitset::BoundedBitSetTuple, neighbors, constraint::ResolvedFactorizationConstraint)
    is_applicable(neighbors, constraint) && decouple_neighbors!(bitset, neighbors, constraint)
    return nothing
end

const FormConstraint = Union{MarginalFormConstraint, MessageFormConstraint}
form_constraint_symbol(::MarginalFormConstraint) = "q"
form_constraint_symbol(::MessageFormConstraint) = "μ"

# The variables of a form constraint, or an error that says what to write in place of a form that is not supported
form_constraint_nodes(context::Context, constraint::FormConstraint) = form_constraint_nodes(context, constraint, get_variables(constraint))

function form_constraint_nodes(context::Context, constraint::FormConstraint, variable::IndexedVariable)
    q, name, index = form_constraint_symbol(constraint), get_name(variable), get_index(variable)
    if any(i -> i isa Union{CombinedRange, SplittedRange, AbstractRange}, index isa Tuple ? index : (index,))
        one = join((i isa Union{Integer, FunctionalIndex} ? i : 1 for i in (index isa Tuple ? index : (index,))), ", ")
        throw(
            NotImplementedError(
                "The form constraint `$q($variable) :: ...` uses a range of indices, which is not supported yet. Write `$q($name) :: ...` for all elements of `$name`, or one constraint for each element, such as `$q($name[$one]) :: ...`."
            )
        )
    end
    has_variable(context, name) || throw(
        ArgumentError("The form constraint `$q($variable) :: ...` is for a variable that is not in the model: $(rstrip(absent_names_text(context, (variable,))))")
    )
    return unroll_no_create(get_variable(context, variable))
end

function form_constraint_nodes(::Context, constraint::FormConstraint, variables)
    q = form_constraint_symbol(constraint)
    throw(
        NotImplementedError(
            "The form constraint `$q($(join(variables, ", "))) :: ...` is for more than one variable, which is not supported yet. Write one constraint for each variable: $(join(("`$q($variable) :: ...`" for variable in variables), ", "))."
        )
    )
end

function apply_constraints!(model::Model, context::Context, marginal_constraint::MarginalFormConstraint)
    applicable_nodes = form_constraint_nodes(context, marginal_constraint)
    for node in applicable_nodes
        data = get_variable_data(model, node)
        if has_extra(data, VariationalConstraintsMarginalFormConstraintKey)
            if warnings_enabled(model)
                @warn lazy"Variable $(describe_variable(data)) already has functional form constraint $(get_extra(data, VariationalConstraintsMarginalFormConstraintKey)) applied, therefore $(get_constraint(marginal_constraint)) will not be applied"
            end
        else
            set_extra!(data, VariationalConstraintsMarginalFormConstraintKey, get_constraint(marginal_constraint))
        end
    end
    return
end

function apply_constraints!(model::Model, context::Context, message_constraint::MessageFormConstraint)
    applicable_nodes = form_constraint_nodes(context, message_constraint)
    for node in applicable_nodes
        data = get_variable_data(model, node)
        if has_extra(data, VariationalConstraintsMessagesFormConstraintKey)
            if warnings_enabled(model)
                @warn lazy"Variable $(describe_variable(data)) already has functional form constraint $(get_extra(data, VariationalConstraintsMessagesFormConstraintKey)) applied, therefore $(get_constraint(message_constraint)) will not be applied"
            end
        else
            set_extra!(data, VariationalConstraintsMessagesFormConstraintKey, get_constraint(message_constraint))
        end
    end
    return
end

function apply_constraints!(model::Model, context::Context, constraints)
    return apply_constraints!(model, context, constraints, ConstraintStack())
end

# Mean-field constraint simply applies the entire mean-field factorization to all the nodes in the model
# Ignores `default_constraints` from the submodels and forces everything to be `MeanField`
function apply_constraints!(model::Model, ::Context, ::MeanField, ::ConstraintStack)
    for node in get_factors(model)
        constraint_bitset = get_extra(get_factor_data(model, node), VariationalConstraintsFactorizationBitSetKey)
        mean_field_constraint!(constraint_bitset)
    end
    return
end

function apply_constraints!(model::Model, context::Context, constraint_set::Constraints, stack::ConstraintStack)
    foreach(factorization_constraints(constraint_set)) do fc
        push!(stack, resolve(model, context, fc), context)
    end
    foreach(marginal_form_constraints(constraint_set)) do ffc
        apply_constraints!(model, context, ffc)
    end
    foreach(message_form_constraints(constraint_set)) do mc
        apply_constraints!(model, context, mc)
    end
    apply_factorization_constraints!(model, context, constraints(stack), stack)
    for (factor_id, child) in pairs(children(context))
        inline_constraints = get(get_options(child), :constraints, nothing)
        if factor_id ∈ keys(specific_submodel_constraints(constraint_set))
            apply_constraints!(model, child, get_constraint(specific_submodel_constraints(constraint_set)[factor_id]), stack)
        elseif get_functional_form(factor_id) ∈ keys(general_submodel_constraints(constraint_set))
            apply_constraints!(model, child, get_constraint(general_submodel_constraints(constraint_set)[get_functional_form(child)]), stack)
        elseif inline_constraints !== nothing
            apply_constraints!(model, child, inline_constraints, stack)
        else
            apply_constraints!(model, child, default_constraints(get_functional_form(factor_id)), stack)
        end
    end
    while pop!(stack, context)
        continue
    end
    return
end

function apply_constraints!(model::Model, node::FactorNodeLabel, constraint::ResolvedFactorizationConstraint)
    node_data = get_factor_data(model, node)
    return apply_constraints!(get_node_behaviour(model, get_functional_form(node_data)), model, node, node_data, constraint)
end

apply_constraints!(::Deterministic, model::Model, node::FactorNodeLabel, node_data::FactorNodeData, constraint::ResolvedFactorizationConstraint) =
    nothing

function apply_constraints!(::Stochastic, model::Model, node::FactorNodeLabel, node_data::FactorNodeData, constraint::ResolvedFactorizationConstraint)
    # Get data for the neighbors of the node and check if the constraint is applicable
    neighbors = factor_neighbor_data(model, node)
    constraint_bitset = get_extra(node_data, VariationalConstraintsFactorizationBitSetKey)
    apply_factorization_constraint!(constraint_bitset, neighbors, constraint)
    return nothing
end

function apply_constraints!(model::Model, context::Context, constraint::ResolvedFactorizationConstraint)
    for node in values(factor_nodes(context))
        apply_constraints!(model, node, constraint)
    end
    return nothing
end

# Applies all resolved factorization constraints to each factor node of the context. The loop over the factors is the
# outer loop, so the node behaviour (a runtime dispatch on the functional form) and the neighbor data are computed once
# for each factor, not once for each factor and each constraint. The result does not depend on the order of the
# constraints, because each constraint only removes pairs of neighbors from the bitset of the factor.
function apply_factorization_constraints!(model::Model, context::Context, rfcs, stack::ConstraintStack = ConstraintStack())
    isempty(rfcs) && return nothing
    # The factors of a context often have the same functional form: check the last form first (no lookup)
    last_fform = nothing
    last_stochastic = false
    for node in values(factor_nodes(context))
        node_data = get_factor_data(model, node)
        fform = get_functional_form(node_data)
        if last_fform === nothing || fform !== last_fform
            last_stochastic = is_stochastic_node!(stack, model, fform)
            last_fform = fform
        end
        last_stochastic && apply_factorization_constraints!(Stochastic(), model, node, node_data, rfcs)
    end
    return nothing
end

apply_factorization_constraints!(::Deterministic, model::Model, node::FactorNodeLabel, node_data::FactorNodeData, rfcs) = nothing

function apply_factorization_constraints!(::Stochastic, model::Model, node::FactorNodeLabel, node_data::FactorNodeData, rfcs)
    neighbors = factor_neighbor_data(model, node)
    constraint_bitset = get_extra(node_data, VariationalConstraintsFactorizationBitSetKey)
    for constraint in rfcs
        apply_factorization_constraint!(constraint_bitset, neighbors, constraint)
    end
    return nothing
end
