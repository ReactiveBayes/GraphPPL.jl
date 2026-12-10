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
