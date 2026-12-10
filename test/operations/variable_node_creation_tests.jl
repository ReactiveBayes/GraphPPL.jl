@testitem "Variable node creation: add_variable_node!" setup = [TestUtils] begin
    import GraphPPL:
        Context,
        create_model,
        get_context,
        add_variable_node!,
        num_variables,
        num_factors,
        has_variable,
        get_variable,
        get_variable_data

    model = TestUtils.create_test_model()
    context = get_context(model)

    # (1) Add first individual variable node
    name1 = :x
    initial_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))

    @test !has_variable(context, name1)  # Should not exist initially

    label1 = add_variable_node!(model, context, GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindRandom), name1, nothing)

    # Test variable was created in model
    @test label1 !== nothing
    @test label1 isa GraphPPL.VariableNodeLabel
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 1

    # Test variable was added to context
    @test has_variable(context, name1)
    @test get_variable(context, name1) == label1

    # Test we can retrieve variable data from model
    var_data1 = get_variable_data(model, label1)
    @test var_data1 !== nothing

    # (2) Add second individual variable with different kind
    name2 = :y
    value2 = 42.0

    @test !has_variable(context, name2)  # Should not exist initially

    label2 = add_variable_node!(model, context, GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindConstant, value = value2), name2, nothing)

    # Test second variable was created
    @test label2 !== nothing
    @test label2 != label1  # Should be unique
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 2

    # Test both variables exist in context
    @test has_variable(context, name1)
    @test has_variable(context, name2)
    @test get_variable(context, name1) == label1
    @test get_variable(context, name2) == label2

    # (3) Add indexed variable (vector-like)
    name3 = :z
    index3 = 1

    @test !has_variable(context, name3, index3)  # Should not exist initially

    label3 = add_variable_node!(model, context, GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindRandom), name3, index3)

    # Test indexed variable was created
    @test label3 !== nothing
    @test label3 != label1 && label3 != label2
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3

    # Test indexed variable exists in context
    @test has_variable(context, name3, index3)
    @test get_variable(context, name3, index3) == label3

    # Test that individual variables still exist
    @test has_variable(context, name1)
    @test has_variable(context, name2)
    @test get_variable(context, name1) == label1
    @test get_variable(context, name2) == label2
end

@testitem "Variable node creation: get_or_create!" setup = [TestUtils] begin
    import GraphPPL: Context, create_model, get_context, get_or_create!, num_variables, num_factors, has_variable, get_variable

    model = TestUtils.create_test_model()
    context = get_context(model)

    # (1) Create new individual variable
    name1 = :a
    initial_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))

    @test !has_variable(context, name1)  # Should not exist initially

    var1 = get_or_create!(model, context, name1, nothing)

    # Test variable was created
    @test var1 !== nothing
    @test typeof(var1).name.name == :VariableNodeLabel
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 1
    @test has_variable(context, name1)
    @test get_variable(context, name1) == var1

    # (2) Get existing variable (should not create new one)
    var1_again = get_or_create!(model, context, name1, nothing)

    # Test same variable was returned
    @test var1_again == var1  # Should be identical
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 1  # No new node created
    @test has_variable(context, name1)

    # (3) Create indexed variables
    name2 = :b
    index1 = 1
    index2 = 2

    @test !has_variable(context, name2, index1)
    @test !has_variable(context, name2, index2)

    # As in 4.9, `get_or_create!` with an index returns the collection
    var2_1 = get_or_create!(model, context, name2, index1)[index1]
    var2_2 = get_or_create!(model, context, name2, index2)[index2]

    # Test indexed variables were created
    @test var2_1 !== nothing
    @test var2_2 !== nothing
    @test var2_1 != var2_2  # Should be different variables
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3
    @test has_variable(context, name2, index1)
    @test has_variable(context, name2, index2)
    @test get_variable(context, name2, index1) == var2_1
    @test get_variable(context, name2, index2) == var2_2

    # (4) Get existing indexed variable (should not create new one)
    var2_1_again = get_or_create!(model, context, name2, index1)[index1]

    # Test same variable was returned
    @test var2_1_again == var2_1
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3  # No new node created

    # Test first variable still exists
    @test has_variable(context, name1)
    @test get_variable(context, name1) == var1
end

@testitem "Variable node creation: get_or_create! with ranges" setup = [TestUtils] begin
    import GraphPPL: Context, create_model, get_context, get_or_create!, num_variables, num_factors, has_variable, get_variable

    model = TestUtils.create_test_model()
    context = get_context(model)

    # (1) Create variables with range
    name1 = :vec
    range1 = 1:3
    initial_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))

    # Test none exist initially
    @test !has_variable(context, name1, 1)
    @test !has_variable(context, name1, 2)
    @test !has_variable(context, name1, 3)

    first_var = get_or_create!(model, context, name1, range1)

    # Test all variables in range were created
    @test first_var !== nothing
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3  # 3 variables created
    @test has_variable(context, name1, 1)
    @test has_variable(context, name1, 2)
    @test has_variable(context, name1, 3)

    # Test first variable is returned
    @test get_variable(context, name1, 1) == first_var[1]  # 4.9: the collection

    # Test all variables are unique
    var1 = get_variable(context, name1, 1)
    var2 = get_variable(context, name1, 2)
    var3 = get_variable(context, name1, 3)
    @test var1 != var2
    @test var2 != var3
    @test var1 != var3

    # (2) Create tensor variables with multiple ranges
    name2 = :tensor
    range2_1 = 1:2
    range2_2 = 1:2

    # Test none exist initially
    @test !has_variable(context, name2, (1, 1))
    @test !has_variable(context, name2, (1, 2))
    @test !has_variable(context, name2, (2, 1))
    @test !has_variable(context, name2, (2, 2))

    first_tensor_var = get_or_create!(model, context, name2, range2_1, range2_2)

    # Test all tensor variables were created (2x2 = 4 variables)
    @test first_tensor_var !== nothing
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 3 + 4  # Previous 3 + new 4
    @test has_variable(context, name2, (1, 1))
    @test has_variable(context, name2, (1, 2))
    @test has_variable(context, name2, (2, 1))
    @test has_variable(context, name2, (2, 2))

    # Test first variable is returned
    @test get_variable(context, name2, (1, 1)) == first_tensor_var[1, 1]  # 4.9: the collection

    # Test all tensor variables are unique
    tensor_vars = [get_variable(context, name2, (i, j)) for i in 1:2, j in 1:2]
    @test length(unique(tensor_vars)) == 4  # All should be unique

    # Test vector variables still exist
    @test has_variable(context, name1, 1)
    @test has_variable(context, name1, 2)
    @test has_variable(context, name1, 3)
end

@testitem "Variable node creation: get_if_created" setup = [TestUtils] begin
    import GraphPPL: Context, create_model, get_context, get_if_created, add_variable_node!, num_variables, num_factors, ProxyLabel

    model = TestUtils.create_test_model()
    context = get_context(model)

    # (1) Test with existing VariableNodeLabel (should return as-is)
    name1 = :existing
    existing_label = add_variable_node!(model, context, GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindRandom), name1, nothing)
    initial_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))

    result1 = get_if_created(model, context, existing_label)

    # Test existing label is returned unchanged
    @test result1 == existing_label
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count  # No new nodes created

    # (2) Test with raw value (should create constant node)
    raw_value = 3.14

    result2 = get_if_created(model, context, raw_value)

    # Test constant node was created
    @test result2 !== nothing
    @test result2 isa GraphPPL.VariableNodeLabel
    @test result2 != existing_label  # Should be different
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 1

    # (3) Test with collection of labels (should map over elements)
    name3 = :another
    label3 = add_variable_node!(model, context, GraphPPL.VariableNodeCreationOptions(kind = GraphPPL.VariableKindRandom), name3, nothing)

    collection = [existing_label, label3]
    result3 = get_if_created(model, context, collection)

    # Test collection is mapped correctly
    @test typeof(result3) <: AbstractArray
    @test length(result3) == 2
    @test result3[1] == existing_label
    @test result3[2] == label3
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == initial_node_count + 2  # Only one constant from previous test

    # (4) Test with an array of numbers: as in 4.9, one constant node holds the array
    raw_values = [1, 2, 3]
    current_node_count = (GraphPPL.num_variables(model) + GraphPPL.num_factors(model))

    result4 = get_if_created(model, context, raw_values)

    @test result4 isa GraphPPL.VariableNodeLabel
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == current_node_count + 1
    @test GraphPPL.is_constant(GraphPPL.get_variable_data(model, result4))
    @test GraphPPL.get_value(GraphPPL.get_variable_data(model, result4)) == [1, 2, 3]

    # Test original variables still exist and unchanged
    @test result1 == existing_label
    @test result3[1] == existing_label
    @test result3[2] == label3
end
@testitem "add_variable_node!" setup = [TestUtils] begin
    # main: test/graph_engine_tests.jl, with the context functions of context.md
    import GraphPPL: add_variable_node!, get_context, VariableNodeLabel, ResizableArray, VariableNodeCreationOptions
    import GraphPPL: get_variable_data, is_constant, get_value, has_variable, get_variable, individual_variables

    nodes(model) = GraphPPL.num_variables(model) + GraphPPL.num_factors(model)

    # Test 1: simple add variable to model
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    node_id = add_variable_node!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
    @test nodes(model) == 1 && haskey(individual_variables(ctx), :x) && individual_variables(ctx)[:x] == node_id

    # Test 2: Add second variable to model
    add_variable_node!(model, ctx, VariableNodeCreationOptions(), :y, nothing)
    @test nodes(model) == 2 && has_variable(ctx, :y)

    # Test 3: Check that adding an integer variable throws a MethodError
    @test_throws MethodError add_variable_node!(model, ctx, VariableNodeCreationOptions(), 1)
    @test_throws MethodError add_variable_node!(model, ctx, VariableNodeCreationOptions(), 1, 1)

    # Test 4: Add a vector variable to the model
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    node_id = add_variable_node!(model, ctx, VariableNodeCreationOptions(), :x, 2)
    @test nodes(model) == 1 && has_variable(ctx, :x) && get_variable(ctx, :x)[2] == node_id && length(get_variable(ctx, :x)) == 2

    # Test 5: Add a second vector variable to the model
    node_id = add_variable_node!(model, ctx, VariableNodeCreationOptions(), :x, 1)
    @test nodes(model) == 2 && has_variable(ctx, :x) && get_variable(ctx, :x)[1] == node_id && length(get_variable(ctx, :x)) == 2

    # Test 6: Add a tensor variable to the model
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    node_id = add_variable_node!(model, ctx, VariableNodeCreationOptions(), :x, (2, 3))
    @test nodes(model) == 1 && has_variable(ctx, :x) && get_variable(ctx, :x)[2, 3] == node_id

    # Test 7: Add a second tensor variable to the model
    node_id = add_variable_node!(model, ctx, VariableNodeCreationOptions(), :x, (2, 4))
    @test nodes(model) == 2 && has_variable(ctx, :x) && get_variable(ctx, :x)[2, 4] == node_id

    # Test 9: Add a variable with a non-integer index
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    @test_throws MethodError add_variable_node!(model, ctx, VariableNodeCreationOptions(), :z, "a")
    @test_throws MethodError add_variable_node!(model, ctx, VariableNodeCreationOptions(), :z, ("a", "a"))
    @test_throws MethodError add_variable_node!(model, ctx, VariableNodeCreationOptions(), :z, ("a", 1))
    @test_throws MethodError add_variable_node!(model, ctx, VariableNodeCreationOptions(), :z, (1, "a"))

    # Test 10: Add a variable with a negative index
    @test_throws BoundsError add_variable_node!(model, ctx, VariableNodeCreationOptions(), :x, -1)

    # Test 11: Add a variable with options
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    var = add_variable_node!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 1.0), :x, nothing)
    @test nodes(model) == 1 &&
        has_variable(ctx, :x) &&
        get_variable(ctx, :x) == var &&
        is_constant(get_variable_data(model, var)) &&
        get_value(get_variable_data(model, var)) == 1.0

    # Test 12: Add a variable without options
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    var = add_variable_node!(model, ctx, :x, nothing)
    @test nodes(model) == 1 && has_variable(ctx, :x) && get_variable(ctx, :x) == var
end
