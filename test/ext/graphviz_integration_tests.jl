@testitem "Model visualizations with GraphViz: generate DOT and save to file" setup = [TestUtils] begin
    using GraphPPL, Distributions, GraphViz

    # test params for layout and strategy combinations
    layouts = ["dot", "neato"]
    strategies = [:bfs, :simple]

    test_imgs_path = joinpath(@__DIR__, "graphviz_test_imgs") #gitignored
    if !isdir(test_imgs_path)
        mkdir(test_imgs_path)
    end

    # for all models in the models zoo
    for model in TestUtils.ModelsInTheZooWithoutArguments
        # for each combination of layout and strategy
        for gv_layout in layouts
            for gv_strategy in strategies
                model_name = string(model)
                test_imgs_name = string(model_name, "_", gv_strategy, "_", gv_layout, ".svg")
                save_to_path = joinpath(test_imgs_path, test_imgs_name)

                # Create an instance of the model
                model_to_draw = GraphPPL.create_model(model())

                # Generate the DOT code and save the image to the specified file for later analysis
                GraphViz.load(model_to_draw, layout = gv_layout, strategy = gv_strategy, save_to = save_to_path)

                # Check if the file was created
                mktemp() do path, io
                    GraphViz.load(model_to_draw, layout = gv_layout, strategy = gv_strategy, save_to = path)
                    @test isfile(path)
                end
            end
        end
    end
end

@testitem "Model visualizations with GraphViz: the DOT string has each node and each edge" setup = [TestUtils] begin
    using GraphPPL, Distributions, GraphViz

    TestUtils.@model function graphviz_small_model(y)
        x ~ Normal(0, 1)
        z[1] ~ Normal(x, 1)
        y ~ Normal(z[1], 1)
    end

    model = GraphPPL.create_model(graphviz_small_model()) do model, ctx
        return (; y = GraphPPL.data_label(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data), :y, 1.0))
    end

    for strategy in (:simple, :bfs)
        dot = GraphViz.load(model, strategy = strategy).dot_string
        lines = split(dot, '\n')
        # one line for each node, one line for each edge
        @test count(l -> occursin("shape=square", l), lines) == GraphPPL.num_factors(model)
        @test count(l -> occursin("shape=circle", l), lines) == GraphPPL.num_variables(model)
        @test count(l -> occursin(" -- ", l), lines) == GraphPPL.num_edges(model)
        # factor labels without the module prefix, indexed variables with a subscript, constants with their value
        # the test strategy maps `Normal` to `NormalMeanVariance`, which has a one-argument `get_pretty_name` method
        @test occursin("label=\"𝓝(μ, σ^2)\"", dot)
        @test occursin("<z<SUB><FONT POINT-SIZE=\"6\">1</FONT></SUB>>", dot)
        @test occursin("label=\"x\"", dot)
        @test occursin("label=\"0\"", dot)
    end

    @test_throws "Unknown traversal strategy" GraphViz.load(model, strategy = :unknown)
end

@testitem "Model visualizations with GraphViz: a strategy without `get_pretty_name`" begin
    using GraphPPL, Distributions, GraphViz
    import GraphPPL: AbstractStrategy, DefaultStrategy

    # A strategy as RxInfer's: it implements the required functions, but not the optional `get_pretty_name`.
    struct StrategyWithoutPrettyName <: AbstractStrategy end
    for f in (:get_node_behaviour, :get_node_type, :get_aliases, :get_interface_aliases)
        @eval GraphPPL.$f(::StrategyWithoutPrettyName, fform) = GraphPPL.$f(DefaultStrategy(), fform)
    end
    GraphPPL.get_interfaces(::StrategyWithoutPrettyName, fform, n) = GraphPPL.get_interfaces(DefaultStrategy(), fform, n)
    GraphPPL.get_factor_alias(::StrategyWithoutPrettyName, f, interfaces) = GraphPPL.get_factor_alias(DefaultStrategy(), f, interfaces)
    GraphPPL.get_default_parametrization(::StrategyWithoutPrettyName, nodetype, f, rhs) =
        GraphPPL.get_default_parametrization(DefaultStrategy(), nodetype, f, rhs)
    GraphPPL.instantiate(::Type{StrategyWithoutPrettyName}) = StrategyWithoutPrettyName()
    GraphPPL.model_macro_interior_pipelines(::StrategyWithoutPrettyName) = GraphPPL.model_macro_interior_pipelines(DefaultStrategy())

    macro strategy_model(spec)
        return esc(GraphPPL.model_macro_interior(StrategyWithoutPrettyName, spec))
    end

    @strategy_model function graphviz_strategy_model()
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
    end

    model = GraphPPL.create_model(graphviz_strategy_model())
    @test GraphPPL.get_strategy(model) isa StrategyWithoutPrettyName
    @test GraphPPL.get_pretty_name(model, Normal) == string(Normal)
    dot = GraphViz.load(model, strategy = :simple).dot_string
    @test occursin("label=\"Normal\"", dot)

    # A strategy can still give its own names.
    struct NamedStrategy <: AbstractStrategy end
    GraphPPL.get_pretty_name(::NamedStrategy, ::Type{Normal}) = "N"
    @test GraphPPL.get_pretty_name(NamedStrategy(), Normal) == "N"
    @test GraphPPL.get_pretty_name(NamedStrategy(), Gamma) == string(Gamma)
end
