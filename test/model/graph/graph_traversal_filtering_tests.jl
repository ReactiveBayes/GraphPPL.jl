# main: test/graph_engine_tests.jl, with the reads of decision 0013.
# 4.9 had `factor_nodes(model) do label, nodedata ... end`. 5.0 has no callback form (decision 0013):
# the "with lambda function" items check the same thing with a loop over the labels and the data.

@testitem "get_factors" setup = [TestUtils] begin
    import GraphPPL: create_model, get_factors, get_variables, get_factor_data, FactorNodeLabel, FactorNodeData

    for modelfn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(modelfn())
        fnodes = collect(get_factors(model))
        for node in fnodes
            @test node isa FactorNodeLabel
            @test get_factor_data(model, node) isa FactorNodeData
        end
        # 4.9: each label of the model that is a factor is in `factor_nodes(model)`
        @test length(fnodes) == GraphPPL.num_factors(model)
        @test allunique(fnodes)
        @test isempty(intersect(fnodes, collect(get_variables(model))))
    end
end

@testitem "get_factors with lambda function" setup = [TestUtils] begin
    import GraphPPL: create_model, get_factors, get_factor_data, FactorNodeData

    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(model_fn())
        fnodes = collect(get_factors(model))
        for label in get_factors(model)
            nodedata = get_factor_data(model, label)
            @test nodedata isa FactorNodeData
            @test get_factor_data(model, label) === nodedata
            @test label ∈ fnodes

            clength = length(fnodes)
            filter!(n -> n !== label, fnodes)
            @test length(fnodes) === clength - 1 # Only one should be removed
        end
        @test length(fnodes) === 0 # all should be processed
    end
end

@testitem "get_variables" setup = [TestUtils] begin
    import GraphPPL: create_model, get_variables, get_factors, get_variable_data, VariableNodeLabel, VariableNodeData

    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(model_fn())
        vnodes = collect(get_variables(model))
        for node in vnodes
            @test node isa VariableNodeLabel
            @test get_variable_data(model, node) isa VariableNodeData
        end
        @test length(vnodes) == GraphPPL.num_variables(model)
        @test allunique(vnodes)
    end
end

@testitem "get_variables with lambda function" setup = [TestUtils] begin
    import GraphPPL: create_model, get_variables, get_variable_data, VariableNodeData

    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(model_fn())
        vnodes = collect(get_variables(model))
        for label in get_variables(model)
            nodedata = get_variable_data(model, label)
            @test nodedata isa VariableNodeData
            @test get_variable_data(model, label) === nodedata
            @test label ∈ vnodes

            clength = length(vnodes)
            filter!(n -> n !== label, vnodes)
            @test length(vnodes) === clength - 1 # Only one should be removed
        end
        @test length(vnodes) === 0 # all should be processed
    end
end

@testitem "get_variables with anonymous variables" setup = [TestUtils] begin
    # The idea here is that the `get_variables` must return ALL anonymous variables as well
    using Distributions
    import GraphPPL: create_model, get_variables, is_anonymous, get_variable_data

    TestUtils.@model function simple_submodel_with_2_anonymous_for_variable_nodes(z, x, y)
        # Creates two anonymous variables here
        z ~ Normal(x + 1, y - 1)
    end

    TestUtils.@model function simple_submodel_with_3_anonymous_for_variable_nodes(z, x, y)
        # Creates three anonymous variables here
        z ~ Normal(x + 1, y - 1 + 1)
    end

    TestUtils.@model function simple_model_for_variable_nodes(submodel)
        xref ~ Normal(0, 1)
        y ~ Gamma(1, 1)
        zref ~ submodel(x = xref, y = y)
    end

    @testset let submodel = simple_submodel_with_2_anonymous_for_variable_nodes
        model = create_model(simple_model_for_variable_nodes(submodel = submodel))
        @test length(collect(get_variables(model))) === 11
        @test length(collect(filter(v -> is_anonymous(get_variable_data(model, v)), collect(get_variables(model))))) === 2
    end

    @testset let submodel = simple_submodel_with_3_anonymous_for_variable_nodes
        model = create_model(simple_model_for_variable_nodes(submodel = submodel))
        @test length(collect(get_variables(model))) === 13 # +1 for new anonymous +1 for new constant
        @test length(collect(filter(v -> is_anonymous(get_variable_data(model, v)), collect(get_variables(model))))) === 3
    end
end

@testitem "filter(::Predicate, ::Model)" setup = [TestUtils] begin
    import GraphPPL: create_model, as_node, as_context, as_variable
    using Distributions

    model = create_model(TestUtils.simple_model())
    result = collect(GraphPPL.filter_nodes(as_node(Normal) | as_variable(:x), model))
    @test length(result) == 3

    model = create_model(TestUtils.outer())
    result = collect(GraphPPL.filter_factors(as_node(Gamma) & as_context(TestUtils.inner_inner), model))
    @test length(result) == 0

    result = collect(GraphPPL.filter_nodes(as_node(Gamma) | as_context(TestUtils.inner_inner), model))
    @test length(result) == 6

    result = collect(GraphPPL.filter_factors(as_node(Normal) & as_context(TestUtils.inner_inner; children = true), model))
    @test length(result) == 1
end

@testitem "filter(::FactorNodePredicate, ::Model)" setup = [TestUtils] begin
    import GraphPPL: create_model, as_node, get_context
    using Distributions

    model = create_model(TestUtils.simple_model())
    context = get_context(model)
    result = GraphPPL.filter_factors(as_node(Normal), model)
    node(f, i) = GraphPPL.get_factor_node(context, f, i)
    @test collect(result) == [node(TestUtils.NormalMeanVariance, 1), node(TestUtils.NormalMeanVariance, 2)]
    result = GraphPPL.filter_factors(as_node(), model)
    @test collect(result) == [node(TestUtils.NormalMeanVariance, 1), node(TestUtils.GammaShapeScale, 1), node(TestUtils.NormalMeanVariance, 2)]
end

@testitem "filter(::VariableNodePredicate, ::Model)" setup = [TestUtils] begin
    import GraphPPL: create_model, as_variable, get_context, get_variables, get_variable

    model = create_model(TestUtils.simple_model())
    context = get_context(model)
    result = GraphPPL.filter_variables(as_variable(:x), model)
    @test collect(result) == [get_variable(context, :x)]
    result = GraphPPL.filter_variables(as_variable(), model)
    @test collect(result) == collect(get_variables(model))
end

@testitem "filter(::SubmodelPredicate, Model)" setup = [TestUtils] begin
    import GraphPPL: create_model, as_context

    model = create_model(TestUtils.outer())

    result = GraphPPL.filter_nodes(as_context(TestUtils.inner), model)
    @test length(collect(result)) == 0

    result = GraphPPL.filter_nodes(as_context(TestUtils.inner; children = true), model)
    @test length(collect(result)) == 1

    result = GraphPPL.filter_nodes(as_context(TestUtils.inner_inner), model)
    @test length(collect(result)) == 1

    result = GraphPPL.filter_nodes(as_context(TestUtils.outer; children = true), model)
    @test length(collect(result)) == 22
end