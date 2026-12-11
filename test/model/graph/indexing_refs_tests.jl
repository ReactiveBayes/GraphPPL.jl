@testitem "IndexedVariable" begin
    import GraphPPL: IndexedVariable, CombinedRange, SplittedRange, get_name, get_index

    # Test 1: Test IndexedVariable
    @test IndexedVariable(:x, nothing) isa IndexedVariable

    # Test 2: Test IndexedVariable equality
    lhs = IndexedVariable(:x, nothing)
    rhs = IndexedVariable(:x, nothing)
    @test lhs == rhs
    @test lhs === rhs
    @test lhs != IndexedVariable(:y, nothing)
    @test lhs !== IndexedVariable(:y, nothing)
    @test get_name(IndexedVariable(:x, nothing)) === :x
    @test get_name(IndexedVariable(:x, 1)) === :x
    @test get_name(IndexedVariable(:y, nothing)) === :y
    @test get_name(IndexedVariable(:y, 1)) === :y
    @test get_index(IndexedVariable(:x, nothing)) === nothing
    @test get_index(IndexedVariable(:x, 1)) === 1
    @test get_index(IndexedVariable(:y, nothing)) === nothing
    @test get_index(IndexedVariable(:y, 1)) === 1
end

@testitem "FunctionalIndex" begin
    import GraphPPL: FunctionalIndex

    collection = [1, 2, 3, 4, 5]

    # Test 1: Test FunctionalIndex{:begin}
    index = FunctionalIndex{:begin}(firstindex)
    @test index(collection) === firstindex(collection)

    # Test 2: Test FunctionalIndex{:end}
    index = FunctionalIndex{:end}(lastindex)
    @test index(collection) === lastindex(collection)

    # Test 3: Test FunctionalIndex{:begin} + 1
    index = FunctionalIndex{:begin}(firstindex) + 1
    @test index(collection) === firstindex(collection) + 1

    # Test 4: Test FunctionalIndex{:end} - 1
    index = FunctionalIndex{:end}(lastindex) - 1
    @test index(collection) === lastindex(collection) - 1

    # Test 5: Test FunctionalIndex equality
    lhs = FunctionalIndex{:begin}(firstindex)
    rhs = FunctionalIndex{:begin}(firstindex)
    @test lhs == rhs
    @test lhs === rhs
    @test lhs != FunctionalIndex{:end}(lastindex)
    @test lhs !== FunctionalIndex{:end}(lastindex)

    for N in 1:5
        collection = ones(N)
        @test FunctionalIndex{:nothing}(firstindex)(collection) === firstindex(collection)
        @test FunctionalIndex{:nothing}(lastindex)(collection) === lastindex(collection)
        @test (FunctionalIndex{:nothing}(firstindex) + 1)(collection) === firstindex(collection) + 1
        @test (FunctionalIndex{:nothing}(lastindex) - 1)(collection) === lastindex(collection) - 1
        @test (FunctionalIndex{:nothing}(firstindex) + 1 - 2 + 3)(collection) === firstindex(collection) + 1 - 2 + 3
        @test (FunctionalIndex{:nothing}(lastindex) - 1 + 2 - 3)(collection) === lastindex(collection) - 1 + 2 - 3
    end

    @test repr(FunctionalIndex{:begin}(firstindex)) === "(begin)"
    @test repr(FunctionalIndex{:begin}(firstindex) + 1) === "((begin) + 1)"
    @test repr(FunctionalIndex{:begin}(firstindex) - 1) === "((begin) - 1)"
    @test repr(FunctionalIndex{:begin}(firstindex) - 1 + 1) === "(((begin) - 1) + 1)"

    @test repr(FunctionalIndex{:end}(lastindex)) === "(end)"
    @test repr(FunctionalIndex{:end}(lastindex) + 1) === "((end) + 1)"
    @test repr(FunctionalIndex{:end}(lastindex) - 1) === "((end) - 1)"
    @test repr(FunctionalIndex{:end}(lastindex) - 1 + 1) === "(((end) - 1) + 1)"

    @test isbitstype(typeof((FunctionalIndex{:begin}(firstindex) + 1)))
    @test isbitstype(typeof((FunctionalIndex{:begin}(firstindex) - 1)))
    @test isbitstype(typeof((FunctionalIndex{:begin}(firstindex) + 1 + 1)))
    @test isbitstype(typeof((FunctionalIndex{:begin}(firstindex) - 1 + 1)))
end

@testitem "FunctionalRange" begin
    import GraphPPL: FunctionalIndex

    collection = [1, 2, 3, 4, 5]

    range = FunctionalIndex{:begin}(firstindex):FunctionalIndex{:end}(lastindex)
    @test collection[range] == collection

    range = (FunctionalIndex{:begin}(firstindex) + 1):(FunctionalIndex{:end}(lastindex) - 1)
    @test collection[range] == collection[(begin + 1):(end - 1)]

    for i in 1:length(collection)
        _range = i:FunctionalIndex{:end}(lastindex)
        @test collection[_range] == collection[i:end]
    end

    for i in 1:length(collection)
        _range = FunctionalIndex{:begin}(firstindex):i
        @test collection[_range] == collection[begin:i]
    end
end

@testitem "Lift index" begin
    import GraphPPL: lift_index, True, False, checked_getindex

    @test lift_index(True(), nothing, nothing) === nothing
    @test lift_index(True(), (1,), nothing) === (1,)
    @test lift_index(True(), nothing, (1,)) === (1,)
    @test lift_index(True(), (2,), (1,)) === (2,)
    @test lift_index(True(), (2, 2), (1,)) === (2, 2)

    @test lift_index(False(), nothing, nothing) === nothing
    @test lift_index(False(), (1,), nothing) === nothing
    @test lift_index(False(), nothing, (1,)) === (1,)
    @test lift_index(False(), (2,), (1,)) === (1,)
    @test lift_index(False(), (2, 2), (1,)) === (1,)

    import GraphPPL: proxy_label, lift_index, unroll, ProxyLabel

    struct LiftingTest end

    GraphPPL.is_proxied(::Type{LiftingTest}) = GraphPPL.True()

    function GraphPPL.unroll(proxy::ProxyLabel, ::LiftingTest, index, maycreate, liftedindex)
        if liftedindex === nothing
            return checked_getindex("Hello", index)
        else
            return checked_getindex("World", index)
        end
    end

    @test unroll(proxy_label(:x, LiftingTest(), nothing, True())) === "Hello"
    @test unroll(proxy_label(:x, LiftingTest(), (1,), True())) === 'W'
    @test unroll(proxy_label(:r, proxy_label(:x, proxy_label(:z, LiftingTest(), nothing), (3,), True()), nothing)) === 'r'
    @test unroll(
        proxy_label(:r, proxy_label(:x, proxy_label(:w, proxy_label(:z, LiftingTest(), nothing), (2:3,), True()), (1,), False()), nothing)
    ) === 'o'
end

@testitem "`VariableRef` iterators interface" setup = [TestUtils] begin
    import GraphPPL: VariableRef, get_context, VariableNodeCreationOptions, FactorNodeCreationOptions, VariableKindData, get_or_create!

    @testset "Missing internal and external collections" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))

        @test @inferred(Base.IteratorSize(xref)) === Base.SizeUnknown()
        @test @inferred(Base.IteratorEltype(xref)) === Base.EltypeUnknown()
        @test @inferred(Base.eltype(xref)) === Any
    end

    @testset "Existing internal and external collections" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xcollection = get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, 1)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (1,), xcollection)

        @test @inferred(Base.IteratorSize(xref)) === Base.HasShape{1}()
        @test @inferred(Base.IteratorEltype(xref)) === Base.HasEltype()
        @test @inferred(Base.eltype(xref)) === GraphPPL.VariableNodeLabel
    end

    @testset "Missing internal but existing external collections" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :x, (nothing,), [1.0 1.0; 1.0 1.0])

        @test @inferred(Base.IteratorSize(xref)) === Base.HasShape{2}()
        @test @inferred(Base.IteratorEltype(xref)) === Base.HasEltype()
        @test @inferred(Base.eltype(xref)) === Float64
    end
end

@testitem "`VariableRef` in combination with `ProxyLabel` should create variables in the model" setup = [TestUtils] begin
    import GraphPPL:
        VariableRef,
        make_variable_ref,
        get_context,
        get_if_created,
        unroll,
        set_may_create,
        ProxyLabel,
        VariableNodeLabel,
        proxy_label,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        VariableKindRandom,
        VariableKindData,
        get_variable_data,
        get_factor_data,
        is_kind,
        MissingCollection,
        get_or_create!

    using Distributions, Static

    @testset "Individual variable creation" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        @test_throws "The variable `x` has been used, but has not been instantiated." get_if_created(model, ctx, xref)
        x = unroll(proxy_label(:p, xref, nothing, True()))
        @test x isa VariableNodeLabel
        @test x === GraphPPL.get_variable(ctx, :x)
        @test is_kind(get_variable_data(model, x), VariableKindRandom)
        @test get_if_created(model, ctx, xref) === GraphPPL.get_variable(ctx, :x)

        zref = VariableRef(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :z, (nothing,), MissingCollection())
        # @test_throws "The variable `z` has been used, but has not been instantiated." get_if_created(model, ctx, zref)
        # The label above SHOULD NOT throw, since it has been instantiated with the `MissingCollection`

        # Top level `False` should not play a role here really, but is also essential
        # The bottom level `True` does allow the creation of the variable and the top-level `False` should only fetch
        z = unroll(proxy_label(:r, proxy_label(:w, zref, nothing, True()), nothing, False()))
        @test z isa VariableNodeLabel
        @test z === GraphPPL.get_variable(ctx, :z)
        @test is_kind(get_variable_data(model, z), VariableKindData)
        @test get_if_created(model, ctx, zref) === GraphPPL.get_variable(ctx, :z)
    end

    @testset "Vectored variable creation" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        @test_throws "The variable `x` has been used, but has not been instantiated." get_if_created(model, ctx, xref)
        for i in 1:10
            x = unroll(proxy_label(:x, xref, (i,), True()))
            @test x isa VariableNodeLabel
            @test x === GraphPPL.get_variable(ctx, :x)[i]
            @test get_if_created(model, ctx, xref) === GraphPPL.get_variable(ctx, :x)
        end
        @test length(xref) === 10
        @test firstindex(xref) === 1
        @test lastindex(xref) === 10
        @test collect(eachindex(xref)) == collect(1:10)
        @test size(xref) === (10,)
    end

    @testset "Tensor variable creation" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        @test_throws "The variable `x` has been used, but has not been instantiated." get_if_created(model, ctx, xref)
        for i in 1:10, j in 1:10
            xij = unroll(proxy_label(:x, xref, (i, j), True()))
            @test xij isa VariableNodeLabel
            @test xij === GraphPPL.get_variable(ctx, :x)[i, j]
            @test get_if_created(model, ctx, xref) === GraphPPL.get_variable(ctx, :x)
        end
        @test length(xref) === 100
        @test firstindex(xref) === 1
        @test lastindex(xref) === 100
        @test collect(eachindex(xref)) == collect(CartesianIndices((1:10, 1:10)))
        @test size(xref) === (10, 10)
    end

    @testset "Variable should not be created if the `creation` flag is set to `False`" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        # `x` is not created here, should fail during `unroll`
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        @test_throws "The variable `x` has been used, but has not been instantiated." get_if_created(model, ctx, xref)
        @test_throws "The variable `x` has been used, but has not been instantiated" unroll(proxy_label(:x, xref, nothing, False()))
        # Force create `x`
        get_or_create!(model, ctx, VariableNodeCreationOptions(), :x, nothing)
        # Since `x` has been created the `False` flag should not throw
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        @test GraphPPL.get_variable(ctx, :x) === unroll(proxy_label(:x, xref, nothing, False()))
        @test get_if_created(model, ctx, xref) === GraphPPL.get_variable(ctx, :x)
    end

    @testset "Variable should be created if the `Atomic` fform is used as a first argument with `make_variable_ref`" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        # `x` is not created here, but `make_variable_ref` takes into account the `Atomic/Composite`
        # we always create a variable when used with `Atomic`
        xref = make_variable_ref(Normal, model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        # `@inferred` here is important for simple use cases like `x ~ Normal(0, 1)`, so 
        # `x` can be inferred properly
        @test GraphPPL.get_variable(ctx, :x) === @inferred(unroll(proxy_label(:x, xref, nothing, False())))
    end

    @testset "It should be possible to toggle `maycreate` flag" begin
        model = TestUtils.create_test_model()
        ctx = get_context(model)
        xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
        # The first time should throw since the variable has not been instantiated yet
        @test_throws "The variable `x` has been used, but has not been instantiated." unroll(proxy_label(:x, xref, nothing, False()))
        # Even though the `maycreate` flag is set to `True`, the `set_may_create` should overwrite it with `False`
        @test_throws "The variable `x` has been used, but has not been instantiated." unroll(
            set_may_create(proxy_label(:x, xref, nothing, True()), False())
        )

        # Even though the `maycreate` flag is set to `False`, the `set_may_create` should overwrite it with `True`
        @test unroll(set_may_create(proxy_label(:x, xref, nothing, False()), True())) === GraphPPL.get_variable(ctx, :x)
        # At this point the variable should be created
        @test unroll(proxy_label(:x, xref, nothing, False())) === GraphPPL.get_variable(ctx, :x)
        @test unroll(proxy_label(:x, xref, nothing, True())) === GraphPPL.get_variable(ctx, :x)

        @test set_may_create(1, True()) === 1
        @test set_may_create(1, False()) === 1
    end
end

@testitem "`VariableRef` comparison" setup = [TestUtils] begin
    import GraphPPL:
        VariableRef,
        make_variable_ref,
        get_context,
        get_if_created,
        unroll,
        ProxyLabel,
        VariableNodeLabel,
        proxy_label,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        VariableKindRandom,
        VariableKindData,
        get_variable_data,
        get_factor_data,
        is_kind,
        MissingCollection,
        get_or_create!

    using Distributions

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
    @test xref == xref
    @test_throws(
        "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time.",
        xref != 1
    )
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." 1 !=
        xref
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." xref ==
        1
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." 1 ==
        xref
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." xref >
        0
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." 0 <
        xref
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." "something" ==
        xref
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." 10 >
        xref
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." xref <
        10
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." 0 <=
        xref
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." xref >=
        0
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." xref <=
        0
    @test_throws "Comparing Factor Graph variable `x` with a value. This is not possible as the value of `x` is not known at model construction time." 0 >=
        xref

    xref = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (1, 2))
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." xref !=
        1
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." 1 !=
        xref
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." xref ==
        1
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." 1 ==
        xref
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." xref >
        0
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." 0 <
        xref
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." "something" ==
        xref
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." 10 >
        xref
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." xref <
        10
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." 0 <=
        xref
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." xref >=
        0
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." xref <=
        0
    @test_throws "Comparing Factor Graph variable `x[1,2]` with a value. This is not possible as the value of `x[1,2]` is not known at model construction time." 0 >=
        xref
end
@testitem "`VariableRef` equality ignores the creation options (as in 4.9)" setup = [TestUtils] begin
    import GraphPPL: VariableRef, get_context, VariableNodeCreationOptions, VariableKindData

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    a = VariableRef(model, ctx, VariableNodeCreationOptions(), :x, (nothing,))
    b = VariableRef(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :x, (nothing,))
    @test a == b
    @test a != VariableRef(model, ctx, VariableNodeCreationOptions(), :y, (nothing,))
end

@testitem "Equal `ProxyLabel`s have equal hashes (maycreate is ignored)" setup = [TestUtils] begin
    import GraphPPL: ProxyLabel, VariableNodeLabel
    using Static

    a = ProxyLabel(:x, VariableNodeLabel(1), nothing, True())
    b = ProxyLabel(:x, VariableNodeLabel(1), nothing, False())
    @test a == b
    @test hash(a) == hash(b)
    @test length(Set([a, b])) == 1
end
