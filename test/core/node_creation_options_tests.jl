# main: test/graph_engine_tests.jl, item "NodeCreationOptions". In 5.0 there are two option types with the
# same methods (decision 0010, revised): the item runs for each type.

@testitem "NodeCreationOptions" begin
    import GraphPPL: VariableNodeCreationOptions, FactorNodeCreationOptions, with_options, without_options

    @testset for NodeCreationOptions in (VariableNodeCreationOptions, FactorNodeCreationOptions)
        @test NodeCreationOptions() == NodeCreationOptions()
        @test keys(NodeCreationOptions()) === ()
        @test NodeCreationOptions(arbitrary_option = 1) == NodeCreationOptions((; arbitrary_option = 1))

        @test haskey(NodeCreationOptions(arbitrary_option = 1), :arbitrary_option)
        @test NodeCreationOptions(arbitrary_option = 1)[:arbitrary_option] === 1

        @test @inferred(haskey(NodeCreationOptions(), :a)) === false
        @test @inferred(haskey(NodeCreationOptions(), :b)) === false
        @test @inferred(haskey(NodeCreationOptions(a = 1, b = 2), :b)) === true
        @test @inferred(haskey(NodeCreationOptions(a = 1, b = 2), :c)) === false
        @test @inferred(NodeCreationOptions(a = 1, b = 2)[:a]) === 1
        @test @inferred(NodeCreationOptions(a = 1, b = 2)[:b]) === 2

        @test_throws ErrorException NodeCreationOptions()[:a]
        @test_throws ErrorException NodeCreationOptions(a = 1, b = 2)[:c]

        @test @inferred(get(NodeCreationOptions(), :a, 2)) === 2
        @test @inferred(get(NodeCreationOptions(), :b, 3)) === 3
        @test @inferred(get(NodeCreationOptions(), :c, 4)) === 4
        @test @inferred(get(NodeCreationOptions(a = 1, b = 2), :a, 2)) === 1
        @test @inferred(get(NodeCreationOptions(a = 1, b = 2), :b, 3)) === 2
        @test @inferred(get(NodeCreationOptions(a = 1, b = 2), :c, 4)) === 4

        @test NodeCreationOptions(a = 1, b = 2)[(:a,)] === NodeCreationOptions(a = 1)
        @test NodeCreationOptions(a = 1, b = 2)[(:b,)] === NodeCreationOptions(b = 2)

        @test keys(NodeCreationOptions(a = 1, b = 2)) == (:a, :b)

        @test @inferred(with_options(NodeCreationOptions(), (a = 1,))) == NodeCreationOptions(a = 1)
        @test @inferred(with_options(NodeCreationOptions(b = 2), (a = 1,))) == NodeCreationOptions(b = 2, a = 1)

        @test @inferred(without_options(NodeCreationOptions(), Val((:a,)))) == NodeCreationOptions()
        @test @inferred(without_options(NodeCreationOptions(b = 1), Val((:a,)))) == NodeCreationOptions(b = 1)
        @test @inferred(without_options(NodeCreationOptions(a = 1), Val((:a,)))) == NodeCreationOptions()
        @test @inferred(without_options(NodeCreationOptions(a = 1, b = 2), Val((:c,)))) == NodeCreationOptions(a = 1, b = 2)
    end

    # A value that already has the type converts to itself (JLD2 needs this to save a model)
    for o in (VariableNodeCreationOptions(a = 1), FactorNodeCreationOptions(a = 1), GraphPPL.EmptyFactorNodeCreationOptions)
        @test convert(typeof(o).name.wrapper, o) === o
    end

    # The two types are different: a variable option is not a factor option
    @test VariableNodeCreationOptions(a = 1) != FactorNodeCreationOptions(a = 1)
end
