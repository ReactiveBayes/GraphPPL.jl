@testitem "Basic creation" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: ModelGenerator, create_model, Model, VariableNodeCreationOptions, FactorNodeCreationOptions, get_or_create!

    using GraphPPL, MacroTools, Static, Distributions

    @model function basic_model(a, b)
        x ~ Normal(a, b)
        z ~ Gamma(1, 1)
        y ~ Normal(x, z)
    end

    @test basic_model() isa ModelGenerator
    @test basic_model(a = 1, b = 2) isa ModelGenerator

    @test create_model(basic_model()) do model, ctx
        a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 1, factorized = true), :a, nothing)
        b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing)
        return (; a = a, b = b)
    end isa Model

    @test create_model(basic_model(a = 1, b = 2)) do model, ctx
        return (;)
    end isa Model

    @test create_model(basic_model(a = 1, b = 2)) isa Model

    # The positional arguments are not yet allowed at this point, at least print a nice error message
    @test_throws "The `basic_model` model macro does not support positional arguments" basic_model(1, 2)
    @test_throws "a = ..." basic_model(1, 2)
    @test_throws "a = ..." basic_model(1, b = 2)
    @test_throws "b = ..." basic_model(1, 2)
    @test_throws "b = ..." basic_model(a = 1, 2)
end

@testitem "Data creation via callback" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: ModelGenerator, create_model, Model, VariableNodeCreationOptions, FactorNodeCreationOptions, get_or_create!, VariableNodeLabel

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_for_model_generator(observation, a, b)
        x ~ Beta(0, 1)
        y ~ Gamma(a, b)
        observation ~ Normal(x, y)
    end

    generator = simple_model_for_model_generator(a = 1, b = 2)

    globalobservationref = Ref{Any}(nothing) # for test

    model = create_model(generator) do model, ctx
        observation = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data), :observation, nothing)
        @test isnothing(globalobservationref[])
        globalobservationref[] = observation
        return (observation = observation,)
    end

    @test model isa Model
    @test !isnothing(globalobservationref[])
    @test globalobservationref[] isa VariableNodeLabel
    @test GraphPPL.is_data(GraphPPL.get_variable_data(model, globalobservationref[]))

    nnodes = collect(GraphPPL.filter_factors(as_node(Normal), model))

    @test length(nnodes) === 1

    outvariable = first(GraphPPL.variable_neighbors(model, nnodes[1]))

    # Test that the observation ref is connected to the `out` edge of the `Gaussian` node
    @test outvariable === globalobservationref[]
    @test GraphPPL.get_name(GraphPPL.get_edge_data(model, outvariable, nnodes[1])) === :out
end

@testitem "Indexing in provided fixed kwargs" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: ModelGenerator, create_model, Model, as_node, variable_neighbors, factor_neighbors, VariableNodeLabel, get_name, is_data, is_constant, get_variable_data, get_factor_data, get_value

    using GraphPPL, MacroTools, Static, Distributions

    @model function basic_model(inputs)
        x ~ Beta(inputs[1], inputs[2])
        z ~ Gamma(1, 1)
        y ~ Normal(x, z)
    end

    @test basic_model() isa ModelGenerator

    for a in rand(2), b in rand(2)
        model = create_model(basic_model(inputs = [a, b]))

        betanodes = collect(GraphPPL.filter_factors(as_node(Beta), model))

        @test length(betanodes) === 1

        betaneighbors = GraphPPL.variable_neighbors(model, first(betanodes))

        @test betaneighbors[1] isa VariableNodeLabel
        @test get_name(get_variable_data(model, betaneighbors[1])) === :x
        @test !is_constant(get_variable_data(model, betaneighbors[1]))
        @test !is_data(get_variable_data(model, betaneighbors[1]))

        @test betaneighbors[2] isa VariableNodeLabel
        @test is_constant(get_variable_data(model, betaneighbors[2]))
        @test !is_data(get_variable_data(model, betaneighbors[2]))
        @test get_value(get_variable_data(model, betaneighbors[2])) === a

        @test betaneighbors[3] isa VariableNodeLabel
        @test is_constant(get_variable_data(model, betaneighbors[3]))
        @test !is_data(get_variable_data(model, betaneighbors[3]))
        @test get_value(get_variable_data(model, betaneighbors[3])) === b
    end
end

@testitem "Error messages" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, Model, ModelGenerator

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_for_model_generator(observation, a, b)
        x ~ Beta(0, 1)
        y ~ Gamma(a, b)
        observation ~ Normal(x, y)
    end

    @testset begin
        generator = simple_model_for_model_generator(a = 1, b = 2)

        @test generator isa ModelGenerator

        # Nonsensical return value
        @test_throws "must be a `NamedTuple`" create_model(generator) do model, ctx
            return ""
        end

        # Overlapping keys
        @test_throws "should not intersect" create_model(generator) do model, ctx
            return (a = 1,)
        end
        @test_throws "should not intersect" create_model(generator) do model, ctx
            return (b = 1,)
        end
        @test_throws "should not intersect" create_model(generator) do model, ctx
            return (a = 1, b = 2)
        end
    end

    @testset begin
        generator = simple_model_for_model_generator(c = 1)

        @test generator isa ModelGenerator

        @test_throws "Missing interface a" create_model(generator) do model, ctx
            return (b = 2, observation = 3)
        end
        @test_throws "Missing interface b" create_model(generator) do model, ctx
            return (a = 2, observation = 3)
        end
        # Too many keys, `c = 1` is extra
        @test_throws "Model simple_model_for_model_generator is not defined for 4 interfaces ((:c, :a, :b, :observation))." create_model(
            generator
        ) do model, ctx
            return (a = 1, b = 2, observation = 3)
        end
    end
end

@testitem "with_plugins" begin
    import GraphPPL: ModelGenerator, PluginsCollection, get_plugins, with_plugins, @model

    struct ArbitraryPluginForModelGeneratorTests1 end
    struct ArbitraryPluginForModelGeneratorTests2 end

    @model function simple_model(a)
        y ~ Normal(a, 1)
    end

    @testset begin
        generator = ModelGenerator(simple_model, (a = 1,))

        @test isempty(get_plugins(generator))
        @test get_plugins(generator) === PluginsCollection()

        generator_with_plugins = @inferred(with_plugins(generator, PluginsCollection(ArbitraryPluginForModelGeneratorTests1())))

        @test !isempty(get_plugins(generator_with_plugins))
        @test get_plugins(generator_with_plugins) === PluginsCollection(ArbitraryPluginForModelGeneratorTests1())
    end

    @testset begin
        generator = ModelGenerator(
            simple_model, (a = 1,), PluginsCollection(ArbitraryPluginForModelGeneratorTests1()), GraphPPL.DefaultStrategy()
        )

        @test !isempty(get_plugins(generator))
        @test get_plugins(generator) === PluginsCollection(ArbitraryPluginForModelGeneratorTests1())

        generator_with_more_plugins = @inferred(with_plugins(generator, PluginsCollection(ArbitraryPluginForModelGeneratorTests2())))

        @test !isempty(get_plugins(generator_with_more_plugins))
        @test get_plugins(generator_with_more_plugins) ===
            PluginsCollection(ArbitraryPluginForModelGeneratorTests1(), ArbitraryPluginForModelGeneratorTests2())
    end
end

@testitem "with_strategy" setup = [TestUtils] begin
    import GraphPPL: ModelGenerator, DefaultStrategy, with_strategy, get_strategy, create_model

    using GraphPPL, MacroTools, Static, Distributions

    # `GraphPPL.@model` uses the `DefaultStrategy`, while `@model` from `TestUtils` uses the `TestGraphPPLStrategy`
    GraphPPL.@model function simple_model(a)
        y ~ Normal(a, 1)
    end

    generator = ModelGenerator(simple_model, (a = 1,))
    @test get_strategy(generator) === DefaultStrategy()

    model = create_model(generator)
    @test model isa GraphPPL.Model
    @test get_strategy(model) === DefaultStrategy()

    generator_with_a_different_backend = @inferred(with_strategy(generator, TestUtils.TestGraphPPLStrategy()))
    @test get_strategy(generator_with_a_different_backend) === TestUtils.TestGraphPPLStrategy()

    model_with_a_different_backend = create_model(generator_with_a_different_backend)
    @test model_with_a_different_backend isa GraphPPL.Model
    @test get_strategy(model_with_a_different_backend) === TestUtils.TestGraphPPLStrategy()
end

@testitem "source code retrieval from ModelGenerator #1" begin
    import GraphPPL: @model
    using Distributions

    @model function beta_bernoulli(y)
        θ ~ Beta(1, 1)
        for i in eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end

    @test GraphPPL.get_source(beta_bernoulli(y = 1)) === """
    function beta_bernoulli(y)
        θ ~ Beta(1, 1)
        for i = eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end"""
end

@testitem "source code retrieval from ModelGenerator #2" begin
    import GraphPPL: @model
    using Distributions

    # Define a model with some random variables and deterministic statements
    @model function test_model(x, y)
        z ~ Normal(x, 1)
        w := z + y
        q ~ Normal(w, 1)
    end

    # Define a second model with different structure
    @model function another_model(μ, σ)
        x ~ Normal(μ, σ)
        y := x^2
        z ~ Gamma(y, 1)
    end

    # Create model instances
    model1 = test_model(x = 1, y = 2)
    model2 = another_model(μ = 0, σ = 1)

    # Get source codes
    source1 = GraphPPL.get_source(model1)
    source2 = GraphPPL.get_source(model2)

    # Expected source code (normalized whitespace)
    expected1 = """
    function test_model(x, y)
        z ~ Normal(x, 1)
        w := z + y 
        q ~ Normal(w, 1)
    end"""

    expected2 = """
    function another_model(μ, σ)
        x ~ Normal(μ, σ)
        y := x ^ 2
        z ~ Gamma(y, 1)
    end"""

    # Compare normalized strings (remove extra whitespace)
    @test replace(source1, r"\s+" => " ") == replace(expected1, r"\s+" => " ")
    @test replace(source2, r"\s+" => " ") == replace(expected2, r"\s+" => " ")

    # Verify that different models return different source code
    @test source1 != source2
end

@testitem "source code retrieval from ModelGenerator #3 partial kwargs" begin
    import GraphPPL: @model
    using Distributions

    @model function beta_bernoulli(y)
        θ ~ Beta(1, 1)
        for i in eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end

    @test GraphPPL.get_source(beta_bernoulli()) === """
    function beta_bernoulli(y)
        θ ~ Beta(1, 1)
        for i = eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end"""
end

@testitem "with_storage: the model gets the storage kind of the generator" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: with_storage, create_model, get_storage, get_storage_type, BipartiteStorage, num_variables, num_factors, num_edges

    @model function storage_model(a)
        y ~ Normal(a, 1)
    end

    generator = storage_model(a = 1)
    generator_with_storage = @inferred with_storage(generator, BipartiteStorage)
    @test get_storage_type(generator_with_storage) === BipartiteStorage

    model = create_model(generator_with_storage)
    @test get_storage(model) isa BipartiteStorage
    @test typeof(model).parameters[1] <: BipartiteStorage
    @test num_variables(get_storage(model)) == num_variables(model) == 3
    @test num_factors(get_storage(model)) == num_factors(model) == 1
    @test num_edges(get_storage(model)) == num_edges(model) == 3

    # Only a graph storage kind is permitted
    @test_throws MethodError with_storage(generator, Int)
end

@testitem "with_source: the model gets the source of the generator" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: with_source, create_model, get_source

    @model function source_model(a)
        y ~ Normal(a, 1)
    end

    generator = source_model(a = 1)
    original_source = get_source(generator)
    new_generator = with_source(generator, "the new source")
    @test get_source(new_generator) == "the new source"
    @test get_source(generator) == original_source       # the original generator does not change
    @test get_source(create_model(new_generator)) == "the new source"
    @test get_source(create_model(with_source(generator, nothing))) === nothing
end
