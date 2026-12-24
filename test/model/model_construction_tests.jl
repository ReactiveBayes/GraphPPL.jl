@testitem "model constructor" setup = [TestUtils] begin
    import GraphPPL: create_model, Model

    @test typeof(TestUtils.create_test_model()) <: Model

    @test_throws MethodError Model()
end

@testitem "create_test_model()" setup = [TestUtils] begin
    import GraphPPL: create_model, Model, num_variables, num_factors, num_edges

    model = TestUtils.create_test_model()
    @test typeof(model) <: Model && (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 0 && GraphPPL.num_edges(model) == 0

    @test_throws MethodError TestUtils.create_test_model(:x, :y, :z)
end

@testitem "Using an empty slot of a sparse vector variable throws" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, get_context, get_variable

    @model function sparse_vector_model()
        x[1] ~ Normal(0, 1)
        x[3] ~ Normal(0, 1)
        y ~ Normal(x[2], 1)
    end

    # As in 4.9: an `UndefRefError` before the `Normal` factor of `y` is created.
    @test_throws UndefRefError create_model(sparse_vector_model())

    @model function sparse_vector_model_ok()
        x[1] ~ Normal(0, 1)
        x[3] ~ Normal(0, 1)
    end
    model = create_model(sparse_vector_model_ok())
    context = get_context(model)
    @test_throws UndefRefError get_variable(context, :x, 2)
    @test get_variable(context, :x, 3) isa GraphPPL.VariableNodeLabel
end

@testitem "A failed statement with an empty slot adds no factor" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: num_factors, add_toplevel_model!

    @model function sparse_then_use(n)
        x[1] ~ Normal(0, 1)
        x[3] ~ Normal(0, 1)
        y ~ Normal(x[n], 1)
    end

    model = TestUtils.create_test_model()
    @test_throws UndefRefError add_toplevel_model!(model, sparse_then_use, (n = 2,))
    # Only the two priors of `x[1]` and `x[3]`, no `Normal` factor for `y`.
    @test num_factors(model) == 2
end
