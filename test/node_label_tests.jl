@testitem "VariableNodeLabel properties" setup = [TestUtils] begin
    # main: "NodeLabel properties". A 5.0 label has no name (the name is in the node data), so `to_symbol` is not tested.
    # main: "getname(::NodeLabel)" and "generate_nodelabel(::Model, ::Symbol)" are not ported: the storage gives
    # the labels (test/storage), and the node data has the name.
    import GraphPPL: VariableNodeLabel, FactorNodeLabel

    xref = VariableNodeLabel(1)
    @test length(xref) === 1
    @test size(xref) === ()
    @test collect(xref) == [xref]
    @test broadcast(identity, xref) === xref
    @test xref == VariableNodeLabel(1) && hash(xref) == hash(VariableNodeLabel(1))

    y = VariableNodeLabel(2)
    @test xref < y
    @test sort([y, xref]) == [xref, y]
    @test FactorNodeLabel(1) < FactorNodeLabel(2)
end

@testitem "proxy labels" setup = [TestUtils] begin
    import GraphPPL: VariableNodeLabel, ProxyLabel, proxy_label, get_name, unroll, ResizableArray, FunctionalIndex

    # A 5.0 label has no name. The error message names the variable through the proxy (`x`); 4.9 used the name
    # in the label (`y`).
    y = VariableNodeLabel(1)

    let p = proxy_label(:x, y, nothing)
        @test last(p) === y
        @test get_name(p) === :x
    end

    let p = proxy_label(:x, y, (1,))
        @test_throws "Indexing a single node label `x` with an index `[1]` is not allowed" unroll(p)
    end

    let p = proxy_label(:x, y, (1, 2))
        @test_throws "Indexing a single node label `x` with an index `[1, 2]` is not allowed" unroll(p)
    end

    let p = proxy_label(:r, proxy_label(:x, y, nothing), nothing)
        @test last(p) === y
        @test get_name(p) === :r
    end

    for n in (5, 10)
        s = ResizableArray(VariableNodeLabel, Val(1))

        for i in 1:n
            s[i] = VariableNodeLabel(i)
        end

        let p = proxy_label(:x, s, nothing)
            @test last(p) === s
            @test all(i -> p[i] === s[i], 1:length(s))
            @test unroll(p) === s
        end

        for i in 1:5
            let p = proxy_label(:r, proxy_label(:x, s, (i,)), nothing)
                @test unroll(p) === s[i]
            end
        end

        let p = proxy_label(:r, proxy_label(:x, s, (2:4,)), (2,))
            @test unroll(p) === s[3]
        end
        let p = proxy_label(:x, s, (2:4,))
            @test p[1] === s[2]
        end
    end

    for n in (5, 10)
        s = ResizableArray(VariableNodeLabel, Val(1))

        for i in 1:n
            s[i] = VariableNodeLabel(i)
        end

        let p = proxy_label(:x, s, FunctionalIndex{:begin}(firstindex))
            @test unroll(p) === s[begin]
        end
    end
end

@testitem "data_label" setup = [TestUtils] begin
    import GraphPPL: get_context, data_label, VariableNodeCreationOptions, FactorNodeCreationOptions, VariableKindData, VariableKindRandom, unroll, proxy_label

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    ylabel = data_label(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :y)
    yvar = unroll(ylabel)
    @test GraphPPL.has_variable(ctx, :y) && GraphPPL.get_variable(ctx, :y) === yvar
    @test GraphPPL.num_variables(model) === 1
    # subsequent unroll should return the same variable
    unroll(ylabel)
    @test GraphPPL.has_variable(ctx, :y) && GraphPPL.get_variable(ctx, :y) === yvar
    @test GraphPPL.num_variables(model) === 1

    yvlabel = data_label(model, ctx, VariableNodeCreationOptions(kind = VariableKindData), :yv, [1, 2, 3])
    for i in 1:3
        yvvar = unroll(proxy_label(:yv, yvlabel, (i,)))
        @test GraphPPL.has_variable(ctx, :yv) && GraphPPL.get_variable(ctx, :yv)[i] === yvvar
        @test GraphPPL.num_variables(model) === 1 + i
    end
    # Incompatible data indices
    @test_throws "The index `[4]` is not compatible with the underlying collection provided for the label `yv`" unroll(
        proxy_label(:yv, yvlabel, (4,))
    )
    @test_throws "The underlying data provided for `yv` is `3-element Vector{Int64}`" unroll(proxy_label(:yv, yvlabel, (4,)))

    @test_throws "`data_label` only supports `VariableKindData` in `VariableNodeCreationOptions`" data_label(model, ctx, VariableNodeCreationOptions(), :z)
    @test_throws "`data_label` only supports `VariableKindData` in `VariableNodeCreationOptions`" data_label(
        model, ctx, VariableNodeCreationOptions(kind = VariableKindRandom), :z
    )
end

@testitem "contains_node_label" setup = [TestUtils] begin
    import GraphPPL: create_model, get_context, get_or_create!, contains_node_label, VariableNodeCreationOptions, FactorNodeCreationOptions, True, False, MixedArguments

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    a = get_or_create!(model, ctx, :x, nothing)
    b = get_or_create!(model, ctx, VariableNodeCreationOptions(kind = :data), :x, nothing)
    c = 1.0

    # Test 1. Tuple based input
    @test contains_node_label((a, b, c)) === True()
    @test contains_node_label((a, b)) === True()
    @test contains_node_label((a,)) === True()
    @test contains_node_label((b,)) === True()
    @test contains_node_label((c,)) === False()

    # Test 2. Named tuple based input
    @test @inferred(contains_node_label((; a = a, b = b, c = c))) === True()
    @test @inferred(contains_node_label((; a = a, b = b))) === True()
    @test @inferred(contains_node_label((; a = a))) === True()
    @test @inferred(contains_node_label((; b = b))) === True()
    @test @inferred(contains_node_label((; c = c))) === False()

    # Test 3. MixedArguments based input
    @test @inferred(contains_node_label(MixedArguments((), (; a = a, b = b, c = c)))) === True()
    @test @inferred(contains_node_label(MixedArguments((), (; a = a, b = b)))) === True()
    @test @inferred(contains_node_label(MixedArguments((), (; a = a)))) === True()
    @test @inferred(contains_node_label(MixedArguments((), (; b = b)))) === True()
    @test @inferred(contains_node_label(MixedArguments((), (; c = c)))) === False()

    @test @inferred(contains_node_label(MixedArguments((a,), (; b = b, c = c)))) === True()
    @test @inferred(contains_node_label(MixedArguments((c,), (; a = a, b = b)))) === True()
    @test @inferred(contains_node_label(MixedArguments((b,), (; a = a)))) === True()
    @test @inferred(contains_node_label(MixedArguments((c,), (; b = b)))) === True()
    @test @inferred(contains_node_label(MixedArguments((c,), (;)))) === False()
    @test @inferred(contains_node_label(MixedArguments((), (; c = c)))) === False()
end