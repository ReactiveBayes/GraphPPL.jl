@testsetup module TestUtils
    using GraphPPL
    using MacroTools
    using Static
    using Distributions

    export @test_expression_generating

    macro test_expression_generating(lhs, rhs)
        test_expr_gen = gensym(:text_expr_gen)
        return esc(
            quote
                $test_expr_gen = (prettify($lhs) == prettify($rhs))
                if !$test_expr_gen
                    println("Expressions do not match: ")
                    println("lhs: ", prettify($lhs))
                    println("rhs: ", prettify($rhs))
                end
                @test (prettify($lhs) == prettify($rhs))
            end
        )
    end

    export @test_expression_generating_broken

    macro test_expression_generating_broken(lhs, rhs)
        return esc(:(@test_broken (prettify($lhs) == prettify($rhs))))
    end

    # We use a custom strategy for testing purposes, instead of using the `DefaultStrategy`
    # The `TestGraphPPLStrategy` is a simple strategy that specifies how to handle objects from `Distributions.jl`
    # It does use the default pipeline collection for the `@model` macro
    struct TestGraphPPLStrategy <: GraphPPL.AbstractStrategy end

    GraphPPL.model_macro_interior_pipelines(::TestGraphPPLStrategy) = GraphPPL.model_macro_interior_pipelines(GraphPPL.DefaultStrategy())

    # The `TestGraphPPLStrategy` redirects some of the methods to the `DefaultStrategy`
    # (not all though, `TestGraphPPLStrategy` implements some of them for the custom structures defined also below)
    # The `DefaultStrategy` has extension rules for `Distributions.jl` types for example
    GraphPPL.get_node_behaviour(::TestGraphPPLStrategy, fform) = GraphPPL.get_node_behaviour(GraphPPL.DefaultStrategy(), fform)
    GraphPPL.get_node_type(::TestGraphPPLStrategy, fform) = GraphPPL.get_node_type(GraphPPL.DefaultStrategy(), fform)
    GraphPPL.get_aliases(::TestGraphPPLStrategy, fform) = GraphPPL.get_aliases(GraphPPL.DefaultStrategy(), fform)
    GraphPPL.get_interfaces(::TestGraphPPLStrategy, fform, n) = GraphPPL.get_interfaces(GraphPPL.DefaultStrategy(), fform, n)
    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, f, interfaces) = GraphPPL.get_factor_alias(GraphPPL.DefaultStrategy(), f, interfaces)
    GraphPPL.get_interface_aliases(::TestGraphPPLStrategy, f) = GraphPPL.get_interface_aliases(GraphPPL.DefaultStrategy(), f)
    GraphPPL.get_default_parametrization(::TestGraphPPLStrategy, nodetype, f, rhs) =
        GraphPPL.get_default_parametrization(GraphPPL.DefaultStrategy(), nodetype, f, rhs)
    GraphPPL.instantiate(::Type{TestGraphPPLStrategy}) = TestGraphPPLStrategy()

    # Check that we can alias the `+` into `sum` and `*` into `prod`
    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, ::typeof(+), interfaces) = sum
    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, ::typeof(*), interfaces) = prod

    export @model

    # This is a special `@model` macro that should be used in tests
    macro model(model_specification)
        return esc(GraphPPL.model_macro_interior(TestGraphPPLStrategy, model_specification))
    end

    export create_test_model, edge_names, factors_of, node_data, neighbors_of, OtherExtraPlugin

    # A plugin that declares the extra field `other`. The meta tests of 4.9 write `other` with a `NamedTuple` meta.
    struct OtherExtraPlugin <: GraphPPL.AbstractPlugin end
    GraphPPL.variable_fields(::Type{OtherExtraPlugin}) = @NamedTuple{other::Any}
    GraphPPL.factor_fields(::Type{OtherExtraPlugin}) = @NamedTuple{other::Any}

    # The factor neighbors of a variable, or of each variable in an array (the 4.9 `neighbors(model, labels)`)
    neighbors_of(model, label::GraphPPL.VariableNodeLabel) = collect(GraphPPL.factor_neighbors(model, label))
    neighbors_of(model, labels::AbstractArray) = collect(Iterators.flatten(map(l -> neighbors_of(model, l), labels)))

    # The node data of a label (the 4.9 `model[label]`)
    node_data(model, label::GraphPPL.VariableNodeLabel) = GraphPPL.get_variable_data(model, label)
    node_data(model, label::GraphPPL.FactorNodeLabel) = GraphPPL.get_factor_data(model, label)

    # The factor nodes of `fform` in a context, in the sequence of their indices (the branch `get_factor(context, fform)`)
    function factors_of(context, fform)
        ids = filter(id -> GraphPPL.factor_key(GraphPPL.get_functional_form(id)) == GraphPPL.factor_key(fform), collect(keys(GraphPPL.factor_nodes(context))))
        return [GraphPPL.get_factor_node(context, id) for id in sort(ids; by = GraphPPL.get_index)]
    end

    # The names of the edges of a factor, in the sequence of its interfaces (4.9: `get_name.(edges(model, factor))`)
    edge_names(model, factor) =
        [GraphPPL.get_name(GraphPPL.get_edge_data(model, v, factor)) for v in GraphPPL.variable_neighbors(model, factor)]

    function create_test_model(;
        plugins = GraphPPL.PluginsCollection(),
        strategy = TestGraphPPLStrategy(),
        storage = GraphPPL.BipartiteStorage,
        source = nothing
    )
        # A model without a source code, for tests that build the graph by hand
        return GraphPPL.Model(storage, strategy, plugins, source)
    end

    # Node zoo fo tests 

    export PointMass, ArbitraryNode, NormalMeanVariance, NormalMeanPrecision, GammaShapeRate, GammaShapeScale, Mixture

    struct PointMass end

    GraphPPL.get_pretty_name(::Type{PointMass}) = "δ"

    GraphPPL.get_node_behaviour(::TestGraphPPLStrategy, ::Type{PointMass}) = GraphPPL.Deterministic()

    struct ArbitraryNode end

    GraphPPL.get_pretty_name(::Type{ArbitraryNode}) = "ArbitraryNode"

    GraphPPL.get_node_behaviour(::TestGraphPPLStrategy, ::Type{ArbitraryNode}) = GraphPPL.Stochastic()

    struct NormalMeanVariance end

    GraphPPL.get_pretty_name(::Type{NormalMeanVariance}) = "𝓝(μ, σ^2)"

    GraphPPL.get_node_behaviour(::TestGraphPPLStrategy, ::Type{NormalMeanVariance}) = GraphPPL.Stochastic()

    struct NormalMeanPrecision end

    GraphPPL.get_pretty_name(::Type{NormalMeanPrecision}) = "𝓝(μ, σ^-2)"

    GraphPPL.get_node_behaviour(::TestGraphPPLStrategy, ::Type{NormalMeanPrecision}) = GraphPPL.Stochastic()

    GraphPPL.get_aliases(::TestGraphPPLStrategy, ::Type{Normal}) = (Normal, NormalMeanVariance, NormalMeanPrecision)

    GraphPPL.get_interfaces(::TestGraphPPLStrategy, ::Type{NormalMeanVariance}, ::StaticInt{3}) = GraphPPL.StaticInterfaces((:out, :μ, :σ))
    GraphPPL.get_interfaces(::TestGraphPPLStrategy, ::Type{NormalMeanPrecision}, ::StaticInt{3}) = GraphPPL.StaticInterfaces((:out, :μ, :τ))

    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, ::Type{Normal}, ::GraphPPL.StaticInterfaces{(:μ, :σ)}) = NormalMeanVariance
    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, ::Type{Normal}, ::GraphPPL.StaticInterfaces{(:μ, :τ)}) = NormalMeanPrecision

    GraphPPL.get_interface_aliases(::TestGraphPPLStrategy, ::Type{Normal}) = GraphPPL.StaticInterfaceAliases((
        (:mean, :μ),
        (:m, :μ),
        (:variance, :σ),
        (:var, :σ),
        (:v, :σ),
        (:τ⁻¹, :σ),
        (:precision, :τ),
        (:prec, :τ),
        (:p, :τ),
        (:w, :τ),
        (:σ⁻², :τ),
        (:γ, :τ)
    ))

    struct GammaShapeRate end
    struct GammaShapeScale end

    GraphPPL.get_aliases(::TestGraphPPLStrategy, ::Type{Gamma}) = (Gamma, GammaShapeRate, GammaShapeScale)

    GraphPPL.get_interfaces(::TestGraphPPLStrategy, ::Type{GammaShapeRate}, ::StaticInt{3}) = GraphPPL.StaticInterfaces((:out, :α, :β))
    GraphPPL.get_interfaces(::TestGraphPPLStrategy, ::Type{GammaShapeScale}, ::StaticInt{3}) = GraphPPL.StaticInterfaces((:out, :α, :θ))

    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, ::Type{Gamma}, ::GraphPPL.StaticInterfaces{(:α, :β)}) = GammaShapeRate
    GraphPPL.get_factor_alias(::TestGraphPPLStrategy, ::Type{Gamma}, ::GraphPPL.StaticInterfaces{(:α, :θ)}) = GammaShapeScale

    struct Mixture end

    GraphPPL.get_interfaces(::TestGraphPPLStrategy, ::Type{Mixture}, ::StaticInt{3}) = GraphPPL.StaticInterfaces((:out, :m, :τ))

    GraphPPL.get_node_behaviour(::TestGraphPPLStrategy, ::Type{Mixture}) = GraphPPL.Stochastic()

    # Model zoo for tests

    export simple_model,
        vector_model,
        tensor_model,
        anonymous_in_loop,
        node_with_only_anonymous,
        node_with_two_anonymous,
        type_arguments,
        node_with_ambiguous_anonymous,
        gcv,
        gcv_lm,
        hgf,
        prior,
        broadcastable,
        broadcaster,
        inner_inner,
        inner,
        outer,
        multidim_array,
        child_model,
        parent_model,
        model_with_default_constraints,
        contains_default_constraints,
        mixture,
        filled_matrix_model

    @model function simple_model()
        x ~ Normal(0, 1)
        y ~ Gamma(1, 1)
        z ~ Normal(x, y)
    end

    @model function vector_model()
        local x
        local y
        for i in 1:3
            x[i] ~ Normal(0, 1)
            y[i] ~ Gamma(1, 1)
            z[i] ~ Normal(x[i], y[i])
        end
    end

    @model function tensor_model()
        local x
        local y
        for i in 1:3
            x[i, i] ~ Normal(0, 1)
            y[i, i] ~ Gamma(1, 1)
            z[i, i] ~ Normal(x[i, i], y[i, i])
        end
    end

    @model function filled_matrix_model()
        local x
        local y
        for i in 1:3
            for j in 1:3
                y[i, j] ~ Gamma(1, 1)
                x[i, j] ~ Normal(0, y[i, j])
            end
        end
    end

    @model function anonymous_in_loop(x, y)
        x_0 ~ Normal(μ = 0, σ = 1.0)
        x_prev = x_0
        for i in 1:length(x)
            x[i] ~ Normal(μ = x_prev + 1, σ = 1.0)
            x_prev = x[i]
        end

        y ~ Normal(μ = x[end], σ = 1.0)
    end

    @model function node_with_only_anonymous()
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(0, 1)
        for i in 2:10
            y[i] ~ Normal(0, 1)
            x[i] ~ Normal(y[i - 1] + 1, 1)
        end
    end

    @model function node_with_two_anonymous()
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(0, 1)
        for i in 2:10
            y[i] ~ Normal(0, 1)
            x[i] ~ Normal(y[i - 1] + 1, y[i] + 1)
        end
    end

    @model function type_arguments(n, x)
        local y
        for i in 1:n
            y[i] ~ Normal(0, 1)
            x[i] ~ Normal(y[i], 1)
        end
    end

    @model function node_with_ambiguous_anonymous()
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(0, 1)
        for i in 2:10
            x[i] ~ Normal(x[i - 1], 1)
            y[i] ~ Normal(x[i] + y[i - 1], 1)
        end
    end

    @model function gcv(κ, ω, z, x, y)
        log_σ := κ * z + ω
        y ~ Normal(x, exp(log_σ))
    end

    @model function gcv_lm(y, x_prev, x_next, z, ω, κ)
        x_next ~ gcv(x = x_prev, z = z, ω = ω, κ = κ)
        y ~ Normal(x_next, 1)
    end

    @model function hgf(y)

        # Specify priors

        ξ ~ Gamma(1, 1)
        ω_1 ~ Normal(0, 1)
        ω_2 ~ Normal(0, 1)
        κ_1 ~ Normal(0, 1)
        κ_2 ~ Normal(0, 1)
        x_1[1] ~ Normal(0, 1)
        x_2[1] ~ Normal(0, 1)
        x_3[1] ~ Normal(0, 1)

        # Specify generative model

        for i in 2:(length(y) + 1)
            x_3[i] ~ Normal(μ = x_3[i - 1], τ = ξ)
            x_2[i] ~ gcv(x = x_2[i - 1], z = x_3[i], ω = ω_2, κ = κ_2)
            x_1[i] ~ gcv_lm(x_prev = x_1[i - 1], z = x_2[i], ω = ω_1, κ = κ_1, y = y[i - 1])
        end
    end

    @model function prior(a)
        a ~ Normal(0, 1)
    end

    @model function broadcastable(μ, σ, out)
        out ~ Normal(μ, σ)
    end

    @model function broadcaster()
        local μ
        local σ
        for i in 1:10
            μ[i] ~ Normal(0, 1)
            σ[i] ~ Gamma(1, 1)
        end
        z .~ broadcastable(μ = μ, σ = σ)
        out ~ Normal(z[10], 1)
    end

    @model function inner_inner(τ, y)
        y ~ Normal(τ[1], τ[2])
    end

    @model function inner(θ, α)
        α ~ inner_inner(τ = θ)
    end

    @model function outer()
        local w
        for i in 1:5
            w[i] ~ Gamma(1, 1)
        end
        y ~ inner(θ = w[2:3])
    end

    @model function multidim_array()
        local x
        for i in 1:3
            x[i, 1] ~ Normal(0, 1)
            for j in 2:3
                x[i, j] ~ Normal(x[i, j - 1], 1)
            end
        end
    end

    @model function child_model(in, out)
        σ ~ Gamma(1, 1)
        out ~ Normal(in, σ)
    end

    @model function parent_model()
        x[1] ~ Normal(0, 1)
        for i in 2:100
            x[i] ~ child_model(in = x[i - 1])
        end
    end

    @model function model_with_default_constraints(a, b, c, d)
        a := b + c
        d ~ Normal(a, 1)
    end

    @model function contains_default_constraints()
        a ~ Normal(0, 1)
        b ~ Normal(0, 1)
        c ~ Normal(0, 1)
        for i in 1:10
            d[i] ~ model_with_default_constraints(a = a, b = b, c = c)
        end
    end

    GraphPPL.default_constraints(::typeof(model_with_default_constraints)) = GraphPPL.@constraints(
        begin
            q(a, d) = q(a)q(d)
        end
    )

    @model function mixture()
        m1 ~ Normal(0, 1)
        m2 ~ Normal(0, 1)
        m3 ~ Normal(0, 1)
        m4 ~ Normal(0, 1)
        t1 ~ Normal(0, 1)
        t2 ~ Normal(0, 1)
        t3 ~ Normal(0, 1)
        t4 ~ Normal(0, 1)
        y ~ Mixture(m = [m1, m2, m3, m4], τ = [t1, t2, t3, t4])
    end

    @model function filled_matrix_model()
        local x
        local y
        for i in 1:3
            for j in 1:3
                y[i, j] ~ Gamma(1, 1)
                x[i, j] ~ Normal(0, y[i, j])
            end
        end
    end

    @model function coin_toss_model()
        θ ~ Beta(1, 2)
        for i in 1:5
            y[i] ~ Bernoulli(θ)
        end
    end

    const ModelsInTheZooWithoutArguments = [
        coin_toss_model,
        simple_model,
        vector_model,
        tensor_model,
        node_with_only_anonymous,
        node_with_two_anonymous,
        node_with_ambiguous_anonymous,
        outer,
        multidim_array,
        parent_model,
        contains_default_constraints,
        mixture,
        filled_matrix_model
    ]

    export ModelsInTheZooWithoutArguments

# Creates a model in which the arguments `data` are data, not constants
with_data(generator; data...) = GraphPPL.create_model(generator) do model, context
    options = GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindData, factorized = true)
    return NamedTuple{keys(data)}(map((name, value) -> GraphPPL.data_label(model, context, options, name, value), keys(data), values(values(data))))
end

end
