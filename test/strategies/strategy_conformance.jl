# Conformance test for the strategy contract.
# Specification: architecture/05-building-blocks/strategy.md
# Each test set is named after the invariant (ST1 ... ST10) that it checks.
#
# Usage, in a test item (also in the tests of another package):
#     include(joinpath(pkgdir(GraphPPL), "test", "strategies", "strategy_conformance.jl"))
#     test_strategy_conformance(MyStrategy(), [(sum, (1, 2)), (MyNode, (1, 2, 3))])
#
# `samples` is a collection of `(fform, rhs)`: a functional form of an atomic node of the strategy and a tuple of
# positional right-hand side arguments for it.

using Test
import GraphPPL:
    AbstractStrategy,
    GraphPPLInterfaceNotImplemented,
    Atomic,
    Composite,
    Stochastic,
    Deterministic,
    StaticInterfaces,
    StaticInterfaceAliases,
    get_aliases,
    get_factor_alias,
    get_interfaces,
    get_interface_aliases,
    get_default_parametrization,
    get_node_type,
    get_node_behaviour,
    get_pretty_name,
    instantiate,
    model_macro_interior_pipelines,
    apply_pipeline
import Static: static

function test_strategy_conformance(strategy, samples)
    S = typeof(strategy)

    return @testset "strategy conformance: $(S)" begin
        @testset "ST1: subtype" begin
            @test strategy isa AbstractStrategy
        end

        @testset "ST2: complete" begin
            for (fform, rhs) in samples
                n = static(length(rhs) + 1)
                for call in (
                        () -> get_aliases(strategy, fform),
                        () -> get_interfaces(strategy, fform, n),
                        () -> get_interface_aliases(strategy, fform),
                        () -> get_node_type(strategy, fform),
                        () -> get_node_behaviour(strategy, fform),
                        () -> get_factor_alias(strategy, fform, get_interfaces(strategy, fform, n)),
                        () -> get_default_parametrization(strategy, get_node_type(strategy, fform), fform, rhs),
                    )
                    @test try
                        call()
                        true
                    catch e
                        !(e isa GraphPPLInterfaceNotImplemented)
                    end
                end
            end
            @test try
                model_macro_interior_pipelines(strategy)
                true
            catch e
                !(e isa GraphPPLInterfaceNotImplemented)
            end
        end

        @testset "ST3: instance" begin
            @test instantiate(S) isa S
        end

        @testset "ST4: traits" begin
            for (fform, _) in samples
                @test get_node_type(strategy, fform) in (Atomic(), Composite())
                @test get_node_behaviour(strategy, fform) in (Stochastic(), Deterministic())
            end
        end

        @testset "ST5: static interfaces" begin
            for (fform, rhs) in samples
                @test get_interfaces(strategy, fform, static(length(rhs) + 1)) isa StaticInterfaces
                @test get_interface_aliases(strategy, fform) isa StaticInterfaceAliases
            end
        end

        @testset "ST6: parametrization agrees with the interfaces" begin
            for (fform, rhs) in samples
                get_node_type(strategy, fform) === Atomic() || continue
                interfaces = get_interfaces(strategy, fform, static(length(rhs) + 1))
                names = Tuple(typeof(interfaces).parameters[1])
                for key in keys(get_default_parametrization(strategy, Atomic(), fform, rhs))
                    @test key in names
                end
            end
        end

        @testset "ST7: aliases include the form" begin
            for (fform, _) in samples
                @test fform in get_aliases(strategy, fform)
            end
        end

        @testset "ST8: passes" begin
            passes = model_macro_interior_pipelines(strategy)
            @test all(pass -> pass isa Function, passes)
            # Each pass takes an expression and returns an expression (through `apply_pipeline`, as `@model` does)
            expr = quote
                x ~ Normal(0, 1)
            end
            for pass in passes
                expr = apply_pipeline(expr, pass)
                @test expr isa Union{Expr, Symbol}
            end
        end

        @testset "ST9: pretty name" begin
            for (fform, _) in samples
                @test get_pretty_name(strategy, fform) isa String
            end
        end

        @testset "ST10: type stability" begin
            for (fform, _) in samples
                @test isconcretetype(typeof(@inferred(get_node_type(strategy, fform))))
                @test isconcretetype(typeof(@inferred(get_node_behaviour(strategy, fform))))
            end
        end
    end
end
