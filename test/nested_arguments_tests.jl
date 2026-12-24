@testitem "Keyword arguments of a nested call of data keep their names" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, create_model, get_variables, get_variable_data, get_value, is_anonymous

    gap(from, to) = to - from
    gap(; from, to) = to - from
    only_keywords(; from, to) = to - from

    @model function shifted(y, a, b, f)
        y ~ Normal(f(to = b, from = a), 1.0)
    end

    for f in (gap, only_keywords)
        # Constants: the value is computed in the model
        model = TestUtils.with_data(shifted(f = f, a = 1.0, b = 5.0); y = 1.0)
        @test 4.0 in [get_value(get_variable_data(model, v)) for v in get_variables(model)]
        # Data: the model keeps the function, and the caller gives the values in the order of the arguments
        model = TestUtils.with_data(shifted(f = f); y = 1.0, a = 1.0, b = 5.0)
        call, arguments = only(get_value(d) for d in (get_variable_data(model, v) for v in get_variables(model)) if is_anonymous(d))
        @test length(arguments) == 2 && call(5.0, 1.0) == 4.0
    end
end

@testitem "An array of variables and numbers connects the variables" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, create_model, get_factors, get_factor_data, get_functional_form, variable_neighbors, get_variable_data,
        get_edge_data, get_name, get_index, get_value, is_constant

    struct Mixture end
    GraphPPL.get_node_behaviour(::GraphPPL.DefaultStrategy, ::Type{Mixture}) = GraphPPL.Stochastic()
    GraphPPL.get_interfaces(::GraphPPL.DefaultStrategy, ::Type{Mixture}, ::GraphPPL.StaticInt{3}) = GraphPPL.StaticInterfaces((:out, :in, :weights))
    GraphPPL.get_interfaces(::GraphPPL.DefaultStrategy, ::Type{Mixture}, ::GraphPPL.StaticInt{2}) = GraphPPL.StaticInterfaces((:out, :in))

    function edges(model)
        factor = only(f for f in get_factors(model) if get_functional_form(get_factor_data(model, f)) === Mixture)
        return map(collect(variable_neighbors(model, factor))) do v
            edge, variable = get_edge_data(model, v, factor), get_variable_data(model, v)
            ((get_name(edge), get_index(edge)), is_constant(variable) ? get_value(variable) : get_name(variable))
        end
    end

    @model function mixed_array(y)
        a ~ Normal(0, 1)
        y ~ Mixture(in = [a, 1.0], weights = [0.5, 0.5])
    end
    @test edges(TestUtils.with_data(mixed_array(); y = 1.0))[2:end] == [((:in, 1), :a), ((:in, 2), 1.0), ((:weights, nothing), [0.5, 0.5])]

    @model function named(y)
        a ~ Normal(0, 1)
        y ~ Mixture(in = (first = a, second = 1.0), weights = [0.5, 0.5])
    end
    @test edges(TestUtils.with_data(named(); y = 1.0))[2:end] == [((:in, 1), :a), ((:in, 2), 1.0), ((:weights, nothing), [0.5, 0.5])]

    # The index of an argument after a collection continues after the last element
    @model function collection_first(y)
        local x
        for i in 1:3
            x[i] ~ Normal(0, 1)
        end
        w ~ Normal(0, 1)
        y ~ Mixture(x, w)
    end
    @test edges(TestUtils.with_data(collection_first(); y = 1.0))[2:end] == [((:in, 1), :x), ((:in, 2), :x), ((:in, 3), :x), ((:in, 4), :w)]

    # An array that ordinary Julia code makes
    @model function julia_array(y)
        a ~ Normal(0, 1)
        b ~ Normal(0, 1)
        xs = [a, b]
        y ~ Mixture(xs)
    end
    @test edges(TestUtils.with_data(julia_array(); y = 1.0))[2:end] == [((:in, 1), :a), ((:in, 2), :b)]
end

@testitem "A nested deterministic call of a vector of variables works with constraints" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, create_model, with_plugins, PluginsCollection, VariationalConstraintsPlugin, MeanField, get_variables,
        get_variable_data, is_anonymous, get_link, get_name

    @model function summed(y)
        local x
        for i in 1:2
            x[i] ~ Normal(0, 1)
        end
        s ~ Gamma(1, 1)
        y ~ Normal(sum(x), s)
    end
    @model function partly_summed(y)
        x ~ Normal(0, 1)
        y ~ Normal(sum([x, 1.0]), 1)
    end

    separate = @constraints begin
        q(x, s) = q(x)q(s)
    end
    for constraints in (GraphPPL.NoConstraints(), MeanField(), separate)
        model = TestUtils.with_data(with_plugins(summed(), PluginsCollection(VariationalConstraintsPlugin(constraints))); y = 1.0)
        link = only(get_link(d) for d in (get_variable_data(model, v) for v in get_variables(model)) if is_anonymous(d))
        @test map(get_name, link) == [:x, :x]
    end
    @test TestUtils.with_data(with_plugins(partly_summed(), PluginsCollection(VariationalConstraintsPlugin(MeanField()))); y = 1.0) isa GraphPPL.Model
end

@testitem "`local x ~ ...` never merges with another variable" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, create_model, filter_variables, as_variable, get_factors, num_variables, get_variable_data, get_variables, is_random

    @model function collision(y)
        local x ~ Normal(5, 1)
        x_1 ~ Normal(0, 1)
        y ~ Normal(x, x_1)
    end
    model = TestUtils.with_data(collision(); y = 1.0)
    @test length(collect(filter_variables(as_variable(:x), model))) == 1
    @test length(collect(filter_variables(as_variable(:x_1), model))) == 1

    @model function in_loop(y)
        for i in eachindex(y)
            local x ~ Normal(0, 1)
            y[i] ~ Normal(x, 1)
        end
    end
    model = TestUtils.with_data(in_loop(); y = zeros(20_000))
    @test count(v -> is_random(get_variable_data(model, v)), get_variables(model)) == 20_000
    # The work is linear in the number of statements
    create(n) = TestUtils.with_data(in_loop(); y = zeros(n))
    create(10)
    @test (@allocated create(8000)) < 6 * (@allocated create(2000))
end

@testitem "An index of a matrix in `@constraints` and `@meta` selects one element" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, @meta, create_model, with_plugins, PluginsCollection, VariationalConstraintsPlugin, MetaPlugin, get_variable,
        get_principal_submodel, get_variable_data, has_extra, get_extra

    @model function matrix(y)
        local x
        for i in 1:2, j in 1:2
            x[i, j] ~ Normal(0, 1)
            y[i, j] ~ Normal(x[i, j], 1)
        end
    end
    data = (y = zeros(2, 2),)
    marked(model, key) = [has_extra(get_variable_data(model, label), key) for label in get_variable(get_principal_submodel(model), :x).data]

    constraints = @constraints begin
        q(x[1, 2])::Normal
    end
    model = TestUtils.with_data(with_plugins(matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints))); data...)
    x = get_variable(get_principal_submodel(model), :x)
    @test [has_extra(get_variable_data(model, x[i, j]), GraphPPL.VariationalConstraintsMarginalFormConstraintKey) for i in 1:2, j in 1:2] == [false true; false false]

    meta = @meta begin
        x[1, 2] -> 1
    end
    model = TestUtils.with_data(with_plugins(matrix(), PluginsCollection(MetaPlugin(meta))); data...)
    x = get_variable(get_principal_submodel(model), :x)
    @test [has_extra(get_variable_data(model, x[i, j]), :meta) for i in 1:2, j in 1:2] == [false true; false false]

    @model function scalar(y)
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
    end
    wrong = @constraints begin
        q(x[3])::Normal
    end
    @test_throws "`x` is a single variable, but `x[3]` uses an index" TestUtils.with_data(with_plugins(scalar(), PluginsCollection(VariationalConstraintsPlugin(wrong))); y = 1.0)
end
