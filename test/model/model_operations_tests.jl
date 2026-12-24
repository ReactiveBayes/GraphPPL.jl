@testitem "getindex(::Model, ::VariableNodeLabel)" setup = [TestUtils] begin
    # 4.9 `model[label]` is `get_variable_data` and `get_factor_data` (decision 0013)
    import GraphPPL: get_context, add_variable!, add_factor!, get_variable_data, get_factor_data, VariableNodeLabel, FactorNodeLabel
    import GraphPPL: VariableNodeData, FactorNodeData, new_variable_data, new_factor_data, get_name
    import GraphPPL: EmptyVariableNodeCreationOptions, EmptyFactorNodeCreationOptions

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    label = add_variable!(model, new_variable_data(model, ctx; name = :x), EmptyVariableNodeCreationOptions)
    @test get_variable_data(model, label) isa VariableNodeData
    @test get_name(get_variable_data(model, label)) === :x
    factor = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
    @test get_factor_data(model, factor) isa FactorNodeData
    @test_throws KeyError get_variable_data(model, VariableNodeLabel(10))
    @test_throws KeyError get_factor_data(model, FactorNodeLabel(10))
    @test_throws MethodError get_variable_data(model, 0)
    # A label of the other kind is a MethodError, not a wrong read
    @test_throws MethodError get_variable_data(model, factor)
end

@testitem "get_or_create!" setup = [TestUtils] begin
    using Graphs
    import GraphPPL:
        create_model,
        get_context,
        get_or_create!,
        VariableNodeLabel,
        ResizableArray,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        get_variable_data,
        get_factor_data,
        is_kind

    let # let block to suppress the scoping warnings
        # Test 1: Creation of regular one-dimensional variable
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        x = get_or_create!(model, ctx, :x, nothing)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0

        # Test 2: Ensure that getorcreating this variable again does not create a new node
        x2 = get_or_create!(model, ctx, :x, nothing)
        @test x == x2 && (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0

        # Test 3: Ensure that calling x another time gives us x
        x = get_or_create!(model, ctx, :x, nothing)
        @test x == x2 && (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0

        # Test 4: Test that creating a vector variable creates an array of the correct size
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        y = get_or_create!(model, ctx, :y, 1)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0 && y isa ResizableArray && y[1] isa VariableNodeLabel

        # Test 5: Test that recreating the same variable changes nothing
        y2 = get_or_create!(model, ctx, :y, 1)
        @test y == y2 && (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0

        # Test 6: Test that adding a variable to this vector variable increases the size of the array
        y = get_or_create!(model, ctx, :y, 2)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 2 && y[2] isa VariableNodeLabel && haskey(ctx.vector_variables, :y)

        # Test 7: Test that getting this variable without index does not work
        @test_throws ErrorException get_or_create!(model, ctx, :y, nothing)

        # Test 8: Test that getting this variable with an index that is too large does not work
        @test_throws ErrorException get_or_create!(model, ctx, :y, 1, 2)

        #Test 9: Test that creating a tensor variable creates a tensor of the correct size
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        z = get_or_create!(model, ctx, :z, 1, 1)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0 && z isa ResizableArray && z[1, 1] isa VariableNodeLabel

        #Test 10: Test that recreating the same variable changes nothing
        z2 = get_or_create!(model, ctx, :z, 1, 1)
        @test z == z2 && (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 1 && GraphPPL.num_edges(model) == 0

        #Test 11: Test that adding a variable to this tensor variable increases the size of the array
        z = get_or_create!(model, ctx, :z, 2, 2)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 2 && z[2, 2] isa VariableNodeLabel && haskey(ctx.tensor_variables, :z)

        #Test 12: Test that getting this variable without index does not work
        @test_throws ErrorException z = get_or_create!(model, ctx, :z, nothing)

        #Test 13: Test that getting this variable with an index that is too small does not work
        @test_throws ErrorException z = get_or_create!(model, ctx, :z, 1)

        #Test 14: Test that getting this variable with an index that is too large does not work
        @test_throws ErrorException z = get_or_create!(model, ctx, :z, 1, 2, 3)

        # Test 15: Test that creating a variable that exists in the model scope but not in local scope still throws an error
        let # force local scope
            model = TestUtils.create_test_model()
            ctx = get_context(model)
            get_or_create!(model, ctx, :a, nothing)
            @test_throws ErrorException a = get_or_create!(model, ctx, :a, 1)
            @test_throws ErrorException a = get_or_create!(model, ctx, :a, 1, 1)
        end

        # Test 16. Test that the index is required to create a variable in the model
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        @test_throws ErrorException get_or_create!(model, ctx, :a)
        @test_throws ErrorException get_or_create!(model, ctx, VariableNodeCreationOptions(), :a)
        @test_throws ErrorException get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data), :a)
        @test_throws ErrorException get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :constant, value = 2), :a)

        # Test 17. Range based get_or_create!
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        var = get_or_create!(model, ctx, :a, 1:2)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 2 && var[1] isa VariableNodeLabel && var[2] isa VariableNodeLabel

        # Test 17.1 Range based get_or_create! should use the same options
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        var = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data), :a, 1:2)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 2 && var[1] isa VariableNodeLabel && var[2] isa VariableNodeLabel
        @test is_kind(get_variable_data(model, var[1]), :data)
        @test is_kind(get_variable_data(model, var[1]), :data)

        # Test 18. Range x2 based get_or_create!
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        var = get_or_create!(model, ctx, :a, 1:2, 1:3)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 6
        for i in 1:2, j in 1:3
            @test var[i, j] isa VariableNodeLabel
        end

        # Test 18. Range x2 based get_or_create! should use the same options
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        var = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data), :a, 1:2, 1:3)
        @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 6
        for i in 1:2, j in 1:3
            @test var[i, j] isa VariableNodeLabel
            @test is_kind(get_variable_data(model, var[i, j]), :data)
        end
    end
end

@testitem "get_if_created" setup = [TestUtils] begin
    using Graphs
    import GraphPPL:
        create_model,
        get_if_created,
        get_or_create!,
        get_context,
        get_variable_data,
        get_factor_data,
        get_name,
        get_value,
        proxy_label,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions

    model = TestUtils.create_test_model()
    ctx = get_context(model)

    # Test case 1: check that get_if_created  the variable created by getorcreate
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
    @test get_if_created(model, ctx, xref) == xref

    # Test case 2: check that get_if_created returns the variable created by getorcreate in a vector
    y = get_or_create!(model, ctx, VariableNodeCreationOptions(), :y, 1)
    @test get_if_created(model, ctx, y[1]) == y[1]

    # Test case 3: check that get_if_created returns a new variable node when called with integer input
    c = get_if_created(model, ctx, 1)
    @test get_value(get_variable_data(model, c)) == 1

    # Test case 4: check that get_if_created returns a new variable node when called with a vector input
    c = get_if_created(model, ctx, [1, 2])
    @test get_value(get_variable_data(model, c)) == [1, 2]

    # Test case 5: check that get_if_created returns a tuple of variable nodes when called with a tuple of NodeData
    output = get_if_created(model, ctx, (xref, y[1]))
    @test output == (xref, y[1])

    # Test case 6: check that get_if_created returns a tuple of new variable nodes when called with a tuple of integers
    output = get_if_created(model, ctx, (1, 2))
    @test get_value(get_variable_data(model, output[1])) == 1
    @test get_value(get_variable_data(model, output[2])) == 2

    # Test case 7: check that get_if_created returns a tuple of variable nodes when called with a tuple of mixed input
    output = get_if_created(model, ctx, (xref, 1))
    @test output[1] == xref && get_value(get_variable_data(model, output[2])) == 1

    # Test case 10: check that get_if_created returns the variable node if we create a variable and call it by symbol in a vector
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    zref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :z, 1)
    z_fetched = get_if_created(model, ctx, zref[1])
    @test z_fetched == zref[1]

    # Test case 11: Test that get_if_created returns a constant node when we call it with a symbol
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    zref = get_if_created(model, ctx, :Bernoulli)
    @test get_value(get_variable_data(model, zref)) == :Bernoulli

    # Test case 12: Test that get_if_created returns a vector of NodeLabels if called with a vector of NodeLabels
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
    y = get_or_create!(model, ctx, VariableNodeCreationOptions(), :y, nothing)
    zref = get_if_created(model, ctx, [xref, y])
    @test zref == [xref, y]

    # Test case 13: Test that get_if_created returns a ResizableArray tensor of NodeLabels if called with a ResizableArray tensor of NodeLabels
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, 1, 1)
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, 2, 1)
    zref = get_if_created(model, ctx, xref)
    @test zref == xref

    # Test case 14: Test that get_if_created returns multiple variables if called with a tuple of constants
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    zref = get_if_created(model, ctx, ([1, 1], 2))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 2 && get_value(get_variable_data(model, zref[1])) == [1, 1] && get_value(get_variable_data(model, zref[2])) == 2

    # Test case 15: Test that get_if_created returns a ProxyLabel if called with a ProxyLabel
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
    xref = proxy_label(:x, xref, nothing)
    zref = get_if_created(model, ctx, xref)
    @test zref === xref
end

@testitem "make_node!(::Atomic)" setup = [TestUtils] begin
    using Distributions
    using Graphs, BitSetTuples
    import GraphPPL:
        get_context,
        make_node!,
        create_model,
        get_or_create!,
        AnonymousVariable,
        proxy_label,
        get_name,
        edges,
        MixedArguments,
        get_functional_form,
        get_value,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        get_variable_data,
        get_factor_data

    # Test 1: Deterministic call returns result of deterministic function and does not create new node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = AnonymousVariable(model, ctx)
    @test make_node!(model, ctx, options, +, xref, (1, 1)) == (nothing, 2)
    @test make_node!(model, ctx, options, sin, xref, (0,)) == (nothing, 0)
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 0

    xref = proxy_label(:proxy, AnonymousVariable(model, ctx), nothing)
    @test make_node!(model, ctx, options, +, xref, (1, 1)) == (nothing, 2)
    @test make_node!(model, ctx, options, sin, xref, (0,)) == (nothing, 0)
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 0

    # Test 2: Stochastic atomic call returns a new node id
    node_id, _ = make_node!(model, ctx, options, Normal, xref, (μ = 0, σ = 1))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4
    @test TestUtils.edge_names(model, node_id) == [:out, :μ, :σ]
    @test TestUtils.edge_names(model, node_id) == [:out, :μ, :σ]

    # Test 3: Stochastic atomic call with an AbstractArray as rhs_interfaces
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    make_node!(model, ctx, options, Normal, xref, (0, 1))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4 && GraphPPL.num_edges(model) == 3

    # Test 4: Deterministic atomic call with nodelabels should create the actual node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    in1 = get_or_create!(model, ctx, :in1, nothing)
    in2 = get_or_create!(model, ctx, :in2, nothing)
    out = get_or_create!(model, ctx, :out, nothing)
    make_node!(model, ctx, options, +, out, (in1, in2))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4 && GraphPPL.num_edges(model) == 3

    # Test 5: Deterministic atomic call with nodelabels should create the actual node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    in1 = get_or_create!(model, ctx, :in1, nothing)
    in2 = get_or_create!(model, ctx, :in2, nothing)
    out = get_or_create!(model, ctx, :out, nothing)
    make_node!(model, ctx, options, +, out, (in = [in1, in2],))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4

    # Test 6: Stochastic node with default arguments
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    node_id, _ = make_node!(model, ctx, options, Normal, xref, (0, 1))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4
    @test TestUtils.edge_names(model, node_id) == [:out, :μ, :σ]
    @test TestUtils.edge_names(model, node_id) == [:out, :μ, :σ]

    # Test 7: Stochastic node with instantiated object
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    uprior = Normal(0, 1)
    xref = get_or_create!(model, ctx, :x, nothing)
    node_id = make_node!(model, ctx, options, uprior, xref, nothing)
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 2

    # Test 8: Deterministic node with nodelabel objects where all interfaces are already defined (no missing interfaces)
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    in1 = get_or_create!(model, ctx, :in1, nothing)
    in2 = get_or_create!(model, ctx, :in2, nothing)
    out = get_or_create!(model, ctx, :out, nothing)
    @test_throws "needs to be defined with one unspecified interface" make_node!(model, ctx, options, +, out, (in = in1, out = in2))

    # Test 8: Stochastic node with nodelabel objects where we have an array on the rhs (so should create 1 node for [0, 1])
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    out = get_or_create!(model, ctx, :out, nothing)
    nodeid, _ = make_node!(model, ctx, options, TestUtils.ArbitraryNode, out, (in = [0, 1],))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 3 && get_value(get_variable_data(model, GraphPPL.get_variable(ctx, :constvar_2))) == [0, 1]

    # Test 9: Stochastic node with all interfaces defined as constants
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    out = get_or_create!(model, ctx, :out, nothing)
    nodeid, _ = make_node!(model, ctx, options, TestUtils.ArbitraryNode, out, (1, 1))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4
    @test TestUtils.edge_names(model, nodeid) == [:out, :in, :in]
    @test TestUtils.edge_names(model, nodeid) == [:out, :in, :in]

    #Test 10: Deterministic node with keyword arguments
    function abc(; a = 1, b = 2)
        return a + b
    end
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    out = AnonymousVariable(model, ctx)
    @test make_node!(model, ctx, options, abc, out, (a = 1, b = 2)) == (nothing, 3)

    # Test 11: Deterministic node with mixed arguments
    function abc(a; b = 2)
        return a + b
    end
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    out = AnonymousVariable(model, ctx)
    @test make_node!(model, ctx, options, abc, out, MixedArguments((2,), (b = 2,))) == (nothing, 4)

    # Test 12: Deterministic node with mixed arguments that has to be materialized should throw error
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    out = get_or_create!(model, ctx, :out, nothing)
    a = get_or_create!(model, ctx, :a, nothing)
    @test_throws ErrorException make_node!(model, ctx, options, abc, out, MixedArguments((a,), (b = 2,)))

    # Test 13: Make stochastic node with aliases
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    node_id = make_node!(model, ctx, options, Normal, xref, (μ = 0, τ = 1))
    @test any((key) -> get_functional_form(key) == TestUtils.NormalMeanPrecision, keys(ctx.factor_nodes))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    node_id = make_node!(model, ctx, options, Normal, xref, (μ = 0, σ = 1))
    @test any((key) -> get_functional_form(key) == TestUtils.NormalMeanVariance, keys(ctx.factor_nodes))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    node_id = make_node!(model, ctx, options, Normal, xref, (0, 1))
    @test any((key) -> get_functional_form(key) == TestUtils.NormalMeanVariance, keys(ctx.factor_nodes))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4

    # Test 14: Make deterministic node with ProxyLabels as arguments
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    xref = proxy_label(:x, xref, nothing)
    y = get_or_create!(model, ctx, :y, nothing)
    y = proxy_label(:y, y, nothing)
    zref = get_or_create!(model, ctx, :z, nothing)
    node_id = make_node!(model, ctx, options, +, zref, (xref, y))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4

    # Test 15.1: Make stochastic node with aliased interfaces
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    μ = get_or_create!(model, ctx, :μ, nothing)
    σ = get_or_create!(model, ctx, :σ, nothing)
    out = get_or_create!(model, ctx, :out, nothing)
    for keys in [(:mean, :variance), (:m, :variance), (:mean, :v)]
        local node_id, _ = make_node!(model, ctx, options, Normal, out, NamedTuple{keys}((μ, σ)))
        @test GraphPPL.get_functional_form(GraphPPL.get_factor_data(model, node_id)) === TestUtils.NormalMeanVariance
        @test collect(GraphPPL.variable_neighbors(model, node_id)) == [out, μ, σ]
    end

    # Test 15.2: Make stochastic node with aliased interfaces
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    μ = get_or_create!(model, ctx, :μ, nothing)
    p = get_or_create!(model, ctx, :σ, nothing)
    out = get_or_create!(model, ctx, :out, nothing)
    for keys in [(:mean, :precision), (:m, :precision), (:mean, :p)]
        local node_id, _ = make_node!(model, ctx, options, Normal, out, NamedTuple{keys}((μ, p)))
        @test GraphPPL.get_functional_form(GraphPPL.get_factor_data(model, node_id)) === TestUtils.NormalMeanPrecision
        @test collect(GraphPPL.variable_neighbors(model, node_id)) == [out, μ, p]
    end
end

@testitem "materialize_factor_node!" setup = [TestUtils] begin
    using Distributions
    using Graphs
    import GraphPPL:
        get_context,
        materialize_factor_node!,
        create_model,
        get_or_create!,
        get_if_created,
        proxy_label,
        get_name,
        edges,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
    μref = get_if_created(model, ctx, 0)
    σref = get_if_created(model, ctx, 1)

    # Test 1: Stochastic atomic call returns a new node
    node_id, _ = materialize_factor_node!(model, ctx, options, Normal, (out = xref, μ = μref, σ = σref))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4
    @test TestUtils.edge_names(model, node_id) == [:out, :μ, :σ]
    @test TestUtils.edge_names(model, node_id) == [:out, :μ, :σ]

    # Test 3: Stochastic atomic call with an AbstractArray as rhs_interfaces
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    μref = get_if_created(model, ctx, 0)
    σref = get_if_created(model, ctx, 1)
    materialize_factor_node!(model, ctx, options, Normal, (out = xref, μ = μref, σ = σref))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4 && GraphPPL.num_edges(model) == 3

    # Test 4: Deterministic atomic call with nodelabels should create the actual node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    in1 = get_or_create!(model, ctx, :in1, nothing)
    in2 = get_or_create!(model, ctx, :in2, nothing)
    out = get_or_create!(model, ctx, :out, nothing)
    materialize_factor_node!(model, ctx, options, +, (out = out, in = (in1, in2)))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4 && GraphPPL.num_edges(model) == 3

    # Test 14: Make deterministic node with ProxyLabels as arguments
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    xref = proxy_label(:x, xref, nothing)
    y = get_or_create!(model, ctx, :y, nothing)
    y = proxy_label(:y, y, nothing)
    zref = get_or_create!(model, ctx, :z, nothing)
    node_id = materialize_factor_node!(model, ctx, options, +, (out = zref, in = (xref, y)))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4
end

@testitem "make_node!(::Composite)" setup = [TestUtils] begin
    using Graphs
    import GraphPPL: get_context, make_node!, create_model, get_or_create!, proxy_label, VariableNodeCreationOptions, FactorNodeCreationOptions

    #test make node for priors
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    make_node!(model, ctx, options, TestUtils.prior, proxy_label(:x, xref, nothing), ())
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4
    @test GraphPPL.get_variable(GraphPPL.get_child(ctx, TestUtils.prior, 1), :a) == proxy_label(:x, xref, nothing)

    #test make node for other composite models
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, nothing)
    @test_throws ErrorException make_node!(model, ctx, options, TestUtils.gcv, proxy_label(:x, xref, nothing), (0, 1))

    # test make node of broadcastable composite model
    model = create_model(TestUtils.broadcaster())
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 103
end

@testitem "broadcast" setup = [TestUtils] begin
    import GraphPPL: VariableNodeLabel, ResizableArray, create_model, get_context, get_or_create!, make_node!, VariableNodeCreationOptions, FactorNodeCreationOptions

    # Test 1: Broadcast a vector node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, 1)
    xref = get_or_create!(model, ctx, :x, 2)
    y = get_or_create!(model, ctx, :y, 1)
    y = get_or_create!(model, ctx, :y, 2)
    zref = get_or_create!(model, ctx, :z, 1)
    zref = get_or_create!(model, ctx, :z, 2)
    zref = broadcast(
        (z_, x_, y_) -> begin
            var = make_node!(model, ctx, options, +, z_, (x_, y_))
        end, zref, xref, y
    )
    @test size(zref) == (2,)

    # Test 2: Broadcast a matrix node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, 1, 1)
    xref = get_or_create!(model, ctx, :x, 1, 2)
    xref = get_or_create!(model, ctx, :x, 2, 1)
    xref = get_or_create!(model, ctx, :x, 2, 2)

    y = get_or_create!(model, ctx, :y, 1, 1)
    y = get_or_create!(model, ctx, :y, 1, 2)
    y = get_or_create!(model, ctx, :y, 2, 1)
    y = get_or_create!(model, ctx, :y, 2, 2)

    zref = get_or_create!(model, ctx, :z, 1, 1)
    zref = get_or_create!(model, ctx, :z, 1, 2)
    zref = get_or_create!(model, ctx, :z, 2, 1)
    zref = get_or_create!(model, ctx, :z, 2, 2)

    zref = broadcast(
        (z_, x_, y_) -> begin
            var = make_node!(model, ctx, options, +, z_, (x_, y_))
        end, zref, xref, y
    )
    @test size(zref) == (2, 2)

    # Test 3: Broadcast a vector node with a matrix node
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    xref = get_or_create!(model, ctx, :x, 1)
    xref = get_or_create!(model, ctx, :x, 2)
    y = get_or_create!(model, ctx, :y, 1, 1)
    y = get_or_create!(model, ctx, :y, 1, 2)
    y = get_or_create!(model, ctx, :y, 2, 1)
    y = get_or_create!(model, ctx, :y, 2, 2)

    zref = get_or_create!(model, ctx, :z, 1, 1)
    zref = get_or_create!(model, ctx, :z, 1, 2)
    zref = get_or_create!(model, ctx, :z, 2, 1)
    zref = get_or_create!(model, ctx, :z, 2, 2)

    zref = broadcast(
        (z_, x_, y_) -> begin
            var = make_node!(model, ctx, options, +, z_, (x_, y_))
        end, zref, xref, y
    )
    @test size(zref) == (2, 2)
end
@testitem "filter_nodes gives the variables, then the factors, each in the sequence of creation" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, as_node, as_variable, node_number, get_variables, get_factors, VariableNodeLabel, FactorNodeLabel

    @model function mixed_order_model()
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
        z ~ Gamma(1, 1)
    end

    model = create_model(mixed_order_model())
    nodes = collect(GraphPPL.filter_nodes(as_variable() | as_node(), model))

    # All nodes: the variables, then the factors (decision 0021)
    @test length(nodes) == length(get_variables(model)) + length(get_factors(model))
    @test nodes == [collect(get_variables(model)); collect(get_factors(model))]
    @test map(node_number, get_variables(model)) == 1:length(get_variables(model))
    @test map(node_number, get_factors(model)) == 1:length(get_factors(model))

    # A single kind keeps the sequence of the storage (S3).
    @test collect(GraphPPL.filter_variables(as_variable(), model)) == collect(get_variables(model))
    @test collect(GraphPPL.filter_factors(as_node(), model)) == collect(get_factors(model))
end

@testitem "filter can be reversed (last, Iterators.reverse)" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: create_model, as_node, as_variable, node_number

    @model function reverse_order_model()
        x ~ Normal(0, 1)
        y ~ Normal(x, 1)
        z ~ Gamma(1, 1)
    end

    model = create_model(reverse_order_model())
    nodes = collect(GraphPPL.filter_nodes(as_variable() | as_node(), model))
    @test collect(Iterators.reverse(GraphPPL.filter_nodes(as_variable() | as_node(), model))) == reverse(nodes)
    @test last(GraphPPL.filter_factors(as_node(Normal), model)) == last(collect(GraphPPL.filter_factors(as_node(Normal), model)))
    @test last(GraphPPL.filter_variables(as_variable(), model)) == last(collect(GraphPPL.filter_variables(as_variable(), model)))
end
