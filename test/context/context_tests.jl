# Tests of the context. Specification: architecture/05-building-blocks/context.md (invariants C1 to C5).
# The items marked "4.9" are main's context tests (test/graph_engine_tests.jl), with the names of context.md.

@testitem "Context: construction and properties (4.9)" begin
    import GraphPPL:
        Context,
        create_child_context,
        get_depth,
        get_prefix,
        get_short_name,
        get_parent,
        get_functional_form,
        get_options,
        get_return_value,
        set_return_value!,
        individual_variables,
        FactorNodeCreationOptions,
        EmptyFactorNodeCreationOptions

    ctx1 = Context()
    @test ctx1 isa Context && get_prefix(ctx1) == "" && isempty(individual_variables(ctx1)) && get_depth(ctx1) == 0
    @test get_functional_form(ctx1) === identity
    @test get_parent(ctx1) === nothing
    @test get_options(ctx1) === EmptyFactorNodeCreationOptions

    output = sprint(show, MIME"text/plain"(), ctx1)
    @test !isempty(output)
    @test contains(sprint(show, MIME"text/plain"(), ctx1; context = :compact => true), "0 variables")

    # By default the return value is not defined
    @test_throws UndefRefError get_return_value(ctx1)
    for i in 1:10
        set_return_value!(ctx1, (i, "$i"))
        @test get_return_value(ctx1) == (i, "$i")
    end

    function test end
    function layer end
    function secondlayer end

    ctx2 = Context(test)
    @test get_functional_form(ctx2) === test && get_prefix(ctx2) == "" && get_depth(ctx2) == 0

    ctx3 = create_child_context(ctx2, layer, FactorNodeCreationOptions(), (;))
    @test get_prefix(ctx3) == "layer" && get_short_name(ctx3) == "layer" && get_depth(ctx3) == 1
    @test isempty(individual_variables(ctx3))
    @test get_parent(ctx3) === ctx2

    ctx4 = create_child_context(ctx3, secondlayer, FactorNodeCreationOptions(), (;))
    @test get_prefix(ctx4) == "layer_secondlayer" && get_depth(ctx4) == 2

    # The child keeps the options of the call (decision 0002, point 4)
    options = FactorNodeCreationOptions(constraints = :inline)
    ctx5 = create_child_context(ctx2, secondlayer, options, (;))
    @test get_options(ctx5) === options
    @test get_options(ctx5)[:constraints] === :inline
end

@testitem "Context: variables (4.9 haskey, getindex, setindex!)" begin
    import GraphPPL:
        Context,
        VariableNodeLabel,
        ResizableArray,
        individual_variables,
        vector_variables,
        tensor_variables,
        proxies,
        proxy_label,
        has_variable,
        get_variable,
        set_variable!

    ctx = Context()
    xlab = VariableNodeLabel(1)
    @test !has_variable(ctx, :x)
    @test_throws KeyError get_variable(ctx, :x)
    set_variable!(ctx, xlab, :x, nothing)
    @test has_variable(ctx, :x) && has_variable(ctx, :x, nothing)
    @test get_variable(ctx, :x) === xlab && get_variable(ctx, :x, nothing) === xlab
    @test haskey(individual_variables(ctx), :x)
    @test !haskey(vector_variables(ctx), :x) && !haskey(tensor_variables(ctx), :x) && !haskey(proxies(ctx), :x)

    @test !has_variable(ctx, :y)
    set_variable!(ctx, VariableNodeLabel(2), :y, 3)
    @test has_variable(ctx, :y) && has_variable(ctx, :y, 3)
    @test !has_variable(ctx, :y, 1) && !has_variable(ctx, :y, 4)
    @test get_variable(ctx, :y, 3) === VariableNodeLabel(2)
    @test get_variable(ctx, :y) isa ResizableArray{VariableNodeLabel, Vector{VariableNodeLabel}, 1}
    @test haskey(vector_variables(ctx), :y) && !haskey(individual_variables(ctx), :y)

    @test !has_variable(ctx, :z)
    set_variable!(ctx, VariableNodeLabel(3), :z, (1, 2))
    @test has_variable(ctx, :z) && has_variable(ctx, :z, (1, 2)) && !has_variable(ctx, :z, (1, 1))
    @test get_variable(ctx, :z, (1, 2)) === VariableNodeLabel(3)
    @test haskey(tensor_variables(ctx), :z) && !haskey(vector_variables(ctx), :z)

    @test !has_variable(ctx, :proxy)
    proxy = proxy_label(:proxy, xlab, nothing)
    set_variable!(ctx, proxy, :proxy)
    @test has_variable(ctx, :proxy) && has_variable(ctx, :proxy, nothing)
    @test get_variable(ctx, :proxy) === proxy
    @test haskey(proxies(ctx), :proxy) && !haskey(individual_variables(ctx), :proxy)
end

@testitem "Context: get_variable with an IndexedVariable" begin
    import GraphPPL: Context, VariableNodeLabel, IndexedVariable, set_variable!, get_variable

    ctx = Context()
    set_variable!(ctx, VariableNodeLabel(1), :x, nothing)
    set_variable!(ctx, VariableNodeLabel(2), :y, 2)
    @test get_variable(ctx, IndexedVariable(:x, nothing)) === VariableNodeLabel(1)
    @test get_variable(ctx, IndexedVariable(:y, 2)) === VariableNodeLabel(2)
    @test get_variable(ctx, IndexedVariable(:y, nothing)) === get_variable(ctx, :y)
end

@testitem "Context: factor nodes and children (4.9 getindex with FactorID)" begin
    import GraphPPL:
        Context,
        FactorID,
        FactorNodeLabel,
        FactorNodeCreationOptions,
        add_factor_node!,
        has_factor_node,
        get_factor_node,
        factor_nodes,
        create_child_context,
        has_child,
        get_child,
        children,
        get_functional_form,
        get_index

    ctx = Context()
    @test !has_child(ctx, FactorID(sum, 1))
    @test_throws KeyError get_child(ctx, sum, 1)
    child = create_child_context(ctx, sum, FactorNodeCreationOptions(), (;))
    @test has_child(ctx, FactorID(sum, 1)) && has_child(ctx, sum, 1)
    @test get_child(ctx, sum, 1) === child && get_child(ctx, FactorID(sum, 1)) === child
    @test children(ctx)[FactorID(sum, 1)] === child

    # Factor nodes and children of one `fform` share one counter (C2)
    @test !has_factor_node(ctx, sum, 2)
    id = add_factor_node!(ctx, sum, FactorNodeLabel(5))
    @test id == FactorID(sum, 2)
    @test get_functional_form(id) === sum && get_index(id) == 2
    @test has_factor_node(ctx, sum, 2) && !has_child(ctx, sum, 2)
    @test get_factor_node(ctx, sum, 2) === FactorNodeLabel(5) && get_factor_node(ctx, id) === FactorNodeLabel(5)
    @test factor_nodes(ctx)[id] === FactorNodeLabel(5)
    @test_throws KeyError get_factor_node(ctx, sum, 3)

    @test sprint(show, id) == "(sum, 2)"
end

@testitem "Factors of an object are counted and identified by its type, never by its value (4.9)" begin
    import GraphPPL: Context, FactorID, FactorNodeLabel, add_factor_node!, has_factor_node, get_factor_node, factor_key, get_index

    # An object whose value must not be hashed or compared, as one holding arrays traced by a compiler
    struct UnhashablePrior
        parameters::Vector{Float64}
    end
    Base.hash(::UnhashablePrior, ::UInt) = error("the value of this object must not be hashed")
    Base.:(==)(::UnhashablePrior, ::UnhashablePrior) = error("the value of this object must not be compared")

    @test factor_key(sum) === sum
    @test factor_key(Context) === Context
    @test factor_key(UnhashablePrior([1.0])) === UnhashablePrior

    ctx = Context()
    a, b = UnhashablePrior([1.0]), UnhashablePrior([1.0])
    ida = add_factor_node!(ctx, a, FactorNodeLabel(1))
    idb = add_factor_node!(ctx, b, FactorNodeLabel(2))
    @test (get_index(ida), get_index(idb)) == (1, 2)
    @test ida != idb

    @test get_factor_node(ctx, a, 1) == FactorNodeLabel(1)
    @test get_factor_node(ctx, b, 2) == FactorNodeLabel(2)
    @test has_factor_node(ctx, FactorID(a, 2))
    @test !has_factor_node(ctx, FactorID(a, 3))

    # Functions and types are counted separately from each other and from objects
    @test get_index(add_factor_node!(ctx, sum, FactorNodeLabel(3))) == 1
    @test get_index(add_factor_node!(ctx, Context, FactorNodeLabel(4))) == 1
    @test get_index(add_factor_node!(ctx, sum, FactorNodeLabel(5))) == 2
end

@testitem "Context: the child keeps the proxies of the Markov blanket (4.9 copy_markov_blanket_to_child_context)" setup = [TestUtils] begin
    import GraphPPL:
        create_child_context, get_context, get_or_create!, proxy_label, has_variable, get_variable, FactorNodeCreationOptions

    function child end

    # Do not copy constant variables
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    child_context = create_child_context(ctx, child, FactorNodeCreationOptions(), (in = 1,))
    @test !has_variable(child_context, :in)

    # Do not copy vector valued constant variables
    child_context = create_child_context(ctx, child, FactorNodeCreationOptions(), (in = [1, 2, 3],))
    @test !has_variable(child_context, :in)

    # Copy ProxyLabel variables to child context
    xref = get_or_create!(model, ctx, :x, nothing)
    xref = proxy_label(:x, xref, nothing)
    child_context = create_child_context(ctx, child, FactorNodeCreationOptions(), (in = xref,))
    @test get_variable(child_context, :in) == xref
end

@testitem "get_context(::Model) (4.9)" setup = [TestUtils] begin
    import GraphPPL: Context, get_context, add_variable_node!, get_variable, get_functional_form, create_model

    model = TestUtils.create_test_model()
    @test get_context(model) isa Context
    @test get_functional_form(get_context(model)) === identity
    x = add_variable_node!(model, get_context(model), :x, nothing)
    @test get_variable(get_context(model), :x) === x

    # The root context of a model has the model function as its functional form
    model = create_model(TestUtils.outer())
    @test get_functional_form(get_context(model)) === TestUtils.outer
end

@testitem "get_path_to_root(::Context) (4.9)" setup = [TestUtils] begin
    import GraphPPL: create_model, Context, get_path_to_root, get_context, get_child

    ctx = Context()
    @test get_path_to_root(ctx) == [ctx]

    model = create_model(TestUtils.outer())
    ctx = get_context(model)
    inner_context = get_child(ctx, TestUtils.inner, 1)
    inner_inner_context = get_child(inner_context, TestUtils.inner_inner, 1)
    @test get_path_to_root(inner_inner_context) == [inner_inner_context, inner_context, ctx]
end

@testitem "Context invariants C1 to C5" setup = [TestUtils] begin
    import GraphPPL:
        Context,
        VariableNodeLabel,
        get_context,
        get_child,
        get_parent,
        get_depth,
        children,
        factor_nodes,
        get_variable,
        set_variable!,
        get_or_create!,
        create_model,
        get_index

    # C1: one kind for each name
    model = TestUtils.create_test_model()
    ctx = get_context(model)
    get_or_create!(model, ctx, :x, nothing)
    @test_throws "already an individual variable" get_or_create!(model, ctx, :x, 1)
    get_or_create!(model, ctx, :y, 1)
    @test_throws "already a vector variable" get_or_create!(model, ctx, :y, nothing)
    @test_throws "already a vector variable" get_or_create!(model, ctx, :y, 1, 1)

    # C2: unique FactorIDs, indices 1, 2, 3, ... for each `fform`. C3: tree.
    model = create_model(TestUtils.outer())
    ctx = get_context(model)
    function check_tree(context)
        for (id, child) in pairs(children(context))
            @test get_child(context, id) === child
            @test get_parent(child) === context
            @test get_depth(child) == get_depth(context) + 1
            check_tree(child)
        end
    end
    check_tree(ctx)
    ids = vcat(collect(keys(children(ctx))), collect(keys(factor_nodes(ctx))))
    @test allunique(ids)
    for fform in unique(map(GraphPPL.get_functional_form, ids))
        indices = sort([get_index(id) for id in ids if GraphPPL.factor_key(GraphPPL.get_functional_form(id)) == GraphPPL.factor_key(fform)])
        @test indices == collect(1:length(indices))
    end

    # C4: a context holds labels, not node data
    @test fieldtype(Context, :individual_variables) <: GraphPPL.UnorderedDictionary{Symbol, VariableNodeLabel}
    @test fieldtype(Context, :factor_nodes) <: GraphPPL.UnorderedDictionary{GraphPPL.FactorID, GraphPPL.FactorNodeLabel}

    # C5: type stability
    ctx = Context()
    set_variable!(ctx, VariableNodeLabel(1), :v, 1)
    @test (@inferred get_variable(ctx, :v, 1)) === VariableNodeLabel(1)
end
