# main: test/graph_engine_tests.jl, with the reads of decision 0013 (`degree` is the number of
# factor neighbors, `nv` and `ne` are `num_variables + num_factors` and `num_edges`, `neighbors` of a factor
# is `variable_neighbors`). The 4.9 writes `model[label] = data` are `add_variable!` and `add_factor!`.

@testitem "degree" setup = [TestUtils] begin
    import GraphPPL: get_context, get_or_create!, FactorNodeCreationOptions, make_node!, factor_neighbors

    for n in 5:10
        model = TestUtils.create_test_model()
        ctx = get_context(model)

        unused = get_or_create!(model, ctx, :unusued, nothing)
        xref = get_or_create!(model, ctx, :x, nothing)
        y = get_or_create!(model, ctx, :y, nothing)

        foreach(1:n) do k
            get_or_create!(model, ctx, :z, k)
        end

        zref = get_or_create!(model, ctx, :z, 1)

        degree(v) = length(factor_neighbors(model, v))

        @test degree(unused) === 0
        @test degree(xref) === 0
        @test degree(y) === 0
        @test all(zᵢ -> degree(zᵢ) === 0, zref)

        for i in 1:n
            make_node!(model, ctx, FactorNodeCreationOptions(), sum, y, (in = [xref, zref[i]],))
        end

        @test degree(unused) === 0
        @test degree(xref) === n
        @test degree(y) === n
        @test all(zᵢ -> degree(zᵢ) === 1, zref)
    end
end

@testitem "nv_ne(::Model)" setup = [TestUtils] begin
    import GraphPPL: get_context, num_variables, num_factors, num_edges, add_variable!, add_factor!, add_edge!
    import GraphPPL: new_variable_data, new_factor_data, new_edge_data, EmptyVariableNodeCreationOptions, EmptyFactorNodeCreationOptions

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    @test num_variables(model) + num_factors(model) == 0
    @test num_edges(model) == 0

    a = add_variable!(model, new_variable_data(model, ctx; name = :a), EmptyVariableNodeCreationOptions)
    b = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
    @test num_variables(model) + num_factors(model) == 2
    @test num_edges(model) == 0

    add_edge!(model, a, b, new_edge_data(model, :edge, 1))
    @test num_variables(model) + num_factors(model) == 2
    @test num_edges(model) == 1
end

@testitem "edges" setup = [TestUtils] begin
    import GraphPPL: get_context, add_variable!, add_factor!, connect_interface!, has_edge, get_edge_data, get_name, num_edges
    import GraphPPL: new_variable_data, new_factor_data, EmptyVariableNodeCreationOptions, EmptyFactorNodeCreationOptions
    import GraphPPL: factor_neighbors, variable_neighbors

    # Test 1: Test getting all edges from a model
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    a = add_variable!(model, new_variable_data(model, ctx; name = :a), EmptyVariableNodeCreationOptions)
    b = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
    @test !has_edge(model, a, b)
    connect_interface!(model, b, a, :edge, 1)
    @test has_edge(model, a, b)
    @test num_edges(model) == 1

    c = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
    @test !has_edge(model, a, c)
    connect_interface!(model, c, a, :edge, 2)
    @test has_edge(model, a, c)
    @test num_edges(model) == 2

    # Test 2: Test getting all edges from a model with a specific node
    edge_names(v::GraphPPL.VariableNodeLabel) = [get_name(get_edge_data(model, v, f)) for f in factor_neighbors(model, v)]
    edge_names(f::GraphPPL.FactorNodeLabel) = [get_name(get_edge_data(model, v, f)) for v in variable_neighbors(model, f)]
    @test edge_names(a) == [:edge, :edge]
    @test edge_names(b) == [:edge]
    @test edge_names(c) == [:edge]
end

@testitem "neighbors(::Model, ::NodeData)" setup = [TestUtils] begin
    import GraphPPL: create_model, get_context, add_variable!, add_factor!, connect_interface!, get_name, get_variable, get_variable_data
    import GraphPPL: new_variable_data, new_factor_data, EmptyVariableNodeCreationOptions, EmptyFactorNodeCreationOptions
    import GraphPPL: variable_neighbors, factor_neighbors

    model = TestUtils.create_test_model()
    ctx = get_context(model)

    a = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
    b = add_variable!(model, new_variable_data(model, ctx; name = :b), EmptyVariableNodeCreationOptions)
    connect_interface!(model, a, b, :edge, 1)
    @test collect(variable_neighbors(model, a)) == [b]

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    as = map(1:3) do i
        f = add_factor!(model, new_factor_data(model, ctx, sum), EmptyFactorNodeCreationOptions)
        v = add_variable!(model, new_variable_data(model, ctx; name = :b, index = i), EmptyVariableNodeCreationOptions)
        connect_interface!(model, f, v, :edge, i)
        (f, v)
    end
    # 4.9: `neighbors(model, [a1, a2, a3])` contains each `b[i]`
    allneighbors = collect(Iterators.flatten(variable_neighbors(model, f) for (f, _) in as))
    for (_, v) in as
        @test v ∈ allneighbors
    end

    names(f) = map(v -> get_name(get_variable_data(model, v)), variable_neighbors(model, f))

    # Test 2: Test getting sorted neighbors
    model = create_model(TestUtils.simple_model())
    ctx = get_context(model)
    node = first(factor_neighbors(model, get_variable(ctx, :z))) # Normal node we're investigating is the only neighbor of `z` in the graph.
    @test names(node) == [:z, :x, :y]

    # Test 3: Test getting sorted neighbors when one of the edge indices is nothing
    model = create_model(TestUtils.vector_model())
    ctx = get_context(model)
    node = first(factor_neighbors(model, get_variable(ctx, :z)[1]))
    @test names(node) == [:z, :x, :y]
end

@testitem "save and load graph" setup = [TestUtils] begin
    using JLD2
    import GraphPPL:
        create_model,
        with_plugins,
        savegraph,
        loadgraph,
        get_variables,
        get_factors,
        variable_neighbors,
        factor_neighbors,
        get_variable_data,
        get_factor_data,
        get_edge_data,
        num_variables,
        num_factors,
        num_edges,
        get_name,
        get_index,
        get_kind,
        get_value,
        get_link,
        get_functional_form,
        get_context,
        has_extra,
        get_extra,
        variable_fields,
        factor_fields,
        children,
        factor_nodes,
        individual_variables,
        vector_variables,
        tensor_variables,
        get_prefix,
        get_depth

    plugins = GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin(), GraphPPL.NodeIdPlugin(), GraphPPL.MetaPlugin())
    model = create_model(with_plugins(TestUtils.vector_model(), plugins))

    # The context tree: the same names, `FactorID`s, variables and children.
    function same_context(a, b)
        get_prefix(a) == get_prefix(b) || return false
        get_depth(a) == get_depth(b) || return false
        get_functional_form(a) == get_functional_form(b) || return false
        collect(keys(factor_nodes(a))) == collect(keys(factor_nodes(b))) || return false
        collect(values(factor_nodes(a))) == collect(values(factor_nodes(b))) || return false
        collect(pairs(individual_variables(a))) == collect(pairs(individual_variables(b))) || return false
        collect(keys(vector_variables(a))) == collect(keys(vector_variables(b))) || return false
        collect(keys(tensor_variables(a))) == collect(keys(tensor_variables(b))) || return false
        all(k -> GraphPPL.vec(vector_variables(a)[k]) == GraphPPL.vec(vector_variables(b)[k]), keys(vector_variables(a))) || return false
        collect(keys(children(a))) == collect(keys(children(b))) || return false
        return all(k -> same_context(children(a)[k], children(b)[k]), keys(children(a)))
    end

    # Each declared extra: present in both or in none, with the same value.
    function same_extras(a, b, fields)
        for plugin in plugins.collection, key in fieldnames(fields(typeof(plugin)))
            has_extra(a, key) == has_extra(b, key) || return false
            has_extra(a, key) && (get_extra(a, key) == get_extra(b, key) || return false)
        end
        return true
    end

    mktempdir() do dir
        file = joinpath(dir, "model.jld2")
        savegraph(file, model)
        model2 = loadgraph(file, GraphPPL.Model)

        @test typeof(model2) === typeof(model)
        @test num_variables(model2) == num_variables(model)
        @test num_factors(model2) == num_factors(model)
        @test num_edges(model2) == num_edges(model)
        @test collect(get_variables(model2)) == collect(get_variables(model))
        @test collect(get_factors(model2)) == collect(get_factors(model))

        for v in get_variables(model)
            a, b = get_variable_data(model, v), get_variable_data(model2, v)
            @test (get_name(a), get_index(a), get_kind(a), get_value(a)) == (get_name(b), get_index(b), get_kind(b), get_value(b))
            @test isnothing(get_link(a)) == isnothing(get_link(b))
            @test get_prefix(get_context(a)) == get_prefix(get_context(b))
            @test same_extras(a, b, variable_fields)
            @test collect(factor_neighbors(model2, v)) == collect(factor_neighbors(model, v))
        end
        for f in get_factors(model)
            a, b = get_factor_data(model, f), get_factor_data(model2, f)
            @test get_functional_form(a) == get_functional_form(b)
            @test get_prefix(get_context(a)) == get_prefix(get_context(b))
            @test same_extras(a, b, factor_fields)
            # The neighbour order (S4) and the edge data
            @test collect(variable_neighbors(model2, f)) == collect(variable_neighbors(model, f))
            for v in variable_neighbors(model, f)
                ea, eb = get_edge_data(model, v, f), get_edge_data(model2, v, f)
                @test (get_name(ea), get_index(ea)) == (get_name(eb), get_index(eb))
            end
        end
        @test same_context(get_context(model), get_context(model2))
    end
end

@testitem "save and load graph without JLD2 gives a hint" setup = [TestUtils] begin
    import GraphPPL: create_model, savegraph

    # The test environment loads JLD2 in other test items; the hint is only visible in a fresh process.
    if isnothing(Base.get_extension(GraphPPL, :GraphPPLJLD2Ext))
        model = create_model(TestUtils.vector_model())
        @test_throws "using JLD2" savegraph(tempname() * ".jld2", model)
    end
end
