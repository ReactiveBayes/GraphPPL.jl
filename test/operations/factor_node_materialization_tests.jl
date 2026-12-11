@testitem "Factor node materialization: add_atomic_factor_node!" setup = [TestUtils] begin
    import GraphPPL:
        Context,
        create_model,
        get_context,
        add_atomic_factor_node!,
        EmptyFactorNodeCreationOptions,
        num_variables,
        num_factors,
        get_factors,
        get_factor_data

    model = TestUtils.create_test_model()
    context = get_context(model)
    options = EmptyFactorNodeCreationOptions

    # (1) Add first factor node with sum functional form
    fform1 = sum
    initial_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))

    @test isempty(TestUtils.factors_of(context, fform1))  # Should not exist initially

    label1, nodedata1 = add_atomic_factor_node!(model, context, options, fform1)

    # Test return values are valid
    @test label1 !== nothing
    @test label1 isa GraphPPL.FactorNodeLabel
    @test nodedata1 !== nothing

    # Test model node count increased by 1
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 1

    # Test context now has this factor type
    @test !isempty(TestUtils.factors_of(context, fform1))
    @test length(TestUtils.factors_of(context, fform1)) == 1
    @test TestUtils.factors_of(context, fform1)[1] == label1

    # Test we can retrieve factor data from model
    retrieved_data1 = get_factor_data(model, label1)
    @test typeof(retrieved_data1) == typeof(nodedata1)

    # (2) Add second factor node with same functional form (sum)
    label2, nodedata2 = add_atomic_factor_node!(model, context, options, fform1)

    # Test labels are unique
    @test label2 != label1

    # Test model node count increased by 1 again
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 2

    # Test context now has 2 factors of this type
    @test !isempty(TestUtils.factors_of(context, fform1))
    @test length(TestUtils.factors_of(context, fform1)) == 2
    @test label1 in TestUtils.factors_of(context, fform1)
    @test label2 in TestUtils.factors_of(context, fform1)

    # (3) Add third factor node with different functional form
    fform2 = prod
    @test isempty(TestUtils.factors_of(context, fform2))  # Should not exist initially

    label3, nodedata3 = add_atomic_factor_node!(model, context, options, fform2)

    # Test model node count increased by 1 again
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3

    # Test old results for fform1 stay the same
    @test length(TestUtils.factors_of(context, fform1)) == 2
    @test label1 in TestUtils.factors_of(context, fform1)
    @test label2 in TestUtils.factors_of(context, fform1)

    # Test context has new field with new functional form
    @test !isempty(TestUtils.factors_of(context, fform2))
    @test length(TestUtils.factors_of(context, fform2)) == 1
    @test TestUtils.factors_of(context, fform2)[1] == label3

    # Test all factors are in the model
    all_factors = collect(get_factors(model))
    @test length(all_factors) == 3
    @test label1 in all_factors
    @test label2 in all_factors
    @test label3 in all_factors
end

@testitem "Factor node materialization: connect_interface!" setup = [TestUtils] begin
    import GraphPPL:
        Context,
        create_model,
        get_context,
        add_atomic_factor_node!,
        EmptyFactorNodeCreationOptions,
        add_variable!,
        new_variable_data,
        connect_interface!,
        new_edge_data,
        has_edge,
        get_edge_data,
        num_edges

    model = TestUtils.create_test_model()
    context = get_context(model)
    options = EmptyFactorNodeCreationOptions

    # Create variables and factors for testing edges
    var_data1 = new_variable_data(model, context; name = :x, index = 1)
    var_label1 = add_variable!(model, var_data1, GraphPPL.EmptyVariableNodeCreationOptions)
    var_data2 = new_variable_data(model, context; name = :y, index = 2)
    var_label2 = add_variable!(model, var_data2, GraphPPL.EmptyVariableNodeCreationOptions)

    factor_label1, _ = add_atomic_factor_node!(model, context, options, sum)
    factor_label2, _ = add_atomic_factor_node!(model, context, options, prod)

    # (1) Add first edge between var1 and factor1
    initial_edge_count = GraphPPL.num_edges(model)
    @test !has_edge(model, var_label1, factor_label1)  # Should not exist initially

    edge_data1 = new_edge_data(model, :input1, 1)
    edge_added = connect_interface!(model, factor_label1, var_label1, :input1, 1)
    @test_throws ErrorException connect_interface!(model, factor_label1, var_label1, :input1, 1) # Should throw error because edge already exists

    # Test edge was successfully added
    @test GraphPPL.num_edges(model) == initial_edge_count + 1
    @test has_edge(model, var_label1, factor_label1)

    # Test we can retrieve edge data
    retrieved_edge_data1 = get_edge_data(model, var_label1, factor_label1)
    @test typeof(retrieved_edge_data1) == typeof(edge_data1)

    # (2) Add second edge from same variable to different factor
    @test !has_edge(model, var_label1, factor_label2)  # Should not exist initially

    edge_data2 = new_edge_data(model, :input2, 1)
    edge_added2 = connect_interface!(model, factor_label2, var_label1, :input2, 1)

    # Test second edge was added successfully  
    @test edge_added2 == true
    @test GraphPPL.num_edges(model) == initial_edge_count + 2
    @test has_edge(model, var_label1, factor_label2)

    # Test first edge still exists
    @test has_edge(model, var_label1, factor_label1)

    # Test we can retrieve both edge data
    retrieved_edge_data2 = get_edge_data(model, var_label1, factor_label2)
    @test typeof(retrieved_edge_data2) == typeof(edge_data2)

    # (3) Add third edge from different variable to existing factor
    @test !has_edge(model, var_label2, factor_label1)  # Should not exist initially

    edge_data3 = new_edge_data(model, :input3, 2)
    edge_added3 = connect_interface!(model, factor_label1, var_label2, :input3, 2)

    # Test third edge was added successfully
    @test edge_added3 == true
    @test GraphPPL.num_edges(model) == initial_edge_count + 3
    @test has_edge(model, var_label2, factor_label1)

    # Test all previous edges still exist
    @test has_edge(model, var_label1, factor_label1)
    @test has_edge(model, var_label1, factor_label2)

    # Test we can retrieve all edge data independently
    retrieved_edge_data3 = get_edge_data(model, var_label2, factor_label1)
    @test typeof(retrieved_edge_data3) == typeof(edge_data3)

    # Verify edge data is independent (not shared references)
    @test retrieved_edge_data1 !== retrieved_edge_data2
    @test retrieved_edge_data2 !== retrieved_edge_data3
    @test retrieved_edge_data1 !== retrieved_edge_data3
end

@testitem "Factor node materialization: materialize_factor_node!" setup = [TestUtils] begin
    import GraphPPL:
        Context,
        create_model,
        get_context,
        materialize_factor_node!,
        EmptyFactorNodeCreationOptions,
        add_variable!,
        new_variable_data,
        num_variables,
        num_factors,
        num_edges,
        has_edge,
        get_edge_data,
        get_factor_data

    model = TestUtils.create_test_model()
    context = get_context(model)
    options = EmptyFactorNodeCreationOptions

    # Create variables for testing
    var_data1 = new_variable_data(model, context; name = :x, index = 1)
    var_label1 = add_variable!(model, var_data1, GraphPPL.EmptyVariableNodeCreationOptions)
    var_data2 = new_variable_data(model, context; name = :y, index = 2)
    var_label2 = add_variable!(model, var_data2, GraphPPL.EmptyVariableNodeCreationOptions)
    var_data3 = new_variable_data(model, context; name = :z, index = 3)
    var_label3 = add_variable!(model, var_data3, GraphPPL.EmptyVariableNodeCreationOptions)

    # (1) Materialize factor node with single interface
    fform1 = sum
    interfaces1 = (input = var_label1,)
    initial_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))
    initial_edge_count = GraphPPL.num_edges(model)

    @test isempty(TestUtils.factors_of(context, fform1))  # Should not exist initially

    factor_label1, factor_data1 = materialize_factor_node!(model, context, options, fform1, interfaces1)

    # Test factor node was created
    @test factor_label1 !== nothing
    @test factor_label1 isa GraphPPL.FactorNodeLabel
    @test factor_data1 !== nothing
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 1
    @test !isempty(TestUtils.factors_of(context, fform1))
    @test TestUtils.factors_of(context, fform1)[1] == factor_label1

    # Test edge was created
    @test GraphPPL.num_edges(model) == initial_edge_count + 1
    @test has_edge(model, var_label1, factor_label1)

    # Test we can retrieve both factor and edge data
    retrieved_factor_data1 = get_factor_data(model, factor_label1)
    @test typeof(retrieved_factor_data1) == typeof(factor_data1)
    edge_data1 = get_edge_data(model, var_label1, factor_label1)
    @test edge_data1 !== nothing

    # (2) Materialize factor node with multiple interfaces  
    fform2 = prod
    interfaces2 = (left = var_label2, right = var_label3)

    @test isempty(TestUtils.factors_of(context, fform2))  # Should not exist initially

    factor_label2, factor_data2 = materialize_factor_node!(model, context, options, fform2, interfaces2)

    # Test factor node was created
    @test factor_label2 !== nothing
    @test factor_label2 != factor_label1  # Should be unique
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 2
    @test !isempty(TestUtils.factors_of(context, fform2))
    @test TestUtils.factors_of(context, fform2)[1] == factor_label2

    # Test multiple edges were created
    @test GraphPPL.num_edges(model) == initial_edge_count + 3  # 1 from first + 2 from second
    @test has_edge(model, var_label2, factor_label2)
    @test has_edge(model, var_label3, factor_label2)

    # Test first factor and its edge still exist
    @test !isempty(TestUtils.factors_of(context, fform1))
    @test has_edge(model, var_label1, factor_label1)

    # (3) Materialize another factor with same functional form but different interfaces
    interfaces3 = (value = var_label1,)  # Reuse var_label1 but with different interface name

    factor_label3, factor_data3 = materialize_factor_node!(model, context, options, fform1, interfaces3)

    # Test new factor was created with same functional form
    @test factor_label3 !== nothing
    @test factor_label3 != factor_label1
    @test factor_label3 != factor_label2
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3

    # Test context now has 2 factors of fform1 type
    @test length(TestUtils.factors_of(context, fform1)) == 2
    @test factor_label1 in TestUtils.factors_of(context, fform1)
    @test factor_label3 in TestUtils.factors_of(context, fform1)

    # Test new edge was created
    @test GraphPPL.num_edges(model) == initial_edge_count + 4  # 1 + 2 + 1
    @test has_edge(model, var_label1, factor_label3)

    # Test all previous connections still exist
    @test has_edge(model, var_label1, factor_label1)
    @test has_edge(model, var_label2, factor_label2)
    @test has_edge(model, var_label3, factor_label2)

    # Test edge data can be retrieved for all connections
    edge_data1_new = get_edge_data(model, var_label1, factor_label1)
    edge_data2_left = get_edge_data(model, var_label2, factor_label2)
    edge_data2_right = get_edge_data(model, var_label3, factor_label2)
    edge_data3_new = get_edge_data(model, var_label1, factor_label3)

    # All edge data should be independent
    @test edge_data1_new !== edge_data2_left
    @test edge_data1_new !== edge_data2_right
    @test edge_data1_new !== edge_data3_new
    @test edge_data2_left !== edge_data2_right
end

@testitem "Factor node materialization: plugin interface" setup = [TestUtils, MockPluginModule] begin
    import GraphPPL:
        Context,
        create_model,
        get_context,
        add_atomic_factor_node!,
        EmptyFactorNodeCreationOptions,
        num_variables,
        num_factors,
        get_factors,
        get_factor_data,
        PluginsCollection

    model = TestUtils.create_test_model(plugins = PluginsCollection((MockPluginModule.MockPlugin(),)))
    context = get_context(model)
    options = EmptyFactorNodeCreationOptions

    # (1) Add first factor node with sum functional form
    fform1 = sum

    label1, nodedata1 = add_atomic_factor_node!(model, context, options, fform1)
    @test GraphPPL.get_extra(nodedata1, :mock_plugin) == true
end
@testitem "is_node_label does not visit the elements of arrays of numbers" setup = [TestUtils] begin
    # main, commit ae5afda (graph_engine_tests.jl), with the names of 5.0
    import GraphPPL: get_context, get_or_create!, is_node_label, contains_node_label, False

    # An array whose elements must not be read, as one traced by a compiler
    struct UnreadableVector <: AbstractVector{Float64} end
    Base.size(::UnreadableVector) = (2,)
    Base.getindex(::UnreadableVector, i::Int) = error("the elements of this array must not be read")
    Base.iterate(::UnreadableVector, state...) = error("the elements of this array must not be read")

    @test !is_node_label(UnreadableVector())
    @test !is_node_label([UnreadableVector(), UnreadableVector()])
    @test contains_node_label((UnreadableVector(), 1.0)) === False()
    @test !is_node_label([1.0, 2.0])
    @test !is_node_label([[1.0], [2.0]])

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    x = get_or_create!(model, ctx, :x, nothing)
    @test is_node_label([x])
    @test is_node_label(Any[1.0, x])
    @test !is_node_label(Any[1.0, 2.0])
end

# main: test/graph_engine_tests.jl, with the names of 5.0. Main's "add_composite_factor_node!" is not ported:
# `create_child_context` registers the child context (test/context/context_tests.jl).

@testitem "add_atomic_factor_node!" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: add_atomic_factor_node!, get_or_create!, get_context, get_factor_data, get_functional_form
    import GraphPPL: VariableNodeCreationOptions, FactorNodeCreationOptions, has_extra, get_extra, set_extra!

    # 4.9 used the `MetaPlugin` for test 3. This plugin does the same: it copies the `meta` option to the node data.
    struct CopyMetaOptionPlugin <: GraphPPL.AbstractPlugin end
    GraphPPL.factor_fields(::Type{CopyMetaOptionPlugin}) = @NamedTuple{meta::Any}
    function GraphPPL.on_factor!(::CopyMetaOptionPlugin, model, label, options)
        haskey(options, :meta) && set_extra!(get_factor_data(model, label), :meta, options[:meta])
        return nothing
    end

    # Test 1: Add an atomic factor node to the model
    model = TestUtils.create_test_model(plugins = GraphPPL.PluginsCollection(CopyMetaOptionPlugin()))
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
    node_id, node_data = add_atomic_factor_node!(model, ctx, options, sum)
    @test get_factor_data(model, node_id) === node_data
    @test GraphPPL.num_variables(model) + GraphPPL.num_factors(model) == 2 && get_functional_form(node_data) === sum

    # Test 2: Add a second atomic factor node to the model with the same name and assert they are different
    node_id2, node_data2 = add_atomic_factor_node!(model, ctx, options, sum)
    @test get_factor_data(model, node_id2) === node_data2
    @test node_id2 != node_id
    @test GraphPPL.num_variables(model) + GraphPPL.num_factors(model) == 3 && get_functional_form(node_data2) === sum

    # Test 3: Add an atomic factor node with options
    options = FactorNodeCreationOptions((; meta = true,))
    node_id, node_data = add_atomic_factor_node!(model, ctx, options, sum)
    @test get_factor_data(model, node_id) === node_data
    @test GraphPPL.num_variables(model) + GraphPPL.num_factors(model) == 4 && get_functional_form(node_data) === sum
    @test has_extra(node_data, :meta)
    @test get_extra(node_data, :meta) == true

    # Test 4: Test that creating a node with an instantiated object is supported
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    prior = Normal(0, 1)
    node_id, node_data = add_atomic_factor_node!(model, ctx, options, prior)
    @test get_factor_data(model, node_id) === node_data
    @test GraphPPL.num_variables(model) + GraphPPL.num_factors(model) == 1 && get_functional_form(node_data) == Normal(0, 1)
end

@testitem "connect_interface!(::Model, ::FactorNodeLabel, ::VariableNodeLabel, ::Symbol)" setup = [TestUtils] begin
    import GraphPPL: get_context, connect_interface!, get_or_create!, FactorNodeCreationOptions, add_atomic_factor_node!

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref, xdata = add_atomic_factor_node!(model, ctx, options, sum)
    y = get_or_create!(model, ctx, :y, nothing)

    connect_interface!(model, xref, y, :interface)

    @test GraphPPL.num_edges(model) == 1

    @test_throws MethodError connect_interface!(model, xref, y, 123)
end

@testitem "connect_interface!(::Model, ::FactorNodeLabel, ::Vector{VariableNodeLabel}, ::Symbol)" setup = [TestUtils] begin
    import GraphPPL: get_context, connect_interface!, get_or_create!, FactorNodeCreationOptions, add_atomic_factor_node!, get_edge_data, get_name, get_index

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    y = get_or_create!(model, ctx, :y, nothing)

    variables = [get_or_create!(model, ctx, i, nothing) for i in [:a, :b, :c]]
    xref, xdata = add_atomic_factor_node!(model, ctx, options, sum)
    connect_interface!(model, xref, variables, :interface)

    @test GraphPPL.num_edges(model) == 3
    # 4.9: the edge label is `EdgeLabel(:interface, 1)`
    @test get_name(get_edge_data(model, variables[1], xref)) === :interface
    @test get_index(get_edge_data(model, variables[1], xref)) == 1
    @test [get_index(get_edge_data(model, v, xref)) for v in variables] == [1, 2, 3]
end
