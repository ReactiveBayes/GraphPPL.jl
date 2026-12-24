@testitem "NodeTagPlugin: model with the plugin" setup = [TestUtils] begin
    using Distributions

    import GraphPPL:
        NodeTagPlugin,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        PluginsCollection,
        add_atomic_factor_node!,
        create_model,
        get_context,
        has_extra,
        get_extra,
        by_node_tag

    using GraphPPL, MacroTools, Static, Distributions

    model = create_test_model(plugins = PluginsCollection(NodeTagPlugin()))
    ctx = get_context(model)

    @testset begin
        label1, nodedata1 = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(tag = 1), Normal)
        label2, nodedata2 = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(tag = "2"), Normal)
        label3, nodedata3 = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(tag = :tag3), Normal)
        label4, nodedata4 = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(), Normal)
        label5, nodedata5 = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(tag = 4), Normal)
        label6, nodedata6 = add_atomic_factor_node!(model, ctx, FactorNodeCreationOptions(tag = 4), Normal)

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 6
        # Not all have the `tag` label associated with them
        @test !all(n -> has_extra(GraphPPL.get_factor_data(model, n), :tag), collect(GraphPPL.filter_factors(as_node(Normal), model)))
        # But at least some should have the `tag` label associated with it
        @test any(n -> has_extra(GraphPPL.get_factor_data(model, n), :tag), collect(GraphPPL.filter_factors(as_node(Normal), model)))

        # tag = 1
        @test length(collect(GraphPPL.filter_nodes(by_node_tag(1), model))) === 1
        @test GraphPPL.get_factor_data(model, first(collect(GraphPPL.filter_nodes(by_node_tag(1), model)))) === nodedata1

        # tag = "2"
        @test length(collect(GraphPPL.filter_nodes(by_node_tag("2"), model))) === 1
        @test GraphPPL.get_factor_data(model, first(collect(GraphPPL.filter_nodes(by_node_tag("2"), model)))) === nodedata2

        # tag = :tag3
        @test length(collect(GraphPPL.filter_nodes(by_node_tag(:tag3), model))) === 1
        @test GraphPPL.get_factor_data(model, first(collect(GraphPPL.filter_nodes(by_node_tag(:tag3), model)))) === nodedata3

        # tag = 4
        @test length(collect(GraphPPL.filter_nodes(by_node_tag(4), model))) === 2
        @test GraphPPL.get_factor_data(model, collect(GraphPPL.filter_nodes(by_node_tag(4), model))[1]) === nodedata5
        @test GraphPPL.get_factor_data(model, collect(GraphPPL.filter_nodes(by_node_tag(4), model))[2]) === nodedata6
    end
end
