@testitem "FactorMetaDescriptor" begin
    using Distributions
    import GraphPPL: FactorMetaDescriptor, IndexedVariable

    @test FactorMetaDescriptor(Normal, (:x, :k, :w)) isa FactorMetaDescriptor{<:Tuple}
    @test FactorMetaDescriptor(Gamma, nothing) isa FactorMetaDescriptor{Nothing}
end

@testitem "VariableMetaDescriptor" begin
    import GraphPPL: VariableMetaDescriptor, IndexedVariable

    @test VariableMetaDescriptor(IndexedVariable(:x, nothing)) isa VariableMetaDescriptor
    @test_throws MethodError VariableMetaDescriptor(1)
end

@testitem "MetaObject" begin
    using Distributions
    import GraphPPL: MetaObject, FactorMetaDescriptor, IndexedVariable, VariableMetaDescriptor

    struct SomeMeta end

    @test MetaObject(FactorMetaDescriptor(Normal, (IndexedVariable(:x, nothing), :k, :w)), SomeMeta()) isa
        MetaObject{<:FactorMetaDescriptor, SomeMeta}
    @test MetaObject(FactorMetaDescriptor(Normal, (:x, :k, :w)), (meta = SomeMeta(),)) isa MetaObject{<:FactorMetaDescriptor, <:NamedTuple}
    @test_throws MethodError MetaObject((Normal, (:x, :k, :w)), SomeMeta())

    @test MetaObject(VariableMetaDescriptor(IndexedVariable(:x, nothing)), SomeMeta()) isa MetaObject{<:VariableMetaDescriptor, SomeMeta}
    @test MetaObject(VariableMetaDescriptor(IndexedVariable(:x, nothing)), (meta = SomeMeta(),)) isa
        MetaObject{<:VariableMetaDescriptor, <:NamedTuple}
    @test_throws MethodError MetaObject(:x, SomeMeta())
end

@testitem "MetaSpecification" begin
    import GraphPPL: MetaSpecification

    @test MetaSpecification() isa MetaSpecification
end

@testitem "SpecificSubModelMeta" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: SpecificSubModelMeta, GeneralSubModelMeta, MetaSpecification, IndexedVariable, FactorMetaDescriptor, MetaObject

    struct SomeMeta end

    @test SpecificSubModelMeta(GraphPPL.FactorID(sum, 1), MetaSpecification()) isa SpecificSubModelMeta
    push!(
        SpecificSubModelMeta(GraphPPL.FactorID(sum, 1)),
        MetaObject(FactorMetaDescriptor(Normal, (IndexedVariable(:x, nothing), :k, :w)), SomeMeta())
    )
    push!(
        SpecificSubModelMeta(GraphPPL.FactorID(sum, 1), MetaSpecification()),
        SpecificSubModelMeta(GraphPPL.FactorID(sum, 1), MetaSpecification())
    )
    push!(SpecificSubModelMeta(GraphPPL.FactorID(sum, 1), MetaSpecification()), GeneralSubModelMeta(TestUtils.gcv, MetaSpecification()))
end

@testitem "GeneralSubModelMeta" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        SpecificSubModelMeta,
        GeneralSubModelMeta,
        MetaSpecification,
        IndexedVariable,
        FactorMetaDescriptor,
        MetaObject

    struct SomeMeta end

    @test GeneralSubModelMeta(TestUtils.gcv, MetaSpecification()) isa GeneralSubModelMeta
    push!(
        GeneralSubModelMeta(TestUtils.gcv, MetaSpecification()),
        MetaObject(FactorMetaDescriptor(Normal, (IndexedVariable(:x, nothing), :k, :w)), SomeMeta())
    )
    push!(GeneralSubModelMeta(TestUtils.gcv, MetaSpecification()), SpecificSubModelMeta(GraphPPL.FactorID(sum, 1), MetaSpecification()))
    meta = MetaSpecification()
    push!(meta, GeneralSubModelMeta(TestUtils.gcv, MetaSpecification()))
end

@testitem "filter general and specific submodel meta" begin
    import GraphPPL:
        MetaSpecification, GeneralSubModelMeta, SpecificSubModelMeta, get_specific_submodel_meta, get_general_submodel_meta, FactorID, get_key

    meta = MetaSpecification()
    push!(meta, GeneralSubModelMeta(sin, MetaSpecification()))
    @test length(get_general_submodel_meta(meta)) === 1
    @test length(get_specific_submodel_meta(meta)) === 0

    push!(meta, SpecificSubModelMeta(FactorID(sum, 1), MetaSpecification()))

    @test length(get_general_submodel_meta(meta)) === 1
    @test length(get_specific_submodel_meta(meta)) === 1

    @test get_specific_submodel_meta(meta, FactorID(sum, 1)).tag == FactorID(sum, 1)
    @test get_specific_submodel_meta(meta, FactorID(sum, 5)) === nothing

    @test get_general_submodel_meta(meta, sin).fform == sin
end

@testitem "apply!(::Model, ::Context, ::MetaObject)" setup = [TestUtils] begin
    # 5.0: a plugin must declare the extra fields (decision 0004). `MetaPlugin` declares `meta`, `OtherExtraPlugin` declares `other`.
    meta_model(m) = GraphPPL.with_plugins(m, GraphPPL.PluginsCollection(GraphPPL.MetaPlugin(), TestUtils.OtherExtraPlugin()))
    import GraphPPL:
        create_model,
        apply_meta!,
        has_extra,
        get_extra,
        IndexedVariable,
        MetaObject,
        get_context,
        FactorMetaDescriptor,
        VariableMetaDescriptor,
        as_node

    struct SomeMeta end

    # Test apply for a FactorMeta over a single factor
    model = create_model(meta_model(TestUtils.simple_model()))
    context = get_context(model)
    metadata = MetaObject(
        FactorMetaDescriptor(TestUtils.NormalMeanVariance, (IndexedVariable(:x, nothing), IndexedVariable(:y, nothing))), SomeMeta()
    )
    apply_meta!(model, context, metadata)
    node = last(GraphPPL.filter_factors(as_node(TestUtils.NormalMeanVariance), model))
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    node = first(GraphPPL.filter_factors(as_node(TestUtils.NormalMeanVariance), model))
    @test !has_extra(TestUtils.node_data(model, node), :meta)

    # Test apply for a FactorMeta over a single factor where variables are not specified
    model = create_model(meta_model(TestUtils.simple_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, nothing), SomeMeta())
    apply_meta!(model, context, metadata)
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()

    # Test apply for a FactorMeta over a vector of factors
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, (:x, :y)), SomeMeta())
    apply_meta!(model, context, metadata)
    for node in intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y)))
        @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    end

    # Test apply for a FactorMeta over a vector of factors without specifying variables
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, nothing), SomeMeta())
    apply_meta!(model, context, metadata)
    for node in intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y)))
        @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    end

    # Test apply for a FactorMeta over a single factor with NamedTuple as meta
    model = create_model(meta_model(TestUtils.simple_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(
        FactorMetaDescriptor(TestUtils.NormalMeanVariance, (IndexedVariable(:x, nothing), IndexedVariable(:y, nothing))),
        (meta = SomeMeta(), other = 1)
    )
    apply_meta!(model, context, metadata)
    node = first(intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y))))
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, node), :other) == 1

    # Test apply for a FactorMeta over a single factor with NamedTuple as meta
    model = create_model(meta_model(TestUtils.simple_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, nothing), (meta = SomeMeta(), other = 1))
    apply_meta!(model, context, metadata)
    node = first(intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y))))
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, node), :other) == 1

    # Test apply for a FactorMeta over a vector of factors with NamedTuple as meta
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(
        FactorMetaDescriptor(TestUtils.NormalMeanVariance, (IndexedVariable(:x, nothing), IndexedVariable(:y, nothing))),
        (meta = SomeMeta(), other = 1)
    )
    apply_meta!(model, context, metadata)
    for node in intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y)))
        @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
        @test get_extra(TestUtils.node_data(model, node), :other) == 1
    end

    # Test apply for a FactorMeta over a factor that is specified by an Index
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metadata = MetaObject(
        FactorMetaDescriptor(TestUtils.NormalMeanVariance, (IndexedVariable(:x, 1), IndexedVariable(:y, nothing))),
        (meta = SomeMeta(), other = 1)
    )
    apply_meta!(model, context, metadata)
    node = first(intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)[1]), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y))))
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, node), :other) == 1
    other_node = last(intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)[3]), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y))))
    @test !has_extra(TestUtils.node_data(model, other_node), :meta)

    # Test apply for a FactorMeta over a vector of factors with NamedTuple as meta
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metaobject = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, nothing), (meta = SomeMeta(), other = 1))
    apply_meta!(model, context, metaobject)
    for node in intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y)))
        @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
        @test get_extra(TestUtils.node_data(model, node), :other) == 1
    end

    # Test apply for a VariableMeta
    model = create_model(meta_model(TestUtils.simple_model()))
    context = GraphPPL.get_context(model)
    metaobject = MetaObject(VariableMetaDescriptor(IndexedVariable(:x, nothing)), SomeMeta())
    apply_meta!(model, context, metaobject)
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)), :meta) == SomeMeta()

    # Test apply for a VariableMeta with NamedTuple as meta
    model = create_model(meta_model(TestUtils.simple_model()))
    context = GraphPPL.get_context(model)
    metaobject = MetaObject(VariableMetaDescriptor(IndexedVariable(:x, nothing)), (meta = SomeMeta(), other = 1))
    apply_meta!(model, context, metaobject)
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)), :meta) == SomeMeta()

    # Test apply for a VariableMeta with NamedTuple as meta
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metaobject = MetaObject(VariableMetaDescriptor(IndexedVariable(:x, nothing)), (meta = SomeMeta(), other = 1))
    apply_meta!(model, context, metaobject)
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[1]), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[2]), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[3]), :meta) == SomeMeta()

    # Test apply for a VariableMeta with NamedTuple as meta
    model = create_model(meta_model(TestUtils.vector_model()))
    context = GraphPPL.get_context(model)
    metaobject = MetaObject(VariableMetaDescriptor(IndexedVariable(:x, nothing)), (meta = SomeMeta(), other = 1))
    apply_meta!(model, context, metaobject)
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[1]), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[1]), :other) == 1
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[2]), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[2]), :other) == 1
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[3]), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, GraphPPL.get_variable(context, :x)[3]), :other) == 1
end

@testitem "save_meta!(::Model, ::FactorNodeLabel, ::MetaObject)" setup = [TestUtils] begin
    meta_model(m) = GraphPPL.with_plugins(m, GraphPPL.PluginsCollection(GraphPPL.MetaPlugin(), TestUtils.OtherExtraPlugin()))
    import GraphPPL:
        create_model,
        save_meta!,
        IndexedVariable,
        MetaObject,
        get_extra,
        has_extra,
        get_context,
        FactorMetaDescriptor,
        VariableMetaDescriptor,
        neighbors

    struct SomeMeta end

    # Test save_meta! for a FactorMeta over a single factor
    model = create_model(meta_model(TestUtils.simple_model()))
    context = get_context(model)
    node = first(intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y))))
    metaobj = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, (:x, :y)), SomeMeta())
    save_meta!(model, node, metaobj)
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()

    # Test save_meta! for a FactorMeta with a NamedTuple as meta
    model = create_model(meta_model(TestUtils.simple_model()))
    context = GraphPPL.get_context(model)
    node = first(intersect(TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :x)), TestUtils.neighbors_of(model, GraphPPL.get_variable(context, :y))))
    metaobj = MetaObject(FactorMetaDescriptor(TestUtils.NormalMeanVariance, (:x, :y)), (meta = SomeMeta(), other = 1))
    save_meta!(model, node, metaobj)
    @test get_extra(TestUtils.node_data(model, node), :meta) == SomeMeta()
    @test get_extra(TestUtils.node_data(model, node), :other) == 1
end
