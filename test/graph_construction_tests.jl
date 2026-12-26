# This file contains tests for the model creation functionality of GraphPPL
# We don't use models from the `model_zoo.jl` file because they are subject to change
# These tests are meant to be stable and not change often

@testitem "Simple model 1" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        create_model,
        get_context,
        add_toplevel_model!,
        get_factors,
        get_variables,
        is_constant,
        get_variable_data,
        get_factor_data,
        as_node,
        as_variable,
        factor_neighbors

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_1()
        x ~ Normal(0, 1)
        y ~ Gamma(1, 1)
        z ~ Normal(x, y)
    end

    model = create_model(simple_model_1())

    flabels = collect(get_factors(model))
    vlabels = collect(get_variables(model))

    # Check factors
    @test length(flabels) === 3
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 2
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model))) === 1

    # Check variables
    @test length(vlabels) === 7
    @test length(collect(filter(label -> !is_constant(get_variable_data(model, label)), vlabels))) === 3
    @test length(collect(filter(label -> is_constant(get_variable_data(model, label)), vlabels))) === 4
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) === 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) === 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:z), model))) === 1

    @test length(factor_neighbors(model, first(collect(GraphPPL.filter_variables(as_variable(:x), model))))) === 2
    @test length(factor_neighbors(model, first(collect(GraphPPL.filter_variables(as_variable(:y), model))))) === 2
    @test length(factor_neighbors(model, first(collect(GraphPPL.filter_variables(as_variable(:z), model))))) === 1
end

@testitem "Simple model 2" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_context, get_or_create!, add_toplevel_model!, as_node, VariableNodeCreationOptions, FactorNodeCreationOptions

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_2(a, b, c)
        x ~ Gamma(α = b, θ = sqrt(c))
        a ~ Normal(μ = x, σ = 1)
    end

    model = create_model(simple_model_2()) do model, context
        a = get_or_create!(model, context, VariableNodeCreationOptions(kind = :data), :a, nothing)
        b = get_or_create!(model, context, VariableNodeCreationOptions(kind = :data), :b, nothing)
        c = 1.0
        return (a = a, b = b, c = c)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model))) === 1
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
    @test length(collect(GraphPPL.filter_factors(as_node(sqrt), model))) === 0 # should be compiled out, c is a constant
end

@testitem "Simple model but wrong indexing into a single random variable" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_with_wrong_indexing(y)
        x ~ MvNormal([0.0, 0.0], [1.0 0.0; 0.0 1.0])
        y ~ Beta(x[1], x[2])
    end

    # We may want to support it in the future, but for now we at least show a clear error message
    @test_throws "Indexing a single node label `x` with an index `[1]` is not allowed." create_model(
        simple_model_with_wrong_indexing()
    ) do model, context
        return (y = get_or_create!(model, context, VariableNodeCreationOptions(kind = :data), :y, nothing),)
    end
end

@testitem "Simple model with lazy data (number) creation" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, is_data, is_constant, is_random, get_variable_data, get_factor_data, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_3(a, b, c, d)
        x ~ Beta(a, b)
        y ~ Gamma(c, d)
        z ~ Normal(x, y)
    end

    model = create_model(simple_model_3()) do model, context
        a = data_label(model, context, VariableNodeCreationOptions(kind = :data), :a, 1)
        b = data_label(model, context, VariableNodeCreationOptions(kind = :data), :b, 2.0)
        c = data_label(model, context, VariableNodeCreationOptions(kind = :data), :c, π)
        d = data_label(model, context, VariableNodeCreationOptions(kind = :data), :d, missing)
        return (a = a, b = b, c = c, d = d)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) === 1
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model))) === 1
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1

    @test length(filter(label -> is_data(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(), model)))) === 4
    @test length(filter(label -> is_random(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(), model)))) === 3
    @test length(filter(label -> is_constant(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(), model)))) === 0
end

@testitem "Simple model with lazy data (vector) creation" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        create_model,
        get_or_create!,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        MissingCollection,
        get_index,
        get_variable_data,
        get_factor_data,
        is_kind,
        VariableRef,
        data_label,
        VariableKindData

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_submodel_3(T, x, y, Λ)
        T ~ Normal(x + y, Λ)
    end

    @model function simple_model_3(y, Σ, n, T)
        m ~ Beta(1, 1)
        for i in 1:n, j in 1:n
            T[i, j] ~ simple_submodel_3(x = m, Λ = Σ, y = y[i])
        end
    end

    @testset for n in 5:10
        model = create_model(simple_model_3(n = n)) do model, ctx
            T = data_label(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :T)
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :y)
            Σ = data_label(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :Σ)
            return (T = T, y = y, Σ = Σ)
        end

        @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) === 1
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === n^2
        @test length(collect(GraphPPL.filter_variables(as_variable(:T), model))) === n^2
        @test length(collect(GraphPPL.filter_variables(as_variable(:Σ), model))) === 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) === n

        # test that options are preserved
        @test all(label -> is_kind(get_variable_data(model, label), VariableKindData), collect(GraphPPL.filter_variables(as_variable(:T), model)))
        @test all(label -> is_kind(get_variable_data(model, label), VariableKindData), collect(GraphPPL.filter_variables(as_variable(:y), model)))
        @test all(label -> is_kind(get_variable_data(model, label), VariableKindData), collect(GraphPPL.filter_variables(as_variable(:Σ), model)))

        # test that indices are of expected shape
        Tsindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:T), model)))
        Σsindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:Σ), model)))
        ysindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:y), model)))

        @test allunique(Tsindices)
        @test Set(Tsindices) == Set(((i, j) for i in 1:n, j in 1:n))

        @test allunique(Σsindices)
        @test Set(Σsindices) == Set([nothing])

        @test allunique(ysindices)
        @test Set(ysindices) == Set(1:n)
    end
end

@testitem "Simple model with lazy data creation with attached data" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, get_index, get_variable_data, get_factor_data, is_kind, data_label, MissingCollection

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_4_withlength(y, Σ)
        m ~ Beta(1, 1)

        for i in 1:length(y)
            y[i] ~ Normal(m, Σ)
        end
    end

    @model function simple_model_4_withsize(y, Σ)
        m ~ Beta(1, 1)

        for i in 1:size(y, 1)
            y[i] ~ Normal(m, Σ)
        end
    end

    @model function simple_model_4_witheachindex(y, Σ)
        m ~ Beta(1, 1)

        for i in eachindex(y)
            y[i] ~ Normal(m, Σ)
        end
    end

    @model function simple_model_4_with_firstindex_lastindex(y, Σ)
        m ~ Beta(1, 1)

        for i in firstindex(y):lastindex(y)
            y[i] ~ Normal(m, Σ)
        end
    end

    @model function simple_model_4_with_forloop(y, Σ)
        m ~ Beta(1, 1)

        for yᵢ in y
            yᵢ ~ Normal(m, Σ)
        end
    end

    @model function simple_model_4_with_foreach(y, Σ)
        m ~ Beta(1, 1)

        foreach(y) do yᵢ
            yᵢ ~ Normal(m, Σ)
        end
    end

    models = [
        simple_model_4_withlength,
        # simple_model_4_witheachindex,
        # simple_model_4_withsize,
        # simple_model_4_with_firstindex_lastindex,
        # simple_model_4_with_forloop,
        # simple_model_4_with_foreach
    ]

    @testset for n in 5:10, model in models
        ydata = rand(n)
        Σdata = Matrix(ones(n, n))

        model = create_model(model()) do model, ctx
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, ydata)
            Σ = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :Σ, Σdata)

            # Check also that the methods are redirected properly
            @test length(ydata) === length(y)
            @test size(ydata) === size(y)
            @test size(ydata, 1) === size(y, 1)
            @test firstindex(ydata) === firstindex(y)
            @test lastindex(ydata) === lastindex(y)
            @test eachindex(ydata) === eachindex(y)
            @test axes(ydata) === axes(y)

            @test length(Σdata) === length(Σ)
            @test size(Σdata) === size(Σ)
            @test size(Σdata, 1) === size(Σ, 1)
            @test size(Σdata, 2) === size(Σ, 2)
            @test firstindex(Σdata) === firstindex(Σ)
            @test lastindex(Σdata) === lastindex(Σ)
            @test eachindex(Σdata) === eachindex(Σ)
            @test axes(Σdata) === axes(Σ)

            return (y = y, Σ = Σ)
        end

        @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) === 1
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === n
        @test length(collect(GraphPPL.filter_variables(as_variable(:Σ), model))) === 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) === n

        # test that options are preserved
        @test all(label -> is_kind(get_variable_data(model, label), :data), collect(GraphPPL.filter_variables(as_variable(:Σ), model)))

        # test that indices are of expected shape
        Σsindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:Σ), model)))
        ysindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:y), model)))

        @test allunique(Σsindices)
        @test Set(Σsindices) == Set([nothing])

        @test allunique(ysindices)
        @test Set(ysindices) == Set(1:n)
    end

    # Test errors
    @testset for n in 5:10, model in models
        @test_throws "is not defined for a lazy node label without data attached" create_model(model()) do model, ctx
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, MissingCollection())
            Σ = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :Σ, MissingCollection())

            return (y = y, Σ = Σ)
        end
    end
end

@testitem "Simple model with lazy data creation with attached data but out of bounds" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, get_index, get_variable_data, get_factor_data, is_kind, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_a_vector(a)
        x ~ Beta(a[1], a[2]) # In the test the provided `a` will either a scalar or a vector of length 1
        b ~ Gamma(a[3], a[4])
        z ~ Normal(x, b)
    end

    @testset "simple_model_a_vector: `a` is a scalar" begin
        @test_throws "The index `[1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_vector()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, 1)
            return (a = a,)
        end

        @test_throws "The index `[1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_vector()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, 1.0)
            return (a = a,)
        end
    end

    @testset "simple_model_a_vector: `a`` is a vector, but length is less than required in the model" begin
        @test_throws "The index `[1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_vector()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [])
            return (a = a,)
        end

        @test_throws "The index `[2]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_vector()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [1])
            return (a = a,)
        end

        @test_throws "The index `[3]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_vector()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [1.0, 1.0])
            return (a = a,)
        end

        @test_throws "The index `[4]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_vector()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [1.0, 1.0, 1.0])
            return (a = a,)
        end
    end

    @model function simple_model_a_matrix(a)
        x ~ Beta(a[1, 1], a[1, 2]) # In the test the provided `a` will either a scalar or a matrix of smaller size
        b ~ Gamma(a[2, 1], a[2, 2])
        z ~ Normal(x, b)
    end

    @testset "simple_model_a_matrix: `a` is a scalar" begin
        @test_throws "The index `[1, 1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, 1)
            return (a = a,)
        end

        @test_throws "The index `[1, 1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, 1.0)
            return (a = a,)
        end
    end

    @testset "simple_model_a_matrix: `a` is a vector" begin
        @test_throws "The index `[1, 1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [])
            return (a = a,)
        end

        # Here it is a bit tricky, because the `a` is a vector, however Julia allows doing `a[1, 1]` even if `a` is a vector
        # So it starts erroring only on `[1, 2]`
        @test_throws "The index `[1, 2]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [1.0, 1.0, 1.0, 1.0])
            return (a = a,)
        end
    end

    @testset "simple_model_a_matrix: `a` is a matrix" begin
        @test_throws "The index `[1, 1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [;;])
            return (a = a,)
        end

        @test_throws "The index `[2, 1]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [1.0 1.0;])
            return (a = a,)
        end

        @test_throws "The index `[1, 2]` is not compatible with the underlying collection provided for the label `a`." create_model(
            simple_model_a_matrix()
        ) do model, ctx
            a = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :a, [1.0; 1.0])
            return (a = a,)
        end
    end
end

@testitem "Simple state space model" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, add_toplevel_model!, factor_neighbors

    using GraphPPL, MacroTools, Static, Distributions

    # Test that graph construction creates the right amount of nodes and variables in a simple state space model
    @model function state_space_model(n)
        γ ~ Gamma(1, 1)
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(x[1], γ)
        for i in 2:n
            x[i] ~ Normal(x[i - 1], 1)
            y[i] ~ Normal(x[i], γ)
        end
    end
    for n in [10, 30, 50, 100, 1000]
        model = create_test_model()
        add_toplevel_model!(model, state_space_model, (n = n,))
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2 * n
        @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) == n
        @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) == n

        @test all(v -> length(factor_neighbors(model, v)) === 3, collect(GraphPPL.filter_variables(as_variable(:x), model))[1:(end - 1)]) # Intermediate entries have degree `3`
        @test all(v -> length(factor_neighbors(model, v)) === 2, collect(GraphPPL.filter_variables(as_variable(:x), model))[end:end]) # The last entry has degree `2`

        @test all(v -> length(factor_neighbors(model, v)) === 1, GraphPPL.filter_variables(as_variable(:y), model)) # The data entries have degree `1`

        @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model))) == 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:γ), model))) == 1
        @test all(v -> length(factor_neighbors(model, v)) === n + 1, GraphPPL.filter_variables(as_variable(:γ), model)) # The shared variable should have degree `n + 1` (1 for the prior and `n` for the likelihoods)
    end
end

@testitem "Simple state space model with lazy data creation with attached data" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions, get_index, get_variable_data, get_factor_data, is_random, is_data, factor_neighbors

    using GraphPPL, MacroTools, Static, Distributions

    @model function state_space_model_with_lazy_data(y, Σ)
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(x[1], Σ)
        for i in 2:length(y)
            x[i] ~ Normal(x[i - 1], 1)
            y[i] ~ Normal(x[i], Σ)
        end
    end

    for n in 5:10
        ydata = ones(n)
        Σdata = ones(n, n)

        model = GraphPPL.create_model(state_space_model_with_lazy_data()) do model, ctx
            y = GraphPPL.data_label(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data), :y, ydata)
            Σ = GraphPPL.data_label(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data), :Σ, Σdata)
            return (y = y, Σ = Σ)
        end

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 2n
        @test length(collect(GraphPPL.filter_variables(as_variable(:Σ), model))) === 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) === n
        @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) === n

        # # test that options are preserved
        @test all(label -> is_random(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:x), model)))
        @test all(label -> is_data(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:y), model)))
        @test all(label -> is_data(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:Σ), model)))

        # # test that indices are of expected shape
        Σsindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:Σ), model)))
        xsindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:x), model)))
        ysindices = map((label) -> get_index(get_variable_data(model, label)), collect(GraphPPL.filter_variables(as_variable(:y), model)))

        @test allunique(Σsindices)
        @test Set(Σsindices) == Set([nothing])

        @test allunique(xsindices)
        @test Set(xsindices) == Set(1:n)

        @test allunique(ysindices)
        @test Set(ysindices) == Set(1:n)

        # Test that the `x` variables are connected to 3 nodes (except for the last one)
        @test all(v -> length(factor_neighbors(model, v)) === 3, collect(GraphPPL.filter_variables(as_variable(:x), model))[1:(end - 1)]) # Intermediate entries have degree `3`
        @test all(v -> length(factor_neighbors(model, v)) === 2, collect(GraphPPL.filter_variables(as_variable(:x), model))[end:end]) # The last entry has degree `2`
    end
end

@testitem "Nested model structure" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, add_toplevel_model!

    using GraphPPL, MacroTools, Static, Distributions

    # Test that graph construction creates the right amount of nodes and variables in a nested model structure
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
            x_3[i] ~ Normal(μ = x_3[i - 1], σ = ξ)
            x_2[i] ~ gcv(x = x_2[i - 1], z = x_3[i], ω = ω_2, κ = κ_2)
            x_1[i] ~ gcv_lm(x_prev = x_1[i - 1], z = x_2[i], ω = ω_1, κ = κ_1, y = y[i - 1])
        end
    end

    for n in [10, 30, 50, 100, 1000]
        ydata = rand(n)
        model = GraphPPL.create_model(hgf()) do model, context
            y = GraphPPL.data_label(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data), :y, ydata)
            return (; y = y)
        end

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == (4 * n) + 7
        @test length(collect(GraphPPL.filter_factors(as_node(exp), model))) == 2 * n
        @test length(collect(GraphPPL.filter_factors(as_node(prod), model))) == 2 * n
        @test length(collect(GraphPPL.filter_factors(as_node(sum), model))) == 2 * n
        @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model))) == 1
        @test length(collect(GraphPPL.filter_factors(as_node(Normal) & as_context(gcv), model))) == 2 * n
        @test length(collect(GraphPPL.filter_variables(as_variable(:x_1), model))) == n + 1
    end
end

@testitem "Nested model structure but with constants" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions

    using GraphPPL, MacroTools, Static, Distributions

    @model function submodel(y, x, z)
        y ~ Normal(x, z)
    end

    @model function mainmodel(y)
        y ~ submodel(x = 1, z = 2)
    end

    model = create_model(mainmodel()) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, 1.0)
        return (y = y,)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) === 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) === 0
    @test length(collect(GraphPPL.filter_variables(as_variable(:z), model))) === 0
end

@testitem "Force create a new variable with the `new` syntax" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions

    using GraphPPL, MacroTools, Static, Distributions

    @model function submodel(y, x_prev, x_next)
        x_next ~ Normal(x_prev, 1)
        y ~ Normal(x_next, 1)
    end

    @model function state_space_model(y)
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(x[1], 1)

        for i in 2:length(y)
            # `x[i]` is not defined here, so this should fail
            y[i] ~ submodel(x_next = x[i], x_prev = x[i - 1])
        end
    end

    ydata = ones(10)

    @test_throws GraphPPL.ModelError create_model(state_space_model()) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, ydata)
        return (y = y,)
    end

    @model function state_space_model_with_new(y)
        x[1] ~ Normal(0, 1)
        y[1] ~ Normal(x[1], 1)
        for i in 2:length(y)
            # `x[i]` is not defined here, so this should fail
            y[i] ~ submodel(x_next = new(x[i]), x_prev = x[i - 1])
        end
    end

    model = create_model(state_space_model_with_new()) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, ydata)
        return (y = y,)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 20
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) === 10
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) === 10
end

@testitem "Anonymous variables should not be created from arithmetical operations on pure constants" setup = [TestUtils] begin
    using Distributions, LinearAlgebra
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label, get_variables, get_variable_data, get_factor_data, is_random, get_name

    using GraphPPL, MacroTools, Static, Distributions

    @model function mv_iid_inverse_wishart_known_mean(y, d)
        m ~ MvNormal(zeros(d + 1 - 1 + 1 - 1), Matrix(Diagonal(ones(d + 1 - 1 + 1 - 1))))
        C ~ InverseWishart(d + 1, Matrix(Diagonal(ones(d))))

        for i in eachindex(y)
            y[i] ~ MvNormal(m, C)
        end
    end

    ydata = rand(10)

    for d in 1:3
        model = create_model(mv_iid_inverse_wishart_known_mean(d = d)) do model, ctx
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, ydata)
            return (y = y,)
        end

        foreach(get_variables(model)) do label
            nodedata = GraphPPL.get_variable_data(model, label)
            if is_random(nodedata)
                # Shouldn't be any anonymous variables here
                @test get_name(nodedata) ∈ (:C, :m)
            end
        end

        @test length(collect(GraphPPL.filter_factors(as_node(MvNormal), model))) === 11
        @test length(collect(GraphPPL.filter_factors(as_node(InverseWishart), model))) === 1
        @test length(collect(GraphPPL.filter_factors(as_node(Matrix), model))) === 0
        @test length(collect(GraphPPL.filter_factors(as_node(Diagonal), model))) === 0
        @test length(collect(GraphPPL.filter_factors(as_node(ones), model))) === 0
        @test length(collect(GraphPPL.filter_factors(as_node(+), model))) === 0
        @test length(collect(GraphPPL.filter_factors(as_node(-), model))) === 0
        @test length(collect(GraphPPL.filter_factors(as_node(sum), model))) === 0
        @test length(collect(GraphPPL.filter_variables(as_variable(:C), model))) === 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:m), model))) === 1
    end
end

@testitem "Aliases in the model should be resolved automatically" setup = [TestUtils] begin
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, get_functional_form, get_factors, get_variable_data, get_factor_data

    using GraphPPL, MacroTools, Static, Distributions

    @model function aliases_for_normal(s4)
        r1 ~ Normal(μ = 1.0, τ = 1.0)
        r2 ~ Normal(m = r1, γ = 1.0)
        r3 ~ Normal(mean = r2, σ⁻² = 1.0)
        r4 ~ Normal(mean = r3, w = 1.0)
        r5 ~ Normal(mean = r4, p = 1.0)
        r6 ~ Normal(mean = r5, prec = 1.0)
        r7 ~ Normal(mean = r6, precision = 1.0)

        s1 ~ Normal(m = r7, τ⁻¹ = 1.0)
        s2 ~ Normal(mean = s1, v = 1.0)
        s3 ~ Normal(mean = s2, var = 1.0)
        s4 ~ Normal(mean = s3, variance = 1.0)
    end

    model = create_model(aliases_for_normal()) do model, ctx
        return (; s4 = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data), :s4, nothing))
    end

    # `as_node(Normal)` does take into account the aliasing, so it reports both `NormalMeanPrecision` and `NormalMeanVariance`
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 11
    # The manual search however does indicate that the aliases are resolved and `Normal` node has NOT been created (as intended)
    @test length(collect(filter(label -> get_functional_form(get_factor_data(model, label)) === Normal, collect(get_factors(model))))) === 0
    # Double check the number of `NormalMeanPrecision` and `NormalMeanVariance` nodes
    @test length(collect(GraphPPL.filter_factors(as_node(NormalMeanPrecision), model))) === 7
    @test length(collect(GraphPPL.filter_factors(as_node(NormalMeanVariance), model))) === 4
end

@testitem "Submodels can be used in the keyword arguments" setup = [TestUtils] begin
    using Distributions, LinearAlgebra
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label, get_variables, get_variable_data, get_factor_data, is_random, get_name

    using GraphPPL, MacroTools, Static, Distributions

    @model function prod_distributions(a, b, c)
        a ~ b * c
    end

    # The test tests if we can write `μ = prod_distributions(b = A, c = x_prev)`
    @model function state_transition_with_submodel(y_next, x_next, x_prev, A, B, P, Q)
        x_next ~ MvNormal(μ = prod_distributions(b = A, c = x_prev), Σ = Q)
        y_next ~ MvNormal(μ = prod_distributions(b = B, c = x_next), Σ = P)
    end

    @model function multivariate_lgssm_model_with_several_submodels(y, mean0, cov0, A, B, Q, P)
        x_prev ~ MvNormal(μ = mean0, Σ = cov0)
        for i in eachindex(y)
            x[i] ~ state_transition_with_submodel(y_next = y[i], x_prev = x_prev, A = A, B = B, P = P, Q = Q)
            x_prev = x[i]
        end
    end

    ydata = rand(10)
    A = rand(3, 3)
    B = rand(3, 3)
    Q = rand(3, 3)
    P = rand(3, 3)
    mean0 = rand(3)
    cov0 = rand(3, 3)

    model =
        create_model(multivariate_lgssm_model_with_several_submodels(mean0 = mean0, cov0 = cov0, A = A, B = B, Q = Q, P = P)) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, ydata)
        return (y = y,)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(MvNormal), model))) === 21
    @test length(collect(GraphPPL.filter_factors(as_node(prod), model))) === 20

    @test length(collect(GraphPPL.filter_variables(as_variable(:a), model))) === 0
    @test length(collect(GraphPPL.filter_variables(as_variable(:b), model))) === 0
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) === 10
end

@testitem "Using distribution objects as priors" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function coin_model_priors(y, prior)
        θ ~ prior
        for i in eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end

    ydata = rand(10)
    prior = Beta(1, 1)

    model = create_model(coin_model_priors(prior = prior)) do model, context
        return (; y = data_label(model, context, VariableNodeCreationOptions(kind = :data), :y, ydata))
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Bernoulli), model))) === 10
    @test length(collect(GraphPPL.filter_factors(as_node(prior), model))) === 1
end

@testitem "Equal distribution objects as priors make distinct nodes" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_context, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function two_priors(y, prior1, prior2)
        θ ~ prior1
        ϕ ~ prior2
        y ~ Bernoulli(θ * ϕ)
    end

    # `Beta(1, 1) == Beta(1.0, 1.0)` in Distributions, and both are `Beta{Float64}`
    model = create_model(two_priors(prior1 = Beta(1, 1), prior2 = Beta(1.0, 1.0))) do model, context
        return (; y = data_label(model, context, VariableNodeCreationOptions(kind = :data), :y, 1.0))
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Beta(1, 1)), model))) === 2
    ctx = get_context(model)
    @test GraphPPL.get_factor_node(ctx, Beta(1, 1), 1) != GraphPPL.get_factor_node(ctx, Beta(1, 1), 2)
end

@testitem "Model that passes a slice to child model" setup = [TestUtils] begin
    using GraphPPL
    using GraphPPL, MacroTools, Static, Distributions

    @model function mixed_v(y, v)
        for i in 1:3
            v[i] ~ Normal(0, 1)
        end
        y ~ Normal(v[1], v[2])
    end

    @model function mixed_m()
        local m
        for i in 1:3
            for j in 1:3
                m[i, j] ~ Normal(0, 1)
            end
        end
        b ~ mixed_v(v = m[:, 1])
    end

    model = GraphPPL.create_model(mixed_m())
    context = GraphPPL.get_context(model)

    @test GraphPPL.has_variable(GraphPPL.get_child(context, mixed_v, 1), :v)
end

@testitem "Model that constructs a new vector to pass to children" setup = [TestUtils] begin
    using GraphPPL, MacroTools, Static, Distributions

    @model function mixed_v(y, v)
        for i in 1:3
            v[i] ~ Normal(0, 1)
        end
        y ~ Normal(v[1], v[2])
    end

    @model function mixed_m()
        v1 ~ Normal(0, 1)
        v2 ~ Normal(0, 1)
        v3 ~ Normal(0, 1)
        b ~ mixed_v(v = [v1, v2, v3])
    end

    model = GraphPPL.create_model(mixed_m())
    context = GraphPPL.get_context(model)

    @test GraphPPL.has_variable(GraphPPL.get_child(context, mixed_v, 1), :v)
end

@testitem "Model that constructs a new matrix to pass to children" setup = [TestUtils] begin
    using GraphPPL, MacroTools, Static, Distributions

    @model function mixed_v(y, v)
        for i in 1:3
            v[i] ~ Normal(0, 1)
        end
        y ~ Normal(v[1], v[3])
    end

    @model function mixed_m()
        v1 ~ Normal(0, 1)
        v2 ~ Normal(0, 1)
        v3 ~ Normal(0, 1)
        b ~ mixed_v(v = [v1 v2; v1 v3])
    end

    model = GraphPPL.create_model(mixed_m())
    context = GraphPPL.get_context(model)

    @test GraphPPL.has_variable(GraphPPL.get_child(context, mixed_v, 1), :v)
end

@testitem "Model creation should throw if a `~` using with a constant on RHS" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function broken_beta_bernoulli(y)
        # This should throw an error since `Matrix` is not defined as a proper node
        θ ~ Matrix([1.0 0.0; 0.0 1.0])
        for i in eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end

    @test_throws "`Matrix` cannot be used as a factor node. Both the arguments and the node are not stochastic." create_model(
        broken_beta_bernoulli()
    ) do model, context
        return (; y = data_label(model, context, VariableNodeCreationOptions(kind = :data), :y, rand(10)))
    end
end

@testitem "Condition based initialization of variables" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model

    using GraphPPL, MacroTools, Static, Distributions

    @model function condition_based_initialization(condition)
        if condition
            y ~ Normal(0.0, 1.0)
        else
            y ~ Gamma(1.0, 1.0)
        end
    end

    model1 = create_model(condition_based_initialization(condition = true))
    model2 = create_model(condition_based_initialization(condition = false))

    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model1))) == 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model2))) == 1

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model1))) == 1
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model1))) == 0

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model2))) == 0
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model2))) == 1
end

@testitem "Attempt to trick Julia's parser" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model

    using GraphPPL, MacroTools, Static, Distributions

    # We use `@isdefined` macro inside the macro generator code to check if the variable is defined
    # The idea of this test is to double check that `@model` parser and Julia in particular
    # does not confuse the undefined `y` variable with the `y` variable defined in the model
    @model function tricky_model_1()
        b ~ Normal(0.0, 1.0)
        if false
            b = nothing
        end
    end

    @model function tricky_model_2()
        b ~ Normal(0.0, 1.0)
        if false
            b = nothing
        end
        local b
    end

    for modelfn in [tricky_model_1, tricky_model_2]
        model_3 = create_model(modelfn())
        @test length(collect(GraphPPL.filter_variables(as_variable(:b), model_3))) == 1
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model_3))) == 1
    end

    global yy = 1

    @model function tricky_model_3()
        yy ~ Normal(0.0, 1.0)
        # This is technically not allowed in real models
        # However we want the `@model` macro to instantiate a different `yy` variable
        # and not confuse it with the global `yy`. We "override" `yy` but since its a local
        # random variable it should not override the global `yy` which is tested below
        yy = 2
    end

    # Test before model creation
    @test yy === 1

    model_3 = create_model(tricky_model_3())

    @test length(collect(GraphPPL.filter_variables(as_variable(:yy), model_3))) == 1
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model_3))) == 1
    # We test here that the `@model` macro does not confuse the global `yy` in the model after model creation
    @test yy === 1

    # We double check though that the `@model` macro may depend on global variables if needed
    global boolean = true
    @model function model_that_uses_global_variables_1()
        if boolean
            b ~ Normal(0.0, 1.0)
        else
            b ~ Gamma(1.0, 1.0)
        end
    end

    model_4 = create_model(model_that_uses_global_variables_1())

    @test length(collect(GraphPPL.filter_variables(as_variable(:b), model_4))) == 1
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model_4))) == 1
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model_4))) == 0

    global m = 0.0
    global v = 1.0
    @model function model_that_uses_global_variables_2()
        b ~ Normal(m, v)
    end

    model_5 = create_model(model_that_uses_global_variables_1())

    @test length(collect(GraphPPL.filter_variables(as_variable(:b), model_5))) == 1
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model_5))) == 1
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model_5))) == 0

    normalnode = first(collect(GraphPPL.filter_factors(as_node(Normal), model_5)))
    nodeneighborsproperties = map(v -> GraphPPL.get_variable_data(model_5, v), GraphPPL.variable_neighbors(model_5, normalnode))

    @test GraphPPL.is_constant(nodeneighborsproperties[2]) && GraphPPL.get_value(nodeneighborsproperties[2]) === m
    @test GraphPPL.is_constant(nodeneighborsproperties[3]) && GraphPPL.get_value(nodeneighborsproperties[3]) === v
end

@testitem "Broadcasting in the model" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model
    using LinearAlgebra

    using GraphPPL, MacroTools, Static, Distributions

    @model function linreg()
        x .~ Normal(fill(0, 10), 1)
        a .~ Normal(fill(0, 10), 1)
        b .~ Normal(fill(0, 10), 1)
        b .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))
    end

    model = create_model(linreg())
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 40
    @test length(collect(GraphPPL.filter_factors(as_node(sum), model))) == 10
    @test length(collect(GraphPPL.filter_factors(as_node(prod), model))) == 10

    @model function nested_normal()
        x .~ Normal(fill(0, 10), 1)
        a .~ Gamma(fill(0, 10), 1)
        b .~ Normal(Normal.(Normal.(x, 1), a), 1)
    end

    model = create_model(nested_normal())
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 40
    @test length(collect(GraphPPL.filter_factors(as_node(Gamma), model))) == 10

    function foo end
    GraphPPL.get_node_behaviour(::TestUtils.TestGraphPPLStrategy, ::typeof(foo)) = GraphPPL.Stochastic()

    @model function emtpy_broadcast()
        x .~ Normal(fill(0, 10), 1)
        x .~ foo()
    end

    model = create_model(emtpy_broadcast())
    @test length(collect(GraphPPL.filter_factors(as_node(foo), model))) == 10

    @model function coin_toss(x)
        π ~ Beta(1, 1)
        x .~ Bernoulli(π)
    end
    model = create_model(coin_toss()) do model, context
        return (; x = GraphPPL.get_or_create!(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data), :x, 1:10))
    end
    @test length(collect(GraphPPL.filter_factors(as_node(Bernoulli), model))) == 10
    @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) == 1

    @model function weird_broadcast()
        π ~ Beta(1, 1)
        z .~ Bernoulli(Normal.(0, 1))
    end
    @test_throws "Cannot broadcast scalar inputs" local model = create_model(weird_broadcast())
end

@testitem "Broadcasting with datalabels" setup = [TestUtils] begin
    using Distributions, LinearAlgebra
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label, MissingCollection

    using GraphPPL, MacroTools, Static, Distributions

    @model function linear_regression_broadcasted(x, y)
        a ~ Normal(mean = 0.0, var = 1.0)
        b ~ Normal(mean = 0.0, var = 1.0)
        # Variance over-complicated for a purpose of checking that this expressions are allowed, it should be equal to `1.0`
        y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))
    end

    xdata = rand(10)
    ydata = rand(10)

    model = create_model(linear_regression_broadcasted()) do model, ctx
        return (
            x = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :x, xdata),
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :y, ydata),
        )
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 12
    @test length(collect(GraphPPL.filter_factors(as_node(sum), model))) == 10
    @test length(collect(GraphPPL.filter_factors(as_node(prod), model))) == 10
    @test length(collect(GraphPPL.filter_factors(as_node(det), model))) == 0
    @test length(collect(GraphPPL.filter_factors(as_node(diagm), model))) == 0
    @test length(collect(GraphPPL.filter_factors(as_node(ones), model))) == 0

    # `xdata` is not passed
    @test_throws "lazy node label without data attached" create_model(linear_regression_broadcasted()) do model, ctx
        return (
            x = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :x, MissingCollection()),
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :y, ydata),
        )
    end

    # `ydata` is not passed
    @test_throws "lazy node label without data attached" create_model(linear_regression_broadcasted()) do model, ctx
        return (
            x = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :x, xdata),
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :y, MissingCollection()),
        )
    end

    # both `xdata` and `ydata` are not passed
    @test_throws "lazy node label without data attached" create_model(linear_regression_broadcasted()) do model, ctx
        return (
            x = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :x, MissingCollection()),
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :y, MissingCollection()),
        )
    end

    @model function beta_bernoulli_broadcasted(x)
        θ ~ Beta(1, 1)
        x .~ Bernoulli(θ)
    end

    xdata = [1.0, 0.0, 1.0, 0.0]

    model = create_model(beta_bernoulli_broadcasted()) do model, ctx
        return (; x = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :x, xdata))
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Bernoulli), model))) == 4
    @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) == 1
end

@testitem "Ambiguous broadcasting should give a descriptive error" setup = [TestUtils] begin
    using Distributions, LinearAlgebra
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions

    using GraphPPL, MacroTools, Static, Distributions

    @model function faulty_beta_bernoulli_broadcasted()
        θ ~ Beta(1, 1)
        x .~ Bernoulli(θ)
    end

    # The error message can be improved though
    @test_throws "Cannot broadcast over x. The underlying collection for `x` has undefined shape." create_model(
        faulty_beta_bernoulli_broadcasted()
    )
end

@testitem "Broadcasting over ranges" setup = [TestUtils] begin
    using Distributions, LinearAlgebra
    import GraphPPL: create_model, get_variable_data, get_factor_data, variable_neighbors, is_random, is_constant, get_value

    using GraphPPL, MacroTools, Static, Distributions

    @model function broadcasting_over_range()
        # Should create 10 `x` variables
        x .~ Normal(ones(10), 1)

        # Apply state space (AR) structure on top of the previous `x` variables
        x[1] ~ Normal(0.0, 1.0)
        # Here it basically says that `xᵢ₊₁ = xᵢ + 1` for `i = 2, ..., 10`
        x[2:end] .~ x[1:(end - 1)] + 1
    end

    model = create_model(broadcasting_over_range())

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 11
    @test length(collect(GraphPPL.filter_factors(as_node(sum), model))) == 9

    xvariables = collect(GraphPPL.filter_variables(as_variable(:x), model))

    foreach(enumerate(collect(GraphPPL.filter_factors(as_node(sum), model)))) do (i, label)
        nodeneighbor_properties = map(v -> get_variable_data(model, v), GraphPPL.variable_neighbors(model, label))

        # The first index of the `sum` is xᵢ₊₁
        @test is_random(nodeneighbor_properties[1]) && nodeneighbor_properties[1] === get_variable_data(model, xvariables[i + 1])
        # The second index of the `sum` is xᵢ
        @test is_random(nodeneighbor_properties[2]) && nodeneighbor_properties[2] === get_variable_data(model, xvariables[i])
        # The third index of the `sum` is the constant `1`
        @test is_constant(nodeneighbor_properties[3]) && get_value(nodeneighbor_properties[3]) == 1
    end
end

@testitem "Complex ranges with `begin`/`end` should be supported" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_variable_data, get_factor_data, variable_neighbors, is_constant, get_value

    using GraphPPL, MacroTools, Static, Distributions

    @model function complex_ranges_with_begin_end_1()
        c = [1.0, 2.0]
        b[1] ~ Normal(0.0, c[begin + 1])
        b[2] ~ Normal(0.0, c[end - 1])
    end

    @testset "Test case 1" begin
        model = create_model(complex_ranges_with_begin_end_1())

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2

        normalnodes = collect(GraphPPL.filter_factors(as_node(Normal), model))

        c_for_y_1 = GraphPPL.get_variable_data(model, GraphPPL.variable_neighbors(model, normalnodes[1])[3])
        c_for_y_2 = GraphPPL.get_variable_data(model, GraphPPL.variable_neighbors(model, normalnodes[2])[3])
        # The values are swapped intentionally, the first one depends on `c[2]` and the second one on `c[1]`
        @test is_constant(c_for_y_1) && get_value(c_for_y_1) === 2.0
        @test is_constant(c_for_y_2) && get_value(c_for_y_2) === 1.0
    end

    @model function complex_ranges_with_begin_end_2()
        c = [1.0, 2.0]
        b .~ Normal(0.0, c[1:(end - 1 + 1)])
    end

    @model function complex_ranges_with_begin_end_3()
        c = [1.0, 2.0]
        b .~ Normal(0.0, c[(begin + 1 - 1):2])
    end

    @model function complex_ranges_with_begin_end_4()
        c = [1.0, 2.0]
        b .~ Normal(0.0, c[(begin + 1 - 1):(end - 1 + 1)])
    end

    @model function complex_ranges_with_begin_end_5()
        c = [1.0, 2.0]
        b .~ Normal(0.0, c[begin:end])
    end

    @testset "Test case 2" for modelfn in [
            complex_ranges_with_begin_end_2, complex_ranges_with_begin_end_3, complex_ranges_with_begin_end_4, complex_ranges_with_begin_end_5,
        ]
        model = create_model(modelfn())

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2

        normalnodes = collect(GraphPPL.filter_factors(as_node(Normal), model))

        c_for_y_1 = GraphPPL.get_variable_data(model, GraphPPL.variable_neighbors(model, normalnodes[1])[3])
        c_for_y_2 = GraphPPL.get_variable_data(model, GraphPPL.variable_neighbors(model, normalnodes[2])[3])
        @test is_constant(c_for_y_1) && get_value(c_for_y_1) === 1.0
        @test is_constant(c_for_y_2) && get_value(c_for_y_2) === 2.0
    end
end

@testitem "Anonymous variables" setup = [TestUtils] begin
    using GraphPPL
    import GraphPPL: create_model, VariableNameAnonymous

    using GraphPPL, MacroTools, Static, Distributions

    # Test whether generic anonymous variables are created correctly
    @model function anonymous_variables()
        b ~ Normal(Normal(0, 1), 1)
    end

    model = create_model(anonymous_variables())
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
    @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) == 1

    # Test whether anonymous variables are created correctly when we pass a deterministic function with stochastic inputs as an argument

    function foo end

    @model function det_anonymous_variables()
        b .~ Bernoulli(fill(0.5, 10))
        x ~ foo(foo(in = b))
    end

    model = create_model(det_anonymous_variables())
    @test length(collect(GraphPPL.filter_factors(as_node(foo), model))) == 2
    @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) == 1
end

@testitem "data/const variables should automatically fold when used with anonymous variable and deterministic relationship" setup = [TestUtils] begin
    import GraphPPL:
        create_model,
        get_or_create!,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        data_label,
        is_constant,
        is_data,
        get_variable_data,
        get_factor_data,
        get_variables,
        get_value,
        VariableNameAnonymous

    using GraphPPL, MacroTools, Static, Distributions

    @model function fold_datavars_1(f, a, b)
        y ~ Normal(f(a, b), 0.5)
    end

    @model function fold_datavars_2(f, a, b)
        y ~ Normal(f(f(a, b), f(a, b)), 0.5)
    end

    for f in (+, *, (a, b) -> a + b, (a, b) -> a * b)
        @testset "fold_datavars_1 with just constants" begin
            # Both `a` and `b` are just constant
            model = create_model(fold_datavars_1(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 0.15), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 0.87), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 1
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 0

            # In this case the `@model` macro should create an anonymous constvar for `f(a, b)`
            # since all inputs are constants and the relationship is deterministic
            constvars = filter(label -> is_constant(get_variable_data(model, label)), collect(get_variables(model)))
            @test length(constvars) === 4
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === 0.15, constvars) === 1
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === 0.87, constvars) === 1
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === f(0.15, 0.87), constvars) === 1
        end

        @testset "fold_datavars_1 with constants and datavars" begin
            # Both `a` and `b` are datavars, in this case `@model` macro should create a new data variable
            # with the value referencing `f` function
            model = create_model(fold_datavars_1(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 1

            datavars = filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))
            @test length(datavars) === 3
            @test count(
                datavars -> !isnothing(get_value(get_variable_data(model, datavars))) && first(get_value(get_variable_data(model, datavars))) === f,
                datavars
            ) === 1

            # `a` and `b` are either const or datavars
            model = create_model(fold_datavars_1(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 1.0), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 1
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 2

            # `a` and `b` are either const or datavars
            model = create_model(fold_datavars_1(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 1.0), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 1
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 2

            # `a` and `b` are either const or datavars
            model = create_model(fold_datavars_1(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :a, nothing)
                b = 1.0
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 1
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 2

            foreach(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) do label
                nodeproperties = GraphPPL.get_variable_data(model, label)
                fform, args = get_value(nodeproperties)

                @test fform === f
                @test length(args) === 2
                @test args[2] === 1.0
            end
        end

        @testset "fold_datavars_2 with just constants" begin
            # Both `a` and `b` are just constant
            model = create_model(fold_datavars_2(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 0.15), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 0.87), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 3
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 0

            constvars = filter(label -> is_constant(get_variable_data(model, label)), collect(get_variables(model)))
            @test length(constvars) === 6
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === 0.15, constvars) === 1
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === 0.87, constvars) === 1
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === f(0.15, 0.87), constvars) === 2
            @test count(constvars -> get_value(get_variable_data(model, constvars)) === f(f(0.15, 0.87), f(0.15, 0.87)), constvars) === 1
        end

        @testset "fold_datavars_2 with constants and datavars" begin
            # Both `a` and `b` are datavars
            model = create_model(fold_datavars_2(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 3
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 5

            # `a` and `b` are either const or datavars
            model = create_model(fold_datavars_2(f = f)) do model, ctx
                a = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 1.0), :a, nothing)
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 3
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 4

            # `a` and `b` are either const or datavars
            model = create_model(fold_datavars_2(f = f)) do model, ctx
                a = 1.0
                b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing)
                return (a = a, b = b)
            end

            @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0
            @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
            @test length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model))) === 3
            @test length(filter(label -> is_data(get_variable_data(model, label)), collect(get_variables(model)))) === 4
        end
    end
end

@testitem "return value from the `@model` should be saved in the Context" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, data_label, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, get_return_value, get_context, children

    using GraphPPL, MacroTools, Static, Distributions

    @model function submodel_with_return(y, x, z, subval)
        y ~ Normal(x, z)
        return subval
    end

    @model function model_with_return(y, val)
        x .~ Normal(ones(10), ones(10))
        z .~ Normal(ones(10), ones(10))

        # The purpose of this call is to have another `return` statement in the model
        # The real `return` statement is outside of the anonymous function
        function anonymous_inside()
            for i in 1:10
                y[i] ~ submodel_with_return(x = x[i], z = z[i], subval = (i, "hello world!"))
            end
            return "this value should not be returned"
        end

        anonymous_inside()

        return val
    end

    for topval in (1, [1, 1], ("hello", "world!"))
        model = create_model(model_with_return(val = topval)) do model, ctx
            return (y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :y, rand(10)),)
        end

        toplevelcontext = get_context(model)

        @test get_return_value(toplevelcontext) == topval

        sublevelreturns = []

        # Children are unordered, so we first gather all the return values, sort them and then check
        foreach(children(toplevelcontext)) do subcontext
            push!(sublevelreturns, get_return_value(subcontext))
        end

        @test sort(sublevelreturns, by = first) == [(i, "hello world!") for i in 1:10]
    end
end

@testitem "return value from the model must materialize `VariableRef`" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, data_label, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, get_return_value, get_context, VariableNodeLabel

    using GraphPPL, MacroTools, Static, Distributions

    @model function model_with_return_of_var(y, x, z, val)
        y ~ Normal(x, z)
        return (y, val)
    end

    model = create_model(model_with_return_of_var(x = 1, z = 1, val = 3)) do model, ctx
        return (y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, 1),)
    end

    toplevelcontext = get_context(model)

    @test get_return_value(toplevelcontext)[1] isa VariableNodeLabel
    @test get_return_value(toplevelcontext)[1] === GraphPPL.get_variable(toplevelcontext, :y)
    @test get_return_value(toplevelcontext)[2] === 3
end

@testitem "`end` index should be allowed in the `~` operator" setup = [TestUtils] begin
    import GraphPPL: create_model

    using GraphPPL, MacroTools, Static, Distributions

    @model function begin_end_in_rhs()
        s[1] ~ Beta(0.0, 1.0)
        b[1] ~ Normal(s[begin], 1.0)
        b[2] ~ Normal(s[end], 1.0)
    end

    @testset let model = create_model(begin_end_in_rhs())
        @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) == 1
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
        @test length(collect(GraphPPL.filter_variables(as_variable(:s), model))) == 1
    end

    @model function begin_end_in_lhs()
        s[1] ~ Beta(0.0, 1.0)
        s[begin] ~ Normal(0.0, 1.0)
        s[end] ~ Normal(0.0, 1.0)
    end

    @testset let model = create_model(begin_end_in_lhs())
        @test length(collect(GraphPPL.filter_factors(as_node(Beta), model))) == 1
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
        @test length(collect(GraphPPL.filter_variables(as_variable(:s), model))) == 1
    end
end

@testitem "Use local scoped variable in two different scopes" setup = [TestUtils] begin
    import GraphPPL: create_model

    using GraphPPL, MacroTools, Static, Distributions

    @model function scope_twice()
        for i in 1:5
            tmp[i] ~ Normal(0, 1)
        end
        for i in 1:5
            tmp[i] ~ Normal(0, 1)
        end
    end

    @testset let model = create_model(scope_twice())
        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 10
        @test_broken length(collect(GraphPPL.filter_variables(as_variable(:tmp), model))) == 10
    end
end

@testitem "data_label should support empty indices if array is passed" setup = [TestUtils] begin
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function foo(y)
        x ~ MvNormal([1, 1], [1 0.0; 0.0 1.0])
        y ~ MvNormal(x, [1.0 0.0; 0.0 1.0])
    end

    model = create_model(foo()) do model, ctx
        return (; y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :y, [1.0, 1.0]))
    end

    @test length(collect(GraphPPL.filter_factors(as_node(MvNormal), model))) == 2
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) == 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) == 1
end

@testitem "Node arguments must be unique" setup = [TestUtils] begin
    import GraphPPL: create_model, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, data_label

    using GraphPPL, MacroTools, Static, Distributions

    @model function simple_model_duplicate_1()
        x ~ Normal(0.0, 1.0)
        b ~ x + x
    end

    @model function simple_model_duplicate_2()
        x ~ Normal(0.0, 1.0)
        b ~ x + x + x
    end

    @model function simple_model_duplicate_3()
        x ~ Normal(0.0, 1.0)
        b ~ Normal(x, x)
    end

    @model function simple_model_duplicate_4()
        x ~ Normal(0.0, 1.0)
        hide_x = x
        b ~ Normal(hide_x, x)
    end

    @model function simple_model_duplicate_5()
        x ~ Normal(0.0, 1.0)
        x ~ Normal(x, 1)
    end

    @model function simple_model_duplicate_6()
        x ~ Normal(0.0, 1.0)
        hide_x = x
        hide_x ~ Normal(x, 1)
    end

    for modelfn in [
            simple_model_duplicate_1,
            simple_model_duplicate_2,
            simple_model_duplicate_3,
            simple_model_duplicate_4,
            simple_model_duplicate_5,
            simple_model_duplicate_6,
        ]
        @test_throws r"Trying to create duplicate edge.*Make sure that all the arguments to the `~` operator are unique.*" create_model(
            modelfn()
        )
    end

    @model function my_model(obs, N, sigma)
        local x
        for i in 1:N
            x[i] ~ Bernoulli(0.5)
        end
        local C
        # This model creation is not allowed since `C` is used twice in the `~` operator
        for i in 1:N
            C ~ C + x[i]
        end
        obs ~ NormalMeanVariance(C, sigma^2)
    end

    @test_throws r"Trying to create duplicate edge.*Make sure that all the arguments to the `~` operator are unique.*" create_model(
        my_model(N = 3, sigma = 1.0)
    ) do model, ctx
        obs = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :obs, 0.0)
        return (obs = obs,)
    end

    @model function my_model(obs, N, sigma)
        local x
        for i in 1:N
            x[i] ~ Bernoulli(0.5)
        end
        accum_C = x[1]
        for i in 2:N
            # Here `next_C` will be used twice on the second iteration
            next_C ~ accum_C + x[i]
            accum_C = next_C
        end
        obs ~ NormalMeanVariance(accum_C, sigma^2)
    end

    @test_throws r"Trying to create duplicate edge.*Make sure that all the arguments to the `~` operator are unique.*" create_model(
        my_model(N = 3, sigma = 1.0)
    ) do model, ctx
        obs = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :obs, 0.0)
        return (obs = obs,)
    end
end

@testitem "Neural network model" setup = [TestUtils] begin
    import GraphPPL: create_model, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions

    using GraphPPL, MacroTools, Static, Distributions

    @model function neural_dot(out, in, w)
        c[1] ~ in[1] * w[1]
        for i in 2:length(in)
            c[i] ~ c[i - 1] + in[i] * w[i]
        end
        out := identity(c[end])
    end

    @model function neuron(in, out)
        local w
        for i in 1:length(in)
            w[i] ~ Normal(0.0, 1.0)
        end
        out ~ neural_dot(in = in, w = w)
    end

    @model function neural_network_layer(in, out, n)
        for i in 1:n
            out[i] ~ neuron(in = in)
        end
    end

    @model function neural_net(in, out)
        h1 ~ neural_network_layer(in = in, n = 10)
        h2 ~ neural_network_layer(in = h1, n = 16)
        out ~ neural_network_layer(in = h2, n = 2)
    end

    model = create_model(neural_net()) do model, ctx
        in = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :in, randn(3))
        out = data_label(model, ctx, VariableNodeCreationOptions(kind = :data, factorized = true), :out, randn(2))
        return (in = in, out = out)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 3 * 10 + 10 * 16 + 16 * 2
    @test length(collect(GraphPPL.filter_variables(as_variable(:in), model))) == 3
    @test length(collect(GraphPPL.filter_variables(as_variable(:out), model))) == 2
end

@testitem "Comparing variables throws warning" setup = [TestUtils] begin
    import GraphPPL: create_model, get_or_create!

    using GraphPPL, MacroTools, Static, Distributions
    @model function test_model(y)
        x ~ Normal(0.0, 1.0)
        if x == 0
            z ~ Normal(0.0, 1.0)
        else
            z ~ Normal(1.0, 1.0)
        end
    end

    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." create_model(
        test_model(y = 1)
    )

    @model function test_model(y)
        x ~ Normal(0.0, 1.0)
        if x > 0
            z ~ Normal(0.0, 1.0)
        else
            z ~ Normal(1.0, 1.0)
        end
    end

    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." create_model(
        test_model(y = 1)
    )
    @model function test_model(y)
        x ~ Normal(0.0, 1.0)
        if x < 0
            z ~ Normal(0.0, 1.0)
        else
            z ~ Normal(1.0, 1.0)
        end
    end

    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." create_model(
        test_model(y = 1)
    )

    @model function test_model(y)
        x ~ Normal(0.0, 1.0)
        if 0 >= x
            z ~ Normal(0.0, 1.0)
        else
            z ~ Normal(1.0, 1.0)
        end
    end

    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." create_model(
        test_model(y = 1)
    )
end

@testitem "Multivariate input to function" setup = [TestUtils] begin
    using GraphPPL
    import GraphPPL: create_model, get_or_create!, data_label

    using GraphPPL, MacroTools, Static, Distributions
    function dot end
    function relu end

    @model function neuron(in, out)
        local w
        for i in 1:(length(in))
            w[i] ~ Normal(0.0, 1.0)
        end
        bias ~ Normal(0.0, 1.0)
        unactivated := dot(in, w) + bias
        out := relu(unactivated)
    end

    @model function neural_network_layer(in, out, n)
        for i in 1:n
            out[i] ~ neuron(in = in)
        end
    end

    @model function neural_net(in, out)
        local softin
        for i in 1:length(in)
            softin[i] ~ Normal(in[i], 1.0)
        end
        h1 ~ neural_network_layer(in = softin, n = 10)
        h2 ~ neural_network_layer(in = h1, n = 16)
        out ~ neural_network_layer(in = h2, n = 2)
    end

    model = create_model(neural_net()) do model, ctx
        in = data_label(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data), :in, rand(3))
        out = data_label(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data), :out, randn(2))
        return (in = in, out = out)
    end
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 253
    @test length(collect(GraphPPL.filter_factors(as_node(dot), model))) == 28
    @test length(collect(GraphPPL.filter_variables(as_variable(:in), model))) == 3
end

@testitem "Constraints over nested models" setup = [TestUtils] begin
    using GraphPPL
    import GraphPPL:
        create_model,
        get_or_create!,
        data_label,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        VariationalConstraintsPlugin,
        PluginsCollection,
        with_plugins,
        has_extra,
        get_extra

    using GraphPPL, MacroTools, Static, Distributions

    @model function inner_model(x, y)
        θ ~ Normal(0.0, 1.0)
        y ~ Normal(x, θ)
    end

    @model function outer_model(y)
        x ~ Normal(0.0, 1.0)
        y ~ inner_model(x = x)
    end

    constraints = @constraints begin
        for q in inner_model
            q(x, y, θ) = MeanField()
        end
    end

    model = create_model(with_plugins(outer_model(), PluginsCollection(VariationalConstraintsPlugin(constraints)))) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, 1.0)
        return (y = y,)
    end

    context = GraphPPL.get_context(model)
    node = GraphPPL.get_factor_node(GraphPPL.get_child(context, inner_model, 1), NormalMeanVariance, 2)
    @test has_extra(GraphPPL.get_factor_data(model, node), :factorization_constraint_indices)
    @test get_extra(GraphPPL.get_factor_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])

    constraints = @constraints begin
        for q in inner_model
            q(x, y, θ) = q(x)q(y)q(θ)
        end
    end

    model = create_model(with_plugins(outer_model(), PluginsCollection(VariationalConstraintsPlugin(constraints)))) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, 1.0)
        return (y = y,)
    end

    context = GraphPPL.get_context(model)
    node = GraphPPL.get_factor_node(GraphPPL.get_child(context, inner_model, 1), NormalMeanVariance, 2)
    @test has_extra(GraphPPL.get_factor_data(model, node), :factorization_constraint_indices)
    @test get_extra(GraphPPL.get_factor_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
end

@testitem "Inference with DataArray" begin
    using Distributions
    using GraphPPL
    import GraphPPL: @model, create_model, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions, variable_neighbors, factor_neighbors

    @model function data_array_model(y)
        σ ~ Gamma(1.0, 1.0)
        for i in 1:10
            y[i + 10] ~ Normal(y[i], σ)
        end
    end

    model = create_model(data_array_model()) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, rand(20))
        return (y = y,)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 10
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) == 20

    y = GraphPPL.get_variable(GraphPPL.get_context(model), :y)

    for i in 1:10
        @test (y[i + 10] ∈ stack(GraphPPL.variable_neighbors.(Ref(model), collect(GraphPPL.factor_neighbors(model, y[i])))))
    end
end

@testitem "Splatting in the `~` operator" begin
    using GraphPPL
    using Distributions
    import GraphPPL: create_model, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions, @model

    @model function splatting_model_1(y)
        a ~ Normal(0.0, 1.0)
        b ~ InverseGamma(1.0, 1.0)
        x = [a, b]
        y ~ Normal(x...)
    end

    @model function splatting_model_2(y)
        a ~ Normal(0.0, 1.0)
        b ~ InverseGamma(1.0, 1.0)
        x = [b]
        y ~ Normal(a, x...)
    end

    @model function splatting_model_3(y)
        a ~ Normal(0.0, 1.0)
        b ~ InverseGamma(1.0, 1.0)
        x = [a]
        y ~ Normal(x..., b)
    end

    @model function splatting_model_4(y)
        a ~ Normal(0.0, 1.0)
        b ~ InverseGamma(1.0, 1.0)
        x_1 = [a]
        x_2 = [b]
        y ~ Normal(x_1..., x_2...)
    end

    for modelfn in [splatting_model_1, splatting_model_2, splatting_model_3, splatting_model_4]
        model = create_model(modelfn()) do model, ctx
            y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, rand())
            return (y = y,)
        end

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
        @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) == 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:a), model))) == 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:b), model))) == 1
        @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) == 0
        context = GraphPPL.get_context(model)
        a = GraphPPL.get_variable(context, :a)
        b = GraphPPL.get_variable(context, :b)
        y = GraphPPL.get_variable(context, :y)
        normal_node = GraphPPL.get_factor_node(context, Normal, 2)
        @test a ∈ GraphPPL.variable_neighbors(model, normal_node)
        @test b ∈ GraphPPL.variable_neighbors(model, normal_node)
        @test y ∈ GraphPPL.variable_neighbors(model, normal_node)
        @test GraphPPL.get_name(GraphPPL.get_edge_data(model, a, normal_node)) == :μ
        @test GraphPPL.get_name(GraphPPL.get_edge_data(model, b, normal_node)) == :σ
        @test GraphPPL.get_name(GraphPPL.get_edge_data(model, y, normal_node)) == :out
    end

    @model function splatting_model_5(y)
        x[1] ~ Normal(0.0, 1.0)
        x[2] ~ InverseGamma(1.0, 1.0)
        y ~ Normal(x...)
    end

    model = create_model(splatting_model_5()) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, rand())
        return (y = y,)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) == 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) == 2
    context = GraphPPL.get_context(model)
    x = GraphPPL.get_variable(context, :x)
    y = GraphPPL.get_variable(context, :y)
    normal_node = GraphPPL.get_factor_node(context, Normal, 2)
    @test x[1] ∈ GraphPPL.variable_neighbors(model, normal_node)
    @test x[2] ∈ GraphPPL.variable_neighbors(model, normal_node)
    @test y ∈ GraphPPL.variable_neighbors(model, normal_node)
    @test GraphPPL.get_name(GraphPPL.get_edge_data(model, x[1], normal_node)) == :μ
    @test GraphPPL.get_name(GraphPPL.get_edge_data(model, x[2], normal_node)) == :σ
    @test GraphPPL.get_name(GraphPPL.get_edge_data(model, y, normal_node)) == :out
end

@testitem "Multiple indices in rhs statement" begin
    using Distributions
    using GraphPPL
    import GraphPPL: @model, create_model, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions, variable_neighbors, factor_neighbors

    @model function multiple_indices(prior_params, y)
        x ~ Normal(prior_params[1][1], prior_params[1][2])
        y ~ Normal(x, 1.0)
    end
    model = create_model(multiple_indices(prior_params = [[1, 2]])) do model, ctx
        y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, rand())
        return (y = y,)
    end

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
    @test length(collect(GraphPPL.filter_variables(as_variable(:y), model))) == 1
    @test length(collect(GraphPPL.filter_variables(as_variable(:x), model))) == 1
end

@testitem "Create empty array" begin
    using Distributions
    using GraphPPL
    import GraphPPL: @model, create_model, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions, variable_neighbors, factor_neighbors

    @model function empty_array_model()
        x = []
        @test isempty(x)
    end

    model = create_model(empty_array_model()) do model, ctx
        return (;)
    end
end

@testitem "Broadcasting with mixed positional and keyword arguments" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model

    using GraphPPL, MacroTools, Static, Distributions

    @model function bc_mixed_sub(out, x, y)
        out ~ Normal(x, y)
    end

    @model function bc_mixed_main()
        local mu
        local sg
        for i in 1:5
            mu[i] ~ Normal(0, 1)
            sg[i] ~ Gamma(1, 1)
        end
        z .~ bc_mixed_sub(mu; y = sg)
        out ~ Normal(z[5], 1)
    end

    # A broadcast mixing positional and keyword arguments now lowers to a well-formed `MixedArguments`,
    # built by slicing the broadcast closure's `args` tuple. Materializing a node from `MixedArguments`
    # is still unsupported (same as for the non-broadcast `~`), but the user gets that stated limitation
    # instead of an opaque `MethodError: no method matching tuple(...)` from the broken lowering.
    @test_throws "MixedArguments not supported" create_model(bc_mixed_main())

    # Keyword-only and positional-only broadcasts are unaffected
    @model function bc_kwargs_only()
        y .~ Normal(fill(0.0, 5), 1.0)
        z .~ Normal(mean = y, var = fill(1.0, 5))
    end
    @test create_model(bc_kwargs_only()) isa GraphPPL.Model
end

@testitem "Multiple anonymous variables in one context should not collapse to a single key" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        create_model,
        get_context,
        children,
        individual_variables,
        get_variables,
        as_variable,
        is_anonymous,
        get_variable_data,
        get_factor_data,
        VariableNameAnonymous

    using GraphPPL, MacroTools, Static, Distributions

    # `x + 1` and `y + 1` each create an anonymous variable inside the same submodel context
    @model function two_anonymous_submodel(z, x, y)
        z ~ Normal(x + 1, y + 1)
    end

    @model function two_anonymous_outer()
        a ~ Normal(0, 1)
        b ~ Normal(0, 1)
        z ~ two_anonymous_submodel(x = a, y = b)
    end

    model = create_model(two_anonymous_outer())
    context = get_context(model)
    inner_context = first(values(children(context)))

    # Both anonymous variables exist as distinct vertices in the graph ...
    anonymous_in_graph = length(collect(GraphPPL.filter_variables(as_variable(VariableNameAnonymous), model)))
    @test anonymous_in_graph === 2

    # ... and both must be reachable through the context registry, not just the last one
    anonymous_keys = filter(key -> startswith(String(key), String(VariableNameAnonymous)), collect(keys(individual_variables(inner_context))))
    @test length(anonymous_keys) === anonymous_in_graph
    @test length(unique(anonymous_keys)) === anonymous_in_graph

    # The node property `name` is untouched, so `is_anonymous` keeps working
    @test length(collect(filter(v -> is_anonymous(get_variable_data(model, v)), collect(get_variables(model))))) === 2
end

@testitem "Mixed positional and keyword arguments in the comma form `f(a, b = c)`" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_context, get_factors, get_variables

    using GraphPPL, MacroTools, Static, Distributions

    # `f(a, b = c)` and `f(a; b = c)` are the same call in Julia, but the comma form used to leave
    # the keyword among the positional arguments, so the generated code contained a tuple literal
    # with a `:kw` node in it and the model failed to even macro-expand:
    #   syntax: invalid named tuple element ...
    # The contract asserted here is that the two spellings are now indistinguishable.
    mixed_det(a; s) = a + s
    GraphPPL.get_node_behaviour(::TestUtils.TestGraphPPLStrategy, ::typeof(mixed_det)) = GraphPPL.Deterministic()

    # A nested deterministic call over constants is evaluated directly, so mixed arguments
    # genuinely work here. This is the shape reported in the original issue.
    @model function anon_comma()
        x ~ NormalMeanVariance(mixed_det(1.0, s = 2.0), 1.0)
    end

    @model function anon_semicolon()
        x ~ NormalMeanVariance(mixed_det(1.0; s = 2.0), 1.0)
    end

    model_comma = create_model(anon_comma())
    model_semicolon = create_model(anon_semicolon())
    @test model_comma isa GraphPPL.Model
    @test length(collect(get_factors(model_comma))) === length(collect(get_factors(model_semicolon)))
    @test length(collect(get_variables(model_comma))) === length(collect(get_variables(model_semicolon)))

    # A node that has to be materialized still cannot take both, but the comma form now reaches
    # that stated limitation instead of failing as invalid syntax, exactly like the semicolon form
    @model function materialized_comma()
        x ~ NormalMeanVariance(0, var = 1)
    end

    @model function materialized_semicolon()
        x ~ NormalMeanVariance(0; var = 1)
    end

    @test_throws "MixedArguments not supported" create_model(materialized_comma())
    @test_throws "cannot be called with both positional and keyword arguments" create_model(materialized_comma())
    @test_throws "MixedArguments not supported" create_model(materialized_semicolon())

    # `:=` takes the same path and must agree as well
    @model function deterministic_comma()
        y ~ NormalMeanVariance(0, 1)
        z := mixed_det(y, s = 3.0)
        x ~ NormalMeanVariance(z, 1.0)
    end

    @model function deterministic_semicolon()
        y ~ NormalMeanVariance(0, 1)
        z := mixed_det(y; s = 3.0)
        x ~ NormalMeanVariance(z, 1.0)
    end

    @test_throws "MixedArguments not supported" create_model(deterministic_comma())
    @test_throws "MixedArguments not supported" create_model(deterministic_semicolon())
end

@testitem "A `local x ~ ...` statement creates a new variable each time" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_context, has_variable, factor_neighbors

    # 4.x had `gensym(model, name)` for this statement. It was removed in 2024 (4d79f27), so the statement threw a `MethodError`.
    TestUtils.@model function local_in_loop()
        for i in 1:3
            local x ~ Normal(0, 1)
            y[i] ~ Normal(x, 1)
        end
    end

    model = create_model(local_in_loop())
    ctx = get_context(model)

    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 6
    locals = collect(GraphPPL.filter_variables(as_variable(:x), model))
    @test length(unique(locals)) == 3
    @test !has_variable(ctx, :x)
    # each `y[i]` depends on its own `x`
    for x in locals
        @test length(collect(factor_neighbors(model, x))) == 2
    end
end

@testitem "A `local x .~ ...` statement creates new variables each time" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_context, has_variable, factor_neighbors

    # Before, the statement lost its `local`, so each step added one more prior to the same `x`
    TestUtils.@model function local_broadcast_once()
        for i in 1:3
            local x .~ Normal(mean = zeros(2), var = 1)
            y[i] ~ Normal(x[1], x[2])
        end
    end

    model = create_model(local_broadcast_once())
    locals = collect(GraphPPL.filter_variables(as_variable(:x), model))
    @test length(unique(locals)) == 6
    @test !has_variable(get_context(model), :x)
    @test length(collect(GraphPPL.get_factors(model))) == 9
    # one prior and one `y[i]`
    for x in locals
        @test length(collect(factor_neighbors(model, x))) == 2
    end

    # The variable of the same name outside of the loop is another variable
    TestUtils.@model function local_broadcast_and_outer()
        x .~ Normal(zeros(2), 1)
        for i in 1:3
            local x .~ Normal(zeros(2), 1)
            y[i] ~ Normal(x[1], x[2])
        end
    end
    model = create_model(local_broadcast_and_outer())
    @test length(unique(collect(GraphPPL.filter_variables(as_variable(:x), model)))) == 8

    # After the loop `x` is the outer variable again, for both forms of the statement
    TestUtils.@model function outer_after_loop()
        x .~ Normal(zeros(2), 1)
        w ~ Normal(0, 1)
        for i in 1:3
            local x .~ Normal(zeros(2), 1)
            local w ~ Normal(0, 1)
            y[i] ~ Normal(x[1], w)
        end
        z ~ Normal(x[1], w)
    end
    model = create_model(outer_after_loop())
    ctx = get_context(model)
    @test has_variable(ctx, :x) && has_variable(ctx, :w)
    # the prior and `z`
    @test length(collect(factor_neighbors(model, GraphPPL.get_variable(ctx, :x)[1]))) == 2
    @test length(collect(factor_neighbors(model, GraphPPL.get_variable(ctx, :x)[2]))) == 1
    @test length(collect(factor_neighbors(model, GraphPPL.get_variable(ctx, :w)))) == 2

    # Scalars have no axes
    TestUtils.@model function local_broadcast_scalar()
        local x .~ Normal(0, 1)
        y ~ Normal(x, 1)
    end
    @test_throws "Cannot broadcast scalar inputs" create_model(local_broadcast_scalar())
end

@testitem "A number on the left side of `~` gives a clear error" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, data_label, VariableNodeCreationOptions

    TestUtils.@model function number_on_lhs(y)
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
    end

    # 4.9 gave a `MethodError` (no `make_node!` method for a `Float64` left side)
    @test_throws "but it must be a variable of the model" create_model(number_on_lhs(y = 1.0))
    @test_throws "create it with `data_label`" create_model(number_on_lhs(y = 1.0))

    # The advice of the error message works
    model = create_model(number_on_lhs()) do model, ctx
        return (; y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, 1.0))
    end
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 2
end

@testitem "The duplicate edge error names the variable and the factor (as in 4.9)" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model

    @model function duplicate_named(n)
        local x
        for i in 1:n
            x[i] ~ Normal(0, 1)
        end
        y ~ Normal(x[2], x[2])
    end

    err = try
        create_model(duplicate_named(n = 3))
        nothing
    catch e
        e
    end
    @test err isa GraphPPL.ModelError && err.cause isa ErrorException
    @test occursin("variable `x[2]`", err.message)
    # The test strategy maps `Normal` to `NormalMeanVariance`
    @test occursin(r"factor node `[^`]*NormalMeanVariance`", err.message)
    @test !occursin("VariableNodeLabel", err.message)
    @test !occursin("FactorNodeLabel", err.message)
end

@testitem "A data argument works with `axes(y, d)` and `lastindex(y, d)`" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, data_label, VariableNodeCreationOptions

    @model function axes_of_data(y)
        local x
        for j in axes(y, 2)
            x[j] ~ Normal(0, 1)
            y[1, j] ~ Normal(x[j], 1)
        end
        for j in 1:lastindex(y, 2)
            y[2, j] ~ Normal(x[j], 1)
        end
    end

    model = create_model(axes_of_data()) do model, ctx
        return (; y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, rand(2, 3)),)
    end
    @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) == 9
end
