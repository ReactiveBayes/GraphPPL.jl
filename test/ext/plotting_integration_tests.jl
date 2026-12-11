@testitem "Model visualization with GraphPlot: gplot writes a PNG file" setup = [TestUtils] begin
    using GraphPPL, Distributions, GraphPlot, Cairo
    import GraphPPL: create_model, get_context, get_variable, num_variables, num_factors, num_edges

    TestUtils.@model function plotting_small_model()
        x ~ Normal(0, 1)
        z[1] ~ Normal(x, 1)
        y ~ Normal(z[1], 1)
    end

    model = create_model(plotting_small_model())

    mktempdir() do dir
        file = joinpath(dir, "model.png")
        gplot(model; file_name = file)
        @test isfile(file) && filesize(file) > 0

        # The nodes around a variable, to a depth
        x = get_variable(get_context(model), :x)
        file2 = joinpath(dir, "around.png")
        gplot(model, x; depth = 2, file_name = file2)
        @test isfile(file2) && filesize(file2) > 0
    end

    # The graph of the extension has one vertex for each node and one edge for each edge of the model
    ext = Base.get_extension(GraphPPL, :GraphPPLPlottingExt)
    nodes = Union{GraphPPL.VariableNodeLabel, GraphPPL.FactorNodeLabel}[
        collect(GraphPPL.get_variables(model))
        collect(GraphPPL.get_factors(model))
    ]
    g, names = ext.simple_graph(model, nodes)
    @test GraphPPL.Graphs.nv(g) == num_variables(model) + num_factors(model)
    @test GraphPPL.Graphs.ne(g) == num_edges(model)
    @test length(names) == GraphPPL.Graphs.nv(g)
end
