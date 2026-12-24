"""
    ModelGenerator(model, kwargs, [plugins, strategy, storage, source])

Keeps a model function, its fixed keyword arguments, and the configuration of the model.
`create_model` makes a `Model` from it. Specification: `architecture/05-building-blocks/model.md`.

# Fields
- `model`: the model function
- `kwargs`: the fixed keyword arguments of the model function
- `plugins`: the plugins, a `PluginsCollection`
- `strategy`: the strategy; the default is `default_strategy(model)`
- `storage`: the kind of graph storage, a subtype of `AbstractGraphStorage`; the default is `BipartiteStorage` (decision 0003)
- `source`: the source code of the model, or `nothing`

# Examples

```jldoctest
julia> import GraphPPL: @model

julia> @model function beta_bernoulli(y)
           θ ~ Beta(1, 1)
           for i = eachindex(y)
               y[i] ~ Bernoulli(θ)
           end
       end

julia> generator = beta_bernoulli(y = rand(10));

julia> generator = GraphPPL.with_strategy(generator, GraphPPL.DefaultStrategy());

julia> generator = GraphPPL.with_plugins(generator, GraphPPL.PluginsCollection());

julia> generator = GraphPPL.with_storage(generator, GraphPPL.BipartiteStorage);

julia> println(GraphPPL.get_source(generator))
function beta_bernoulli(y)
    θ ~ Beta(1, 1)
    for i = eachindex(y)
        y[i] ~ Bernoulli(θ)
    end
end
```

See also: [`with_plugins`](@ref), [`with_strategy`](@ref), [`with_storage`](@ref), [`with_source`](@ref)
"""
struct ModelGenerator{G, K, P <: PluginsCollection, T <: AbstractStrategy, S, X}
    model::G
    kwargs::K
    plugins::P
    strategy::T
    storage::Type{S}
    source::X
end

ModelGenerator(model, kwargs) = ModelGenerator(model, kwargs, PluginsCollection())
ModelGenerator(model, kwargs, plugins) = ModelGenerator(model, kwargs, plugins, default_strategy(model))
ModelGenerator(model, kwargs, plugins, strategy) = ModelGenerator(model, kwargs, plugins, strategy, BipartiteStorage, nothing)

get_model(generator::ModelGenerator) = generator.model
get_kwargs(generator::ModelGenerator) = generator.kwargs
get_plugins(generator::ModelGenerator) = generator.plugins
get_strategy(generator::ModelGenerator) = generator.strategy
get_storage_type(generator::ModelGenerator) = generator.storage
get_source(generator::ModelGenerator) = generator.source

"""
    with_plugins(generator::ModelGenerator, plugins::PluginsCollection)

Returns a new generator. Its plugins are the plugins of `generator`, followed by `plugins`.
"""
function with_plugins(g::ModelGenerator, plugins::PluginsCollection)
    return ModelGenerator(g.model, g.kwargs, g.plugins + plugins, g.strategy, g.storage, g.source)
end

"""
    with_strategy(generator::ModelGenerator, strategy::AbstractStrategy)

Returns a new generator with the given strategy.
"""
function with_strategy(g::ModelGenerator, strategy::AbstractStrategy)
    return ModelGenerator(g.model, g.kwargs, g.plugins, strategy, g.storage, g.source)
end

"""
    with_storage(generator::ModelGenerator, ::Type{S}) where {S <: AbstractGraphStorage}

Returns a new generator with the given kind of graph storage, for example `BipartiteStorage` (decision 0003).
"""
function with_storage(g::ModelGenerator, ::Type{S}) where {S <: AbstractGraphStorage}
    return ModelGenerator(g.model, g.kwargs, g.plugins, g.strategy, S, g.source)
end

"""
    with_source(generator::ModelGenerator, source)

Returns a new generator with the given source code.
"""
function with_source(g::ModelGenerator, source)
    return ModelGenerator(g.model, g.kwargs, g.plugins, g.strategy, g.storage, source)
end

function create_model(generator::ModelGenerator)
    return create_model(generator) do model, ctx
        return (;)
    end
end

"""
    create_model([callback], generator::ModelGenerator)

Create a model from the `ModelGenerator`. Accepts an optional callback that can be used to inject extra keyword arguments
into the model creation process by downstream packages. For example:
```jldoctest
using GraphPPL, Distributions

GraphPPL.@model function beta_bernoulli(y, a, b)
    θ ~ Beta(a, b)
    for i in eachindex(y)
        y[i] ~ Bernoulli(θ)
    end
end

data_for_y = rand(Bernoulli(0.5), 100)

model = GraphPPL.create_model(beta_bernoulli(a = 1, b = 1)) do model, ctx 
    # Inject the data into the model
    y = GraphPPL.data_label(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindData), :y, data_for_y)
    return (; y = y, )
end

model isa GraphPPL.Model
# output
true
```
"""
function create_model(@nospecialize(callback), @nospecialize(generator::ModelGenerator))
    # Each model function, and each set of its arguments, makes a new type of `ModelGenerator`. This function does not specialize on
    # it, so that it is compiled one time and not for each new model. The body of the model is still specialized (`add_toplevel_model!`).
    model = Model(get_storage_type(generator), get_strategy(generator), get_plugins(generator), get_source(generator), get_model(generator))
    context = get_context(model)

    extrakwargs = callback(model, context)

    if !(extrakwargs isa NamedTuple)
        error(
            lazy"The return argument from the `ModelGenerator` callback based `create_model` must be a `NamedTuple`. Got $(typeof(extrakwargs)) instead."
        )
    end

    fixedkwargs = get_kwargs(generator)
    fixedkwargskeys = keys(fixedkwargs)

    # if keys intersect
    if any(k -> k ∈ fixedkwargskeys, keys(extrakwargs))
        error("Fixed keys in the `ModelGenerator` should not intersect with the extra keyword arguments in $(extrakwargs).")
    end

    # Construct the interfaces from the provided fixed keyword argument 
    # and the extra keyword arguments obtained from the callback
    interfaces = (; fixedkwargs..., extrakwargs...)

    # Also step 6 of `create_model` (model.md): the model hooks, one time (invariant M5).
    # The explanation is thrown outside of the `catch` block, so that Julia shows one error, not two.
    problem = try
        add_toplevel_model!(model, context, get_model(generator), interfaces)
        nothing
    catch error
        explained = explain_model_error(error, catch_backtrace(), model)
        explained === error && rethrow()
        explained
    end
    isnothing(problem) || throw(problem)

    return model
end

"""
    with_statements(generator::ModelGenerator)

Returns a generator with the [`NodeStatementPlugin`](@ref). Returns the same generator if it already has this plugin.
"""
function with_statements(generator::ModelGenerator)
    any(plugin -> plugin isa NodeStatementPlugin, get_plugins(generator).collection) && return generator
    return with_plugins(generator, PluginsCollection(NodeStatementPlugin()))
end

"""
    visualize(model::Model)
    visualize(generator::ModelGenerator; constraints = nothing, data...)

The picture of a model, a [`ModelView`](@ref). The function is public and not exported: use `GraphPPL.visualize`.

An inference package can start from this picture and add its own information with [`add_link!`](@ref) and [`add_mark!`](@ref). For
example, `visualize_model` of RxInfer adds the automatic updates of a streaming model.

With `constraints`, for example from `@constraints` or `MeanField()`, the picture also shows which variables stay joint.
"""
visualize(model::Model) = model_view(model)
visualize(generator::ModelGenerator; data...) = model_view(generator; data...)

"""
    model_view(generator::ModelGenerator; constraints = nothing, data...)

Makes the model of `generator` and gives its [`ModelView`](@ref), without inference. The keyword arguments are the data of the model:

```julia
GraphPPL.model_view(coin(); y = [1, 0, 1])
```
"""
function model_view(generator::ModelGenerator; constraints = nothing, data...)
    isnothing(constraints) || (generator = with_plugins(generator, PluginsCollection(VariationalConstraintsPlugin(constraints))))
    model = create_model(with_statements(generator)) do model, context
        # An observed value is always apart from the other variables of the posterior
        options = VariableNodeCreationOptions(kind = VariableKindData, factorized = true)
        return NamedTuple(name => data_label(model, context, options, name, value) for (name, value) in data)
    end
    return model_view(model)
end
