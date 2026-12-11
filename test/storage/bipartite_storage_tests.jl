@testitem "BipartiteStorage conforms to the graph storage contract" begin
    import GraphPPL: BipartiteStorage
    include(joinpath(pkgdir(GraphPPL), "test", "storage", "graph_storage_conformance.jl"))
    test_graph_storage_conformance(BipartiteStorage)
end

@testitem "BipartiteStorage has concrete field types" begin
    import GraphPPL: BipartiteStorage, create_storage
    s = create_storage(BipartiteStorage, Int, Float64, Symbol)
    @test all(isconcretetype, fieldtypes(typeof(s)))
end

@testitem "A storage without methods throws GraphPPLInterfaceNotImplemented" begin
    import GraphPPL: AbstractGraphStorage, GraphPPLInterfaceNotImplemented, create_storage, add_variable!, num_edges

    struct IncompleteStorage <: AbstractGraphStorage{Int, Int, Int} end

    @test_throws GraphPPLInterfaceNotImplemented create_storage(IncompleteStorage, Int, Int, Int)
    @test_throws GraphPPLInterfaceNotImplemented add_variable!(IncompleteStorage(), 1)
    @test_throws GraphPPLInterfaceNotImplemented num_edges(IncompleteStorage())
end

@testitem "BipartiteStorage finds the edge data of a factor with many neighbors" begin
    import GraphPPL: BipartiteStorage, create_storage, add_variable!, add_factor!, add_edge!, has_edge, get_edge_data, variable_neighbors, factor_neighbors, num_edges

    s = create_storage(BipartiteStorage, Int, Symbol, Int)
    small = add_factor!(s, :small)
    big = add_factor!(s, :big)
    # Add the variables in a mixed order, so that the vertex IDs are not the positions
    vars = [add_variable!(s, i) for i in 1:100]
    order = vcat(100:-2:2, 1:2:99)
    for (k, i) in enumerate(order)
        @test add_edge!(s, vars[i], big, 1000 + k)
    end
    @test !add_edge!(s, vars[order[1]], big, 0)
    @test add_edge!(s, vars[1], small, 7)
    @test num_edges(s) == 101
    @test variable_neighbors(s, big) == vars[order]
    @test [get_edge_data(s, v, big) for v in variable_neighbors(s, big)] == 1000 .+ (1:100)
    @test get_edge_data(s, vars[1], small) == 7
    @test factor_neighbors(s, vars[1]) == [big, small]
    @test_throws KeyError get_edge_data(s, vars[2], small)
    @test !has_edge(s, vars[2], small)
end

@testitem "BipartiteStorage reads are read-only views" begin
    import GraphPPL: BipartiteStorage, create_storage, add_variable!, add_factor!, add_edge!, get_variables, get_factors, variable_neighbors, ReadOnlyVector

    s = create_storage(BipartiteStorage, Int, Int, Int)
    v = add_variable!(s, 1)
    w = add_variable!(s, 2)
    f = add_factor!(s, 1)
    g = add_factor!(s, 2)
    add_edge!(s, v, f, 1)
    add_edge!(s, w, f, 1)
    # Two elements each, so that `sort!(...; rev = true)` must write.
    for result in (get_variables(s), get_factors(s), variable_neighbors(s, f))
        @test result isa ReadOnlyVector
        @test_throws MethodError push!(result, first(result))
        @test_throws Exception empty!(result)
        @test_throws Exception sort!(result; rev = true)
    end
    # A view: a node added after the read is visible.
    variables = get_variables(s)
    add_variable!(s, 3)
    @test length(variables) == 3
end
