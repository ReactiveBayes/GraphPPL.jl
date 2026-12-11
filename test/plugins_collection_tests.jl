@testitem "PluginsCollection: construction and iteration" begin
    import GraphPPL: PluginsCollection, add_plugin

    struct APlugin1 end
    struct APlugin2 end

    @test isempty(PluginsCollection())
    @test length(PluginsCollection()) == 0

    # Any value can be a plugin. A plugin that implements no hook does nothing.
    @test !isempty(@inferred(PluginsCollection((APlugin1(),))))

    @test @inferred(PluginsCollection() + APlugin1() + APlugin2()) === PluginsCollection((APlugin1(), APlugin2()))
    @test @inferred(PluginsCollection(APlugin1(), APlugin2())) === PluginsCollection((APlugin1(), APlugin2()))
    @test @inferred(PluginsCollection(APlugin1())) === PluginsCollection((APlugin1(),))
    @test @inferred(add_plugin(PluginsCollection(APlugin1()), APlugin2())) === PluginsCollection((APlugin1(), APlugin2()))

    @test collect(PluginsCollection((APlugin1(), APlugin2()))) == [APlugin1(), APlugin2()]
    @test length(PluginsCollection((APlugin1(), APlugin2()))) == 2

    @test @inferred(PluginsCollection(APlugin1(), APlugin2()) + PluginsCollection(APlugin1(), APlugin2())) ===
        PluginsCollection(APlugin1(), APlugin2(), APlugin1(), APlugin2())
end

@testitem "PluginsCollection: plugin types are part of the collection type" begin
    import GraphPPL: PluginsCollection, plugin_types

    struct APlugin1 end
    struct APlugin2 end

    collection = PluginsCollection(APlugin1(), APlugin2())

    @test plugin_types(typeof(collection)) === Tuple{APlugin1, APlugin2}
    @test plugin_types(typeof(PluginsCollection())) === Tuple{}
end

@testitem "PluginsCollection: hooks run in the sequence of the collection, after the storage adds the element" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        PluginsCollection,
        create_model,
        get_variable_data,
        get_factor_data,
        has_edge,
        VariableNodeLabel,
        FactorNodeLabel

    # A plugin that records each hook call. It also records if the element was in the model when the hook ran.
    struct RecordingPlugin
        name::Symbol
        log::Vector{Any}
    end

    function GraphPPL.on_variable!(plugin::RecordingPlugin, model, label::VariableNodeLabel, options)
        get_variable_data(model, label) # throws if the storage does not have the variable
        push!(plugin.log, (plugin.name, :variable, label))
    end

    function GraphPPL.on_factor!(plugin::RecordingPlugin, model, label::FactorNodeLabel, options)
        get_factor_data(model, label) # throws if the storage does not have the factor
        push!(plugin.log, (plugin.name, :factor, label))
    end

    function GraphPPL.on_edge!(plugin::RecordingPlugin, model, variable::VariableNodeLabel, factor::FactorNodeLabel)
        @test has_edge(model, variable, factor)
        push!(plugin.log, (plugin.name, :edge, (variable, factor)))
    end

    function GraphPPL.on_model!(plugin::RecordingPlugin, model)
        push!(plugin.log, (plugin.name, :model, nothing))
    end

    @model function a_model()
        x ~ Normal(0, 1)
    end

    calls = []
    model = create_model(GraphPPL.with_plugins(a_model(), PluginsCollection(RecordingPlugin(:a, calls), RecordingPlugin(:b, calls))))

    # Each hook call of plugin `a` comes just before the same hook call of plugin `b`
    @test iseven(length(calls))
    for k in 1:2:length(calls)
        @test calls[k][1] === :a
        @test calls[k + 1][1] === :b
        @test calls[k][2:3] == calls[k + 1][2:3]
    end

    kinds = [entry[2] for entry in calls if entry[1] === :a]
    @test count(==(:variable), kinds) == GraphPPL.num_variables(model)
    @test count(==(:factor), kinds) == GraphPPL.num_factors(model)
    @test count(==(:edge), kinds) == GraphPPL.num_edges(model)

    # `on_model!` runs one time, after the model is complete
    @test count(==(:model), kinds) == 1
    @test last(kinds) === :model
end

@testitem "PluginsCollection: a plugin without hooks changes nothing" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: PluginsCollection, create_model, with_plugins

    struct NoHooksPlugin end

    @model function a_model()
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
    end

    model_without = create_model(a_model())
    model_with = create_model(with_plugins(a_model(), PluginsCollection(NoHooksPlugin())))

    @test GraphPPL.num_variables(model_with) == GraphPPL.num_variables(model_without)
    @test GraphPPL.num_factors(model_with) == GraphPPL.num_factors(model_without)
    @test GraphPPL.num_edges(model_with) == GraphPPL.num_edges(model_without)
end

@testitem "add_toplevel_model! runs the model hooks one time (as in 4.9)" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: PluginsCollection, add_toplevel_model!

    struct CountingModelPlugin
        count::Base.RefValue{Int}
    end
    GraphPPL.on_model!(plugin::CountingModelPlugin, model) = plugin.count[] += 1

    @model function toplevel_model()
        x ~ Normal(0, 1)
    end

    # A model that is built without `create_model` also gets the model hooks.
    plugin = CountingModelPlugin(Ref(0))
    model = TestUtils.create_test_model(plugins = PluginsCollection(plugin))
    add_toplevel_model!(model, toplevel_model, NamedTuple())
    @test plugin.count[] == 1

    # `create_model` runs them one time too (M5), not two times.
    plugin = CountingModelPlugin(Ref(0))
    GraphPPL.create_model(GraphPPL.with_plugins(toplevel_model(), PluginsCollection(plugin)))
    @test plugin.count[] == 1
end
