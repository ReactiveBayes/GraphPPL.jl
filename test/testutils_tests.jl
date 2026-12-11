# Tests for the test strategy in `testutils_testsetup.jl`

@testitem "test strategy: NodeType" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: get_node_type, Composite, Atomic

    model = TestUtils.create_test_model()

    @test get_node_type(model, Composite) == Atomic()
    @test get_node_type(model, Atomic) == Atomic()
    @test get_node_type(model, abs) == Atomic()
    @test get_node_type(model, Normal) == Atomic()
    @test get_node_type(model, TestUtils.NormalMeanVariance) == Atomic()
    @test get_node_type(model, TestUtils.NormalMeanPrecision) == Atomic()

    # Could test all here 
    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        @test get_node_type(model, model_fn) == Composite()
    end
end

@testitem "test strategy: NodeBehaviour" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: get_node_behaviour, Deterministic, Stochastic

    model = TestUtils.create_test_model()

    @test get_node_behaviour(model, () -> 1) == Deterministic()
    @test get_node_behaviour(model, Matrix) == Deterministic()
    @test get_node_behaviour(model, abs) == Deterministic()
    @test get_node_behaviour(model, Normal) == Stochastic()
    @test get_node_behaviour(model, TestUtils.NormalMeanVariance) == Stochastic()
    @test get_node_behaviour(model, TestUtils.NormalMeanPrecision) == Stochastic()

    # Could test all here 
    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        @test get_node_behaviour(model, model_fn) == Stochastic()
    end
end

@testitem "interface_alias" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: get_interface_aliases, StaticInterfaces

    model = TestUtils.create_test_model()

    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :τ)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :precision)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :precision)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :τ)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :precision)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :τ)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :p)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :p)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :p)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :prec)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :prec)))) === StaticInterfaces((:out, :μ, :τ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :prec)))) === StaticInterfaces((:out, :μ, :τ))

    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :τ)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :precision)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :τ)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :precision)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :precision)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :τ)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :p)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :p)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :p)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :prec)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :m, :prec)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :prec)))) === 0

    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :σ)))) === StaticInterfaces((:out, :μ, :σ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :variance)))) === StaticInterfaces((:out, :μ, :σ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :variance)))) === StaticInterfaces((:out, :μ, :σ))
    @test @inferred(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :σ)))) === StaticInterfaces((:out, :μ, :σ))

    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :σ)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :variance)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :mean, :σ)))) === 0
    @test @allocated(get_interface_aliases(model, Normal, StaticInterfaces((:out, :μ, :variance)))) === 0
end

@testitem "get_factor_alias" setup = [TestUtils] begin
    import GraphPPL: get_factor_alias, StaticInterfaces

    function abc end
    function xyz end

    GraphPPL.get_factor_alias(::TestUtils.TestGraphPPLStrategy, ::typeof(abc), ::StaticInterfaces{(:a, :b)}) = abc
    GraphPPL.get_factor_alias(::TestUtils.TestGraphPPLStrategy, ::typeof(abc), ::StaticInterfaces{(:x, :y)}) = xyz

    GraphPPL.get_factor_alias(::TestUtils.TestGraphPPLStrategy, ::typeof(xyz), ::StaticInterfaces{(:a, :b)}) = abc
    GraphPPL.get_factor_alias(::TestUtils.TestGraphPPLStrategy, ::typeof(xyz), ::StaticInterfaces{(:x, :y)}) = xyz

    model = TestUtils.create_test_model()

    @test get_factor_alias(model, abc, StaticInterfaces((:a, :b))) === abc
    @test get_factor_alias(model, abc, StaticInterfaces((:x, :y))) === xyz

    @test get_factor_alias(model, xyz, StaticInterfaces((:a, :b))) === abc
    @test get_factor_alias(model, xyz, StaticInterfaces((:x, :y))) === xyz
end

@testitem "get_default_parametrization" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: get_default_parametrization, Composite, Atomic

    model = TestUtils.create_test_model()

    # Test 1: Add default arguments to Normal call
    @test get_default_parametrization(model, Atomic(), Normal, (0, 1)) == (μ = 0, σ = 1)

    # Test 2: Add :in to function call that has default behaviour 
    @test get_default_parametrization(model, Atomic(), +, (1, 2)) == (in = (1, 2),)

    # Test 3: Add :in to function call that has default behaviour with nested interfaces
    @test get_default_parametrization(model, Atomic(), +, ([1, 1], 2)) == (in = ([1, 1], 2),)

    @test_throws ErrorException get_default_parametrization(model, Composite(), TestUtils.gcv, (1, 2))
end

@testitem "getindex for StaticInterfaces" setup = [TestUtils] begin
    import GraphPPL: StaticInterfaces

    interfaces = (:a, :b, :c)
    sinterfaces = StaticInterfaces(interfaces)

    for (i, interface) in enumerate(interfaces)
        @test sinterfaces[i] === interface
    end
end

@testitem "missing_interfaces" setup = [TestUtils] begin
    using Static
    import GraphPPL: missing_interfaces, get_interfaces

    model = TestUtils.create_test_model()

    function abc end

    GraphPPL.get_interfaces(::TestUtils.TestGraphPPLStrategy, ::typeof(abc), ::StaticInt{3}) = GraphPPL.StaticInterfaces((:in1, :in2, :out))

    @test missing_interfaces(model, abc, static(3), (in1 = :x, in2 = :y)) == GraphPPL.StaticInterfaces((:out,))
    @test missing_interfaces(model, abc, static(3), (out = :y,)) == GraphPPL.StaticInterfaces((:in1, :in2))
    @test missing_interfaces(model, abc, static(3), NamedTuple()) == GraphPPL.StaticInterfaces((:in1, :in2, :out))

    function xyz end

    GraphPPL.get_interfaces(::TestUtils.TestGraphPPLStrategy, ::typeof(xyz), ::StaticInt{0}) = GraphPPL.StaticInterfaces(())
    @test missing_interfaces(model, xyz, static(0), (in1 = :x, in2 = :y)) == GraphPPL.StaticInterfaces(())

    function foo end

    GraphPPL.get_interfaces(::TestUtils.TestGraphPPLStrategy, ::typeof(foo), ::StaticInt{2}) = GraphPPL.StaticInterfaces((:a, :b))
    @test missing_interfaces(model, foo, static(2), (a = 1, b = 2)) == GraphPPL.StaticInterfaces(())

    function bar end
    GraphPPL.get_interfaces(::TestUtils.TestGraphPPLStrategy, ::typeof(bar), ::StaticInt{2}) = GraphPPL.StaticInterfaces((:in1, :in2, :out))
    @test missing_interfaces(model, bar, static(2), (in1 = 1, in2 = 2, out = 3, test = 4)) == GraphPPL.StaticInterfaces(())
end

@testitem "sort_interfaces" setup = [TestUtils] begin
    import GraphPPL: sort_interfaces

    model = TestUtils.create_test_model()

    # Test 1: Test that sort_interfaces sorts the interfaces in the correct order
    @test sort_interfaces(model, TestUtils.NormalMeanVariance, (μ = 1, σ = 1, out = 1)) == (out = 1, μ = 1, σ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanVariance, (out = 1, μ = 1, σ = 1)) == (out = 1, μ = 1, σ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanVariance, (σ = 1, out = 1, μ = 1)) == (out = 1, μ = 1, σ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanVariance, (σ = 1, μ = 1, out = 1)) == (out = 1, μ = 1, σ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanPrecision, (μ = 1, τ = 1, out = 1)) == (out = 1, μ = 1, τ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanPrecision, (out = 1, μ = 1, τ = 1)) == (out = 1, μ = 1, τ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanPrecision, (τ = 1, out = 1, μ = 1)) == (out = 1, μ = 1, τ = 1)
    @test sort_interfaces(model, TestUtils.NormalMeanPrecision, (τ = 1, μ = 1, out = 1)) == (out = 1, μ = 1, τ = 1)

    @test_throws ErrorException sort_interfaces(model, TestUtils.NormalMeanVariance, (σ = 1, μ = 1, τ = 1))
end

@testitem "prepare_interfaces" setup = [TestUtils] begin
    import GraphPPL: prepare_interfaces

    model = TestUtils.create_test_model()

    @test prepare_interfaces(model, TestUtils.anonymous_in_loop, 1, (y = 1,)) == (x = 1, y = 1)
    @test prepare_interfaces(model, TestUtils.anonymous_in_loop, 1, (x = 1,)) == (y = 1, x = 1)

    @test prepare_interfaces(model, TestUtils.type_arguments, 1, (x = 1,)) == (n = 1, x = 1)
    @test prepare_interfaces(model, TestUtils.type_arguments, 1, (n = 1,)) == (x = 1, n = 1)
end
