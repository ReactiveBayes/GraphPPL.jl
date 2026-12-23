@testitem "Empty meta" begin
    import GraphPPL: MetaPlugin, EmptyMeta

    @test MetaPlugin() == MetaPlugin(EmptyMeta)
    @test MetaPlugin(nothing) == MetaPlugin(EmptyMeta)
end

@testitem "@meta macro pipeline" setup = [TestUtils] begin
    using Distributions
    using GraphPPL

    import GraphPPL: create_model, with_plugins, get_extra, has_extra, PluginsCollection, MetaPlugin, apply_meta!

    struct SomeMeta end

    # Test constraints macro with single variables and no nesting
    metaspec = @meta begin
        Normal(x, y, z) -> SomeMeta()
        x -> SomeMeta()
        y -> (meta = SomeMeta(), other = 1)
    end
    model = create_model(with_plugins(TestUtils.simple_model(), PluginsCollection(MetaPlugin(metaspec), TestUtils.OtherExtraPlugin())))
    ctx = GraphPPL.get_context(model)

    @test !has_extra(TestUtils.node_data(model, GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 1)), :meta)
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)), :meta) == SomeMeta()

    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(ctx, :x)), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(ctx, :y)), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(ctx, :y)), :other) == 1

    # Test meta macro with single variables and no nesting
    metaobj = @meta begin
        Gamma(w) -> SomeMeta()
    end
    model = create_model(with_plugins(TestUtils.outer(), PluginsCollection(MetaPlugin(metaobj))))
    ctx = GraphPPL.get_context(model)

    for node in GraphPPL.filter_factors(GraphPPL.as_node(Gamma) & GraphPPL.as_context(TestUtils.outer), model)
        @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    end

    # Test meta macro with nested model
    metaobj = @meta begin
        for meta in TestUtils.inner
            α -> SomeMeta()
        end
    end
    model = create_model(with_plugins(TestUtils.outer(), PluginsCollection(MetaPlugin(metaobj))))
    ctx = GraphPPL.get_context(model)

    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(ctx, :y)), :meta) == SomeMeta()

    # Test with specifying specific submodel
    metaobj = @meta begin
        for meta in (TestUtils.child_model, 1)
            Normal(in, out) -> SomeMeta()
        end
    end
    model = create_model(with_plugins(TestUtils.parent_model(), PluginsCollection(MetaPlugin(metaobj))))
    ctx = GraphPPL.get_context(model)

    @test get_extra(TestUtils.node_data(model, GraphPPL.get_factor_node(GraphPPL.get_child(ctx, TestUtils.child_model, 1), TestUtils.NormalMeanVariance, 1)), :meta) == SomeMeta()
    for i in 2:99
        @test !has_extra(TestUtils.node_data(model, GraphPPL.get_factor_node(GraphPPL.get_child(ctx, TestUtils.child_model, i), TestUtils.NormalMeanVariance, 1)), :meta)
    end

    # Test with specifying general submodel
    metaobj = @meta begin
        for meta in TestUtils.child_model
            Normal(in, out) -> SomeMeta()
        end
    end
    model = create_model(with_plugins(TestUtils.parent_model(), PluginsCollection(MetaPlugin(metaobj))))
    ctx = GraphPPL.get_context(model)

    for node in GraphPPL.filter_factors(GraphPPL.as_node(TestUtils.NormalMeanVariance) & GraphPPL.as_context(TestUtils.child_model), model)
        @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    end
end

@testitem "Meta setting via the `where` block" setup = [TestUtils] begin
    using Distributions

    TestUtils.@model function some_model()
        x ~ Beta(1.0, 2.0) where {meta = "Hello, world!"}
    end

    model = GraphPPL.create_model(GraphPPL.with_plugins(some_model(), GraphPPL.PluginsCollection(GraphPPL.MetaPlugin())))
    ctx   = GraphPPL.get_context(model)
    node  = TestUtils.node_data(model, GraphPPL.get_factor_node(ctx, Beta, 1))

    @test GraphPPL.get_extra(node, :meta) == "Hello, world!"
end

@testitem "Meta should save source code " begin
    using Distributions

    meta = @meta begin
        Normal(in, out) -> 1
    end

    source = GraphPPL.source_code(meta)
    # Test key components rather than exact string match
    @test occursin("Normal(in, out)", source)
    @test occursin("1", source)
    @test occursin("->", source)

    @meta function make_meta(a, b, c)
        Normal(in, out) -> 1
    end

    meta_from_function = make_meta(1, 2, 3)
    source = GraphPPL.source_code(meta_from_function)
    # Test key components rather than exact string match
    @test occursin("function make_meta(a, b, c)", source)
    @test occursin("Normal(in, out)", source)
    @test occursin("1", source)
    @test occursin("->", source)
end

@testitem "A NamedTuple meta writes only declared keys" setup = [TestUtils] begin
    import GraphPPL: create_model, with_plugins, get_extra, PluginsCollection, MetaPlugin, UndeclaredMetaKeyError

    struct SomeMeta end

    metaspec = @meta begin
        y -> (meta = SomeMeta(), other = 1)
    end

    # 5.0 (decision 0004): `MetaPlugin` declares only `meta`. Another plugin must declare `other`.
    @test_throws UndeclaredMetaKeyError create_model(with_plugins(TestUtils.simple_model(), PluginsCollection(MetaPlugin(metaspec))))
    @test_throws "no plugin in the model declares the extra field `other`" create_model(
        with_plugins(TestUtils.simple_model(), PluginsCollection(MetaPlugin(metaspec)))
    )

    model = create_model(with_plugins(TestUtils.simple_model(), PluginsCollection(MetaPlugin(metaspec), TestUtils.OtherExtraPlugin())))
    y = GraphPPL.get_variable(GraphPPL.get_context(model), :y)
    @test get_extra(GraphPPL.get_variable_data(model, y), :meta) == SomeMeta()
    @test get_extra(GraphPPL.get_variable_data(model, y), :other) == 1
end
