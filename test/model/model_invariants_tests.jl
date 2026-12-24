# Tests for the model contract: architecture/05-building-blocks/model.md (invariants M1 to M7),
# and the type-stability requirements T4 and T5 of architecture/10-quality.md.

@testitem "M1: each node and edge in the storage came from a write function of the model" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        PluginsCollection,
        with_plugins,
        create_model,
        data_label,
        VariableNodeCreationOptions,
        get_variables,
        get_factors,
        variable_neighbors,
        get_variable_data,
        is_anonymous,
        is_constant,
        is_data,
        num_variables,
        num_factors,
        num_edges,
        VariableNodeLabel,
        FactorNodeLabel

    # Records each label that a hook gets
    struct WriteRecorder
        variables::Vector{VariableNodeLabel}
        factors::Vector{FactorNodeLabel}
        edges::Vector{Tuple{VariableNodeLabel, FactorNodeLabel}}
    end
    WriteRecorder() = WriteRecorder(VariableNodeLabel[], FactorNodeLabel[], Tuple{VariableNodeLabel, FactorNodeLabel}[])
    GraphPPL.on_variable!(r::WriteRecorder, model, label, options) = push!(r.variables, label)
    GraphPPL.on_factor!(r::WriteRecorder, model, label, options) = push!(r.factors, label)
    GraphPPL.on_edge!(r::WriteRecorder, model, variable, factor) = push!(r.edges, (variable, factor))

    @model function m1_inner(θ, out)
        out ~ Normal(θ, 1)
    end

    @model function m1_model(y, c)
        x ~ Normal(0, 1)
        z ~ m1_inner(θ = x + 1)          # a submodel; `x + 1` is an anonymous variable
        for i in eachindex(y)
            y[i] ~ Normal(z * c, 1)      # an anonymous variable, the constant `c`, and data labels
        end
    end

    recorder = WriteRecorder()
    generator = with_plugins(m1_model(c = 2.0), PluginsCollection(recorder))
    model = create_model(generator) do model, ctx
        return (; y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, [1.0, 2.0, 3.0]))
    end

    # The model has each kind of variable
    datas = [get_variable_data(model, v) for v in get_variables(model)]
    @test any(is_anonymous, datas)
    @test any(is_constant, datas)
    @test any(is_data, datas)

    # Each hook ran one time for each element in the storage, and for no other element
    @test length(recorder.variables) == num_variables(model)
    @test length(recorder.factors) == num_factors(model)
    @test length(recorder.edges) == num_edges(model)
    @test allunique(recorder.variables) && allunique(recorder.factors) && allunique(recorder.edges)
    @test Set(recorder.variables) == Set(get_variables(model))
    @test Set(recorder.factors) == Set(get_factors(model))
    storage_edges = Set((v, f) for f in get_factors(model) for v in variable_neighbors(model, f))
    @test Set(recorder.edges) == storage_edges
end

@testitem "M3: the hooks change the extras in place; the data object and its type stay the same" setup = [TestUtils, MockPluginModule] begin
    import GraphPPL:
        PluginsCollection,
        get_context,
        add_variable!,
        add_factor!,
        add_edge!,
        new_variable_data,
        new_factor_data,
        new_edge_data,
        get_variable_data,
        get_factor_data,
        get_edge_data,
        has_extra,
        get_extra,
        EmptyVariableNodeCreationOptions,
        EmptyFactorNodeCreationOptions

    model = TestUtils.create_test_model(plugins = PluginsCollection(MockPluginModule.MockPlugin()))
    ctx = get_context(model)

    vdata = new_variable_data(model, ctx; name = :x)
    @test !has_extra(vdata, :mock_plugin)
    v = add_variable!(model, vdata, EmptyVariableNodeCreationOptions)
    @test get_variable_data(model, v) === vdata
    @test typeof(get_variable_data(model, v)) === typeof(vdata)
    @test get_extra(vdata, :mock_plugin) === true      # `on_variable!` ran, and wrote into the same object

    fdata = new_factor_data(model, ctx, sum)
    f = add_factor!(model, fdata, EmptyFactorNodeCreationOptions)
    @test get_factor_data(model, f) === fdata
    @test typeof(get_factor_data(model, f)) === typeof(fdata)
    @test get_extra(fdata, :mock_plugin) === true

    edata = new_edge_data(model, :in, nothing)
    @test !has_extra(edata, :mock_plugin)
    add_edge!(model, v, f, edata)
    @test get_edge_data(model, v, f) === edata
    @test typeof(get_edge_data(model, v, f)) === typeof(edata)
    @test get_extra(edata, :mock_plugin) === true      # `on_edge!` ran, and wrote into the same object
end

@testitem "M3: the hooks run for each element of a created model" setup = [TestUtils, MockPluginModule] begin
    using Distributions
    import GraphPPL:
        PluginsCollection,
        with_plugins,
        create_model,
        get_variables,
        get_factors,
        variable_neighbors,
        get_variable_data,
        get_factor_data,
        get_edge_data,
        get_extra

    @model function m3_model()
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
    end

    model = create_model(with_plugins(m3_model(), PluginsCollection(MockPluginModule.MockPlugin())))
    @test all(v -> get_extra(get_variable_data(model, v), :mock_plugin), get_variables(model))
    @test all(f -> get_extra(get_factor_data(model, f), :mock_plugin), get_factors(model))
    @test all(f -> all(v -> get_extra(get_edge_data(model, v, f), :mock_plugin), variable_neighbors(model, f)), get_factors(model))
end

@testitem "M4: a duplicate edge does not change the storage, and the hooks do not run" setup = [TestUtils] begin
    import GraphPPL:
        PluginsCollection,
        get_context,
        add_variable!,
        add_factor!,
        add_edge!,
        new_variable_data,
        new_factor_data,
        new_edge_data,
        get_edge_data,
        variable_neighbors,
        factor_neighbors,
        num_variables,
        num_factors,
        num_edges,
        EmptyVariableNodeCreationOptions,
        EmptyFactorNodeCreationOptions

    struct EdgeCounter
        count::Base.RefValue{Int}
    end
    GraphPPL.on_edge!(c::EdgeCounter, model, variable, factor) = c.count[] += 1

    counter = EdgeCounter(Ref(0))
    model = TestUtils.create_test_model(plugins = PluginsCollection(counter))
    ctx = get_context(model)
    v = add_variable!(model, new_variable_data(model, ctx; name = :x), EmptyVariableNodeCreationOptions)
    f = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
    first_edge = new_edge_data(model, :in, nothing)
    add_edge!(model, v, f, first_edge)
    @test counter.count[] == 1

    before = (num_variables(model), num_factors(model), num_edges(model), collect(variable_neighbors(model, f)), collect(factor_neighbors(model, v)))

    @test_throws "unique" add_edge!(model, v, f, new_edge_data(model, :out, nothing))

    @test (num_variables(model), num_factors(model), num_edges(model), collect(variable_neighbors(model, f)), collect(factor_neighbors(model, v))) == before
    @test get_edge_data(model, v, f) === first_edge
    @test counter.count[] == 1
end

@testitem "M6 / T5: create_model is inferred and gives a concrete model type" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, Model, get_storage, get_context, get_strategy, get_plugins, get_source

    @model function m6_model(a, b)
        x ~ Normal(a, b)
    end

    generator = m6_model(a = 0.0, b = 1.0)
    model = @inferred create_model(generator)
    @test model isa Model
    @test isconcretetype(typeof(model))

    # The read functions of the model return concrete types
    @test isconcretetype(typeof(@inferred get_storage(model)))
    @test (@inferred get_context(model)) isa GraphPPL.Context
    @test isconcretetype(typeof(@inferred get_strategy(model)))
    @test isconcretetype(typeof(@inferred get_plugins(model)))
    @test isconcretetype(typeof(@inferred get_source(model)))
end

@testitem "M7: two create_model calls give independent models" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        create_model, get_context, get_storage, get_or_create!, has_variable, num_variables, num_factors, num_edges, get_variables

    @model function m7_model(a)
        x ~ Normal(a, 1)
        y ~ Normal(x, 1)
    end

    generator = m7_model(a = 0.0)
    model1 = create_model(generator)
    model2 = create_model(generator)

    @test model1 !== model2
    @test get_context(model1) !== get_context(model2)
    @test get_storage(model1) !== get_storage(model2)
    @test (num_variables(model1), num_factors(model1), num_edges(model1)) == (num_variables(model2), num_factors(model2), num_edges(model2))

    counts2 = (num_variables(model2), num_factors(model2), num_edges(model2))
    variables2 = collect(get_variables(model2))
    get_or_create!(model1, get_context(model1), :extra, nothing)
    @test has_variable(get_context(model1), :extra)
    @test !has_variable(get_context(model2), :extra)
    @test (num_variables(model2), num_factors(model2), num_edges(model2)) == counts2
    @test collect(get_variables(model2)) == variables2
    @test num_variables(model1) == counts2[1] + 1
end

@testitem "T4: make_node! for an atomic node with known interfaces is inferred" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: get_context, get_or_create!, make_node!, EmptyFactorNodeCreationOptions, FactorNodeLabel, VariableNodeLabel

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    x = get_or_create!(model, ctx, :x, nothing)
    μ = get_or_create!(model, ctx, :μ, nothing)

    node, out = @inferred make_node!(model, ctx, EmptyFactorNodeCreationOptions, Normal, x, (μ = μ, σ = 1.0))
    @test node isa FactorNodeLabel
    @test out === x

    # A deterministic atomic node with variables on the right side
    y = get_or_create!(model, ctx, :y, nothing)
    node, out = @inferred make_node!(model, ctx, EmptyFactorNodeCreationOptions, +, y, (x, μ))
    @test node isa FactorNodeLabel
    @test out === y
end
