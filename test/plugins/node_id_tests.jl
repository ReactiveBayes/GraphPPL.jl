@testitem "NodeIdPlugin: model with the plugin" setup = [TestUtils] begin
    using Distributions

    import GraphPPL:
        NodeIdPlugin,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        PluginsCollection,
        add_atomic_factor_node!,
        create_model,
        get_context,
        has_extra,
        get_extra,
        with_plugins

    using GraphPPL, MacroTools, Static, Distributions
    @model function node_with_two_anonymous()
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(0, 1)
        for i in 2:10
            y[i] ~ Normal(0, 1)
            x[i] ~ Normal(y[i - 1] + 1, y[i] + 1)
        end
    end
    model = create_model(with_plugins(node_with_two_anonymous(), GraphPPL.PluginsCollection(NodeIdPlugin())))
    ctx = get_context(model)

    @testset begin
        nodes = collect(GraphPPL.filter_factors(as_node(), model))
        nodedata = map(node -> GraphPPL.get_factor_data(model, node), nodes)
        for node in nodedata
            @test has_extra(node, :id)
        end

        @test length(unique(get_extra.(nodedata, :id))) == length(nodedata)
    end
end
