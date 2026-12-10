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
        @test occursin("label=\"NormalMeanVariance\"", dot) # the test strategy maps `Normal` to `NormalMeanVariance`
        @test occursin("<z<SUB><FONT POINT-SIZE=\"6\">1</FONT></SUB>>", dot)
        @test occursin("label=\"x\"", dot)
        @test occursin("label=\"0\"", dot)
    end

    @test_throws "Unknown traversal strategy" GraphViz.load(model, strategy = :unknown)
end
