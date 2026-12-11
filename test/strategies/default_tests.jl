@testitem "Instantiation" begin
    import GraphPPL: DefaultStrategy, instantiate

    @test instantiate(DefaultStrategy) == DefaultStrategy()
end

@testitem "default strategy: get_node_behaviour" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: DefaultStrategy, get_node_behaviour, Stochastic, Deterministic

    # The `DefaultStrategy` defines `Stochastic` behaviour for objects from the `Distributions` module
    @test get_node_behaviour(DefaultStrategy(), Normal) == Stochastic()
    @test get_node_behaviour(DefaultStrategy(), Gamma) == Stochastic()

    # By default all Julia functions are detereministic
    @test get_node_behaviour(DefaultStrategy(), sum) == Deterministic()
    @test get_node_behaviour(DefaultStrategy(), prod) == Deterministic()
    @test get_node_behaviour(DefaultStrategy(), (x) -> x + 1) == Deterministic()

    # Raw Julia types are also deterministic
    @test get_node_behaviour(DefaultStrategy(), Matrix) == Deterministic()
    @test get_node_behaviour(DefaultStrategy(), Vector) == Deterministic()
end

@testitem "default strategy: get_node_type" begin
    using Distributions
    import GraphPPL: DefaultStrategy, get_node_type, Atomic, Composite

    # The `DefaultStrategy` defines `Atomic` behaviour for objects from the `Distributions` module
    # but also for functions and types
    @test get_node_type(DefaultStrategy(), Normal) == Atomic()
    @test get_node_type(DefaultStrategy(), Gamma) == Atomic()
    @test get_node_type(DefaultStrategy(), Matrix) == Atomic()
    @test get_node_type(DefaultStrategy(), Vector) == Atomic()
end

@testitem "DefaultStrategy for submodels" begin
    import GraphPPL:
        @model,
        DefaultStrategy,
        get_node_behaviour,
        Stochastic,
        Deterministic,
        get_node_type,
        Atomic,
        Composite,
        get_interfaces,
        StaticInterfaces,
        get_interface_aliases,
        StaticInterfaceAliases

    @model function submodel(y, x, z)
        y ~ Normal(x, z)
    end

    @model function submodel(y, x, z, d)
        y ~ Normal(x, z + d)
    end

    @test get_node_type(DefaultStrategy(), submodel) == Composite()
    @test get_node_behaviour(DefaultStrategy(), submodel) == Stochastic()
    @test get_interfaces(DefaultStrategy(), submodel, GraphPPL.StaticInt(3)) == StaticInterfaces((:y, :x, :z))
    @test get_interfaces(DefaultStrategy(), submodel, GraphPPL.StaticInt(4)) == StaticInterfaces((:y, :x, :z, :d))
    @test get_interface_aliases(DefaultStrategy(), submodel) == StaticInterfaceAliases(())
end

@testitem "A strategy without methods throws GraphPPLInterfaceNotImplemented" begin
    import GraphPPL:
        AbstractStrategy,
        GraphPPLInterfaceNotImplemented,
        get_aliases,
        get_factor_alias,
        get_interfaces,
        get_interface_aliases,
        get_default_parametrization,
        get_node_type,
        get_node_behaviour,
        get_pretty_name,
        instantiate,
        Atomic

    struct EmptyStrategy <: AbstractStrategy end
    s = EmptyStrategy()

    @test_throws GraphPPLInterfaceNotImplemented get_aliases(s, sum)
    @test_throws GraphPPLInterfaceNotImplemented get_factor_alias(s, sum, (:in,))
    @test_throws GraphPPLInterfaceNotImplemented get_interfaces(s, sum, 1)
    @test_throws GraphPPLInterfaceNotImplemented get_interface_aliases(s, sum)
    @test_throws GraphPPLInterfaceNotImplemented get_default_parametrization(s, Atomic(), sum, (1,))
    @test_throws GraphPPLInterfaceNotImplemented get_node_type(s, sum)
    @test_throws GraphPPLInterfaceNotImplemented get_node_behaviour(s, sum)
    @test_throws GraphPPLInterfaceNotImplemented instantiate(EmptyStrategy)
    @test_throws GraphPPLInterfaceNotImplemented GraphPPL.model_macro_interior_pipelines(s)
    @test_throws "get_node_type" get_node_type(s, sum)

    # `get_pretty_name` is optional.
    @test get_pretty_name(s, sum) == "sum"
end

@testitem "Strategy conformance (ST1 to ST10): DefaultStrategy and the test strategy" setup = [TestUtils] begin
    using Distributions
    include(joinpath(pkgdir(GraphPPL), "test", "strategies", "strategy_conformance.jl"))

    samples = [(sum, (1, 2)), (+, (1, 2)), (Normal, (0, 1)), (Matrix, (1,))]
    test_strategy_conformance(GraphPPL.DefaultStrategy(), samples)
    test_strategy_conformance(TestUtils.TestGraphPPLStrategy(), samples)
end
