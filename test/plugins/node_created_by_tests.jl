@testitem "NodeCreatedByPlugin: model with the plugin" setup = [TestUtils] begin
    using Distributions

    import GraphPPL:
        NodeCreatedByPlugin,
        EmptyCreatedBy,
        CreatedBy,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        PluginsCollection,
        add_atomic_factor_node!,
        create_model,
        get_context,
        has_extra,
        get_extra

    using GraphPPL, MacroTools, Static, Distributions

    model = create_test_model(plugins = PluginsCollection(NodeCreatedByPlugin()))
    ctx = get_context(model)

    @testset begin
        label, nodedata = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(), Normal)

        @test has_extra(nodedata, :created_by)
        @test get_extra(nodedata, :created_by) === CreatedBy(EmptyCreatedBy)
    end

    @testset begin
        label, nodedata = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(created_by = :(x ~ Normal(0, 1))), Normal)

        @test has_extra(nodedata, :created_by)

        io = IOBuffer()

        show(io, get_extra(nodedata, :created_by))

        @test String(take!(io)) == "x ~ Normal(0, 1)"
    end

    @testset begin
        label, nodedata = add_atomic_factor_node!(
            model, ctx, FactorNodeCreationOptions(created_by = () -> :(x ~ Normal(0, 1))), Normal
        )

        @test has_extra(nodedata, :created_by)

        io = IOBuffer()

        show(io, get_extra(nodedata, :created_by))

        @test String(take!(io)) == "x ~ Normal(0, 1)"
    end
end

@testitem "NodeCreatedByPlugin: model without the plugin" setup = [TestUtils] begin
    using Distributions

    import GraphPPL:
        NodeCreatedByPlugin,
        EmptyCreatedBy,
        CreatedBy,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        PluginsCollection,
        add_atomic_factor_node!,
        create_model,
        get_context,
        has_extra,
        get_extra

    using GraphPPL, MacroTools, Static, Distributions

    model = create_test_model(plugins = PluginsCollection())
    ctx = get_context(model)

    @testset begin
        label, nodedata = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(), Normal)
        @test !has_extra(nodedata, :created_by)
    end

    @testset begin
        label, nodedata = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(created_by = :(x ~ Normal(0, 1))), Normal)
        @test !has_extra(nodedata, :created_by)
    end

    @testset begin
        label, nodedata = add_atomic_factor_node!(
            model, ctx, FactorNodeCreationOptions(created_by = () -> :(x ~ Normal(0, 1))), Normal
        )
        @test !has_extra(nodedata, :created_by)
    end
end

@testitem "Usage with the actual model" setup = [TestUtils] begin
    using Distributions

    import GraphPPL:
        create_model,
        with_plugins,
        get_context,
        add_toplevel_model!,
        get_factors,
        as_node,
        has_extra,
        PluginsCollection,
        NodeCreatedByPlugin,
        get_extra

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model()
        x ~ Normal(0, 1)
        y ~ Gamma(1, 1)
        z ~ Beta(x, y)
    end

    model = create_model(with_plugins(simple_model(), PluginsCollection(NodeCreatedByPlugin())))

    fnormal = map(label -> GraphPPL.get_factor_data(model, label), GraphPPL.filter_factors(as_node(Normal), model))
    fgamma = map(label -> GraphPPL.get_factor_data(model, label), GraphPPL.filter_factors(as_node(Gamma), model))
    fbeta = map(label -> GraphPPL.get_factor_data(model, label), GraphPPL.filter_factors(as_node(Beta), model))

    io = IOBuffer()

    @test length(fnormal) === 1
    @test has_extra(fnormal[1], :created_by)
    @test repr(get_extra(fnormal[1], :created_by)) == "x ~ Normal(0, 1)"

    @test length(fgamma) === 1
    @test has_extra(fgamma[1], :created_by)
    @test repr(get_extra(fgamma[1], :created_by)) == "y ~ Gamma(1, 1)"

    @test length(fbeta) === 1
    @test has_extra(fbeta[1], :created_by)
    @test repr(get_extra(fbeta[1], :created_by)) == "z ~ Beta(x, y)"
end
