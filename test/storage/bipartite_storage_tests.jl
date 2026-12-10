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
