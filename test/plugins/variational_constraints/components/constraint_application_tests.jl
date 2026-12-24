@testitem "is_factorized || is_constant" setup = [TestUtils] begin
    import GraphPPL:
        is_constant, is_factorized, create_model, with_plugins, get_context, get_or_create!, get_variables, VariableNodeCreationOptions

    m = TestUtils.create_test_model(plugins = GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin()))
    ctx = get_context(m)
    x = get_or_create!(m, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :x, nothing)
    @test is_factorized(TestUtils.node_data(m, x))

    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(with_plugins(model_fn(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
        for label in get_variables(model)
            nodedata = TestUtils.node_data(model, label)
            if is_constant(nodedata)
                @test is_factorized(nodedata)
            else
                @test !is_factorized(nodedata)
            end
        end
    end
end

@testitem "mean_field_constraint!" setup = [TestUtils] begin
    import GraphPPL: mean_field_constraint!, BoundedBitSetTuple, contents

    # Test 1: Basic mean field constraint
    bitset = BoundedBitSetTuple(3)
    fill!(contents(bitset), true)

    mean_field_constraint!(bitset)
    for i in 1:3
        for j in 1:3
            if i == j
                @test bitset[i, j]
            else
                @test !bitset[i, j]
            end
        end
    end

    # Test 2: Mean field constraint with specific index
    bitset = BoundedBitSetTuple(3)
    fill!(contents(bitset), true)

    mean_field_constraint!(bitset, 2)
    # Check that row/column 2 is all zeros except for [2,2]
    for i in 1:3
        for j in 1:3
            if i == 2 && j == 2
                @test bitset[i, j]
            elseif i == 2 || j == 2
                @test !bitset[i, j]
            else
                @test bitset[i, j]
            end
        end
    end

    # Test 3: Mean field constraint with multiple indices
    bitset = BoundedBitSetTuple(4)
    fill!(contents(bitset), true)

    mean_field_constraint!(bitset, (1, 3))
    for i in 1:4
        for j in 1:4
            if (i == 1 && j == 1) || (i == 3 && j == 3)
                @test bitset[i, j]
            elseif i == 1 || j == 1 || i == 3 || j == 3
                @test !bitset[i, j]
            else
                @test bitset[i, j]
            end
        end
    end
end

@testitem "partition_clusters" begin
    import GraphPPL: partition_clusters

    columns(cols...) = BitMatrix(reduce(hcat, cols))

    # Valid partitions: the clusters are in the sequence of their first interface
    @test partition_clusters(columns([1, 0, 0], [0, 1, 1], [0, 1, 1])) == [[1], [2, 3]]
    @test partition_clusters(columns([1, 0, 1], [0, 1, 0], [1, 0, 1])) == [[1, 3], [2]]
    @test partition_clusters(columns([1, 0, 0], [0, 1, 0], [0, 0, 1])) == [[1], [2], [3]]
    @test partition_clusters(trues(3, 3)) == [[1, 2, 3]]
    @test partition_clusters(falses(0, 0)) == []

    # An index in no cluster, and an index in more than one cluster
    @test partition_clusters(columns([1, 0, 0], [0, 1, 0], [0, 0, 0])) === nothing
    @test partition_clusters(columns([1, 1, 0], [1, 1, 1], [0, 1, 1])) === nothing
end

# @testitem "materialize_is_factorized_neighbors!" setup = [TestUtils] begin
#     import GraphPPL: materialize_is_factorized_neighbors!, BoundedBitSetTuple, NodeData, is_factorized, AbstractNodeData

#     # Mock implementation
#     mutable struct MockNodeData <: AbstractNodeData
#         factorized::Bool
#     end

#     GraphPPL.is_factorized(n::MockNodeData) = n.factorized

#     # Test 1: All factorized neighbors
#     bitset = BoundedBitSetTuple(3)
#     fill!(bitset.contents, true)
#     neighbors = [MockNodeData(true), MockNodeData(true), MockNodeData(true)]

#     materialize_is_factorized_neighbors!(bitset, neighbors)
#     for i in 1:3
#         for j in 1:3
#             if i == j
#                 @test bitset[i, j]
#             else
#                 @test !bitset[i, j]
#             end
#         end
#     end

#     # Test 2: Mixed factorized/non-factorized neighbors
#     bitset = BoundedBitSetTuple(3)
#     fill!(bitset.contents, true)
#     neighbors = [MockNodeData(true), MockNodeData(false), MockNodeData(true)]

#     materialize_is_factorized_neighbors!(bitset, neighbors)
#     for i in 1:3
#         for j in 1:3
#             if (i == j) || (i != 1 && i != 3 && j != 1 && j != 3)
#                 @test bitset[i, j]
#             elseif (i == 1 || i == 3 || j == 1 || j == 3) && i != j
#                 @test !bitset[i, j]
#             end
#         end
#     end

#     # Test 3: No factorized neighbors
#     bitset = BoundedBitSetTuple(3)
#     fill!(bitset.contents, true)
#     neighbors = [MockNodeData(false), MockNodeData(false), MockNodeData(false)]

#     materialize_is_factorized_neighbors!(bitset, neighbors)
#     for i in 1:3
#         for j in 1:3
#             @test bitset[i, j]
#         end
#     end
# end

@testitem "convert_to_bitsets" setup = [TestUtils] begin
    using BitSetTuples
    import GraphPPL:
        create_model,
        with_plugins,
        ResolvedFactorizationConstraint,
        ResolvedConstraintLHS,
        ResolvedFactorizationConstraintEntry,
        ResolvedIndexedVariable,
        SplittedRange,
        CombinedRange,
        apply_constraints!

    model = create_model(GraphPPL.with_plugins(TestUtils.outer(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    inner_context = GraphPPL.get_child(context, TestUtils.inner, 1)
    inner_inner_context = GraphPPL.get_child(inner_context, TestUtils.inner_inner, 1)

    normal_node = GraphPPL.get_factor_node(inner_inner_context, TestUtils.NormalMeanVariance, 1)
    neighbors = GraphPPL.factor_neighbor_data(model, normal_node)

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:w, 2:3, context),)),
            (
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, 2, context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, 3, context),)),
            )
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1, 2, 3), (1, 2), (1, 3))
    end

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:w, 4:5, context),)),
            (
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, 4, context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, 5, context),)),
            )
        )
        @test !GraphPPL.is_applicable(neighbors, constraint)
    end

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:w, 2:3, context),)),
            (ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, SplittedRange(2, 3), context),)),)
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1, 2, 3), (1, 2), (1, 3))
    end

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:w, 2:3, context), ResolvedIndexedVariable(:y, nothing, context))),
            (
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, SplittedRange(2, 3), context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:y, nothing, context),)),
            )
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1,), (2,), (3,))
    end

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:w, 2:3, context), ResolvedIndexedVariable(:y, nothing, context))),
            (
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, 2, context),)),
                ResolvedFactorizationConstraintEntry(
                    (
                        ResolvedIndexedVariable(:w, 3, context), ResolvedIndexedVariable(:y, nothing, context),
                    )
                ),
            )
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1, 3), (2,), (1, 3))
    end

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:w, 2:3, context), ResolvedIndexedVariable(:y, nothing, context))),
            (
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:w, CombinedRange(2, 3), context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:y, nothing, context),)),
            )
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1,), (2, 3), (2, 3))
    end

    model = create_model(GraphPPL.with_plugins(TestUtils.multidim_array(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    normal_node = GraphPPL.get_factor_node(context, TestUtils.NormalMeanVariance, 5)
    neighbors = GraphPPL.factor_neighbor_data(model, normal_node)

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:x, nothing, context),)),
            (ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:x, SplittedRange(1, 9), context),)),)
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1, 3), (2, 3), (1, 2, 3))
    end

    model = create_model(GraphPPL.with_plugins(TestUtils.multidim_array(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    normal_node = GraphPPL.get_factor_node(context, TestUtils.NormalMeanVariance, 5)
    neighbors = GraphPPL.factor_neighbor_data(model, normal_node)

    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:x, nothing, context),)),
            (ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:x, CombinedRange(1, 9), context),)),)
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1, 2, 3), (1, 2, 3), (1, 2, 3))
    end

    # Test ResolvedFactorizationConstraints over anonymous variables

    model = create_model(
        with_plugins(TestUtils.node_with_only_anonymous(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin()))
    )
    context = GraphPPL.get_context(model)
    normal_node = GraphPPL.get_factor_node(context, TestUtils.NormalMeanVariance, 6)
    neighbors = GraphPPL.factor_neighbor_data(model, normal_node)
    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:y, nothing, context),)),
            (ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:y, SplittedRange(1, 10), context),)),)
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
    end

    # Test ResolvedFactorizationConstraints over multiple anonymous variables
    model = create_model(
        with_plugins(TestUtils.node_with_two_anonymous(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin()))
    )
    context = GraphPPL.get_context(model)
    normal_node = GraphPPL.get_factor_node(context, TestUtils.NormalMeanVariance, 6)
    neighbors = GraphPPL.factor_neighbor_data(model, normal_node)
    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:y, nothing, context),)),
            (ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:y, SplittedRange(1, 10), context),)),)
        )
        @test GraphPPL.is_applicable(neighbors, constraint)

        # This shouldn't throw and resolve because both anonymous variables are 1-to-1 and referenced by constraint.
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, normal_node, neighbors, constraint)) == ((1, 2, 3), (1, 2), (1, 3))
    end

    # Test ResolvedFactorizationConstraints over ambiguous anonymouys variables
    model = create_model(
        with_plugins(TestUtils.node_with_ambiguous_anonymous(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin()))
    )
    context = GraphPPL.get_context(model)
    normal_node = last(GraphPPL.filter_factors(GraphPPL.as_node(TestUtils.NormalMeanVariance), model))
    neighbors = GraphPPL.factor_neighbor_data(model, normal_node)
    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS((ResolvedIndexedVariable(:y, nothing, context),)),
            (ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:y, SplittedRange(1, 10), context),)),)
        )
        @test GraphPPL.is_applicable(neighbors, constraint)

        # This test should throw since we cannot resolve the constraint
        @test_throws GraphPPL.UnresolvableFactorizationConstraintError GraphPPL.convert_to_bitsets(
            model, normal_node, neighbors, constraint
        )
    end

    # Test ResolvedFactorizationConstraint with a Mixture node
    model = create_model(GraphPPL.with_plugins(TestUtils.mixture(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    mixture_node = first(GraphPPL.filter_factors(GraphPPL.as_node(TestUtils.Mixture), model))
    neighbors = GraphPPL.factor_neighbor_data(model, mixture_node)
    let constraint = ResolvedFactorizationConstraint(
            ResolvedConstraintLHS(
                (
                    ResolvedIndexedVariable(:m1, nothing, context),
                    ResolvedIndexedVariable(:m2, nothing, context),
                    ResolvedIndexedVariable(:m3, nothing, context),
                    ResolvedIndexedVariable(:m4, nothing, context),
                ),
            ),
            (
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:m1, nothing, context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:m2, nothing, context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:m3, nothing, context),)),
                ResolvedFactorizationConstraintEntry((ResolvedIndexedVariable(:m4, nothing, context),)),
            )
        )
        @test GraphPPL.is_applicable(neighbors, constraint)
        @test tupled_contents(GraphPPL.convert_to_bitsets(model, mixture_node, neighbors, constraint)) == tupled_contents(
            BitSetTuple(
                [
                    collect(1:9),
                    [1, 2, 6, 7, 8, 9],
                    [1, 3, 6, 7, 8, 9],
                    [1, 4, 6, 7, 8, 9],
                    [1, 5, 6, 7, 8, 9],
                    collect(1:9),
                    collect(1:9),
                    collect(1:9),
                    collect(1:9),
                ]
            )
        )
    end
end

@testitem "Application of MarginalFormConstraint" setup = [TestUtils] begin
    import GraphPPL:
        create_model,
        MarginalFormConstraint,
        IndexedVariable,
        apply_constraints!,
        get_extra,
        has_extra,
        VariationalConstraintsMarginalFormConstraintKey

    struct ArbitraryFunctionalFormConstraint end

    # Test saving of MarginalFormConstraint in single variable
    model = create_model(GraphPPL.with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    constraint = MarginalFormConstraint(IndexedVariable(:x, nothing), ArbitraryFunctionalFormConstraint())
    apply_constraints!(model, context, constraint)
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMarginalFormConstraintKey) == ArbitraryFunctionalFormConstraint()
    end

    # Test saving of MarginalFormConstraint in multiple variables
    model = create_model(GraphPPL.with_plugins(TestUtils.vector_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    constraint = MarginalFormConstraint(IndexedVariable(:x, nothing), ArbitraryFunctionalFormConstraint())
    apply_constraints!(model, context, constraint)
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMarginalFormConstraintKey) == ArbitraryFunctionalFormConstraint()
    end
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:y), model)
        @test !has_extra(TestUtils.node_data(model, node), VariationalConstraintsMarginalFormConstraintKey)
    end

    # Test saving of MarginalFormConstraint in single variable in array
    model = create_model(GraphPPL.with_plugins(TestUtils.vector_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    constraint = MarginalFormConstraint(IndexedVariable(:x, 1), ArbitraryFunctionalFormConstraint())
    apply_constraints!(model, context, constraint)
    applied_node = GraphPPL.get_variable(context, :x)[1]
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        if node == applied_node
            @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMarginalFormConstraintKey) == ArbitraryFunctionalFormConstraint()
        else
            @test !has_extra(TestUtils.node_data(model, node), VariationalConstraintsMarginalFormConstraintKey)
        end
    end
end

@testitem "Application of MessageFormConstraint" setup = [TestUtils] begin
    import GraphPPL:
        create_model,
        MessageFormConstraint,
        IndexedVariable,
        apply_constraints!,
        has_extra,
        get_extra,
        VariationalConstraintsMessagesFormConstraintKey

    struct ArbitraryMessageFormConstraint end

    # Test saving of MessageFormConstraint in single variable
    model = create_model(GraphPPL.with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    constraint = MessageFormConstraint(IndexedVariable(:x, nothing), ArbitraryMessageFormConstraint())
    node = first(GraphPPL.filter_variables(GraphPPL.as_variable(:x), model))
    apply_constraints!(model, context, constraint)
    @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMessagesFormConstraintKey) == ArbitraryMessageFormConstraint()

    # Test saving of MessageFormConstraint in multiple variables
    model = create_model(GraphPPL.with_plugins(TestUtils.vector_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    constraint = MessageFormConstraint(IndexedVariable(:x, nothing), ArbitraryMessageFormConstraint())
    apply_constraints!(model, context, constraint)
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMessagesFormConstraintKey) == ArbitraryMessageFormConstraint()
    end
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:y), model)
        @test !has_extra(TestUtils.node_data(model, node), VariationalConstraintsMessagesFormConstraintKey)
    end

    # Test saving of MessageFormConstraint in single variable in array
    model = create_model(GraphPPL.with_plugins(TestUtils.vector_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    constraint = MessageFormConstraint(IndexedVariable(:x, 1), ArbitraryMessageFormConstraint())
    apply_constraints!(model, context, constraint)
    applied_node = GraphPPL.get_variable(context, :x)[1]
    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        if node == applied_node
            @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMessagesFormConstraintKey) == ArbitraryMessageFormConstraint()
        else
            @test !has_extra(TestUtils.node_data(model, node), VariationalConstraintsMessagesFormConstraintKey)
        end
    end
end

@testitem "save constraints with constants via `mean_field_constraint!`" setup = [TestUtils] begin
    using BitSetTuples
    import GraphPPL:
        create_model,
        with_plugins,
        get_extra,
        mean_field_constraint!,
        VariationalConstraintsPlugin,
        PluginsCollection,
        VariationalConstraintsFactorizationBitSetKey

    model = create_model(with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(VariationalConstraintsPlugin())))
    ctx = GraphPPL.get_context(model)

    @test tupled_contents(mean_field_constraint!(BoundedBitSetTuple(3), 1)) == ((1,), (2, 3), (2, 3))
    @test tupled_contents(mean_field_constraint!(BoundedBitSetTuple(3), 2)) == ((1, 3), (2,), (1, 3))
    @test tupled_contents(mean_field_constraint!(BoundedBitSetTuple(3), 3)) == ((1, 2), (1, 2), (3,))

    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)
    constraint_bitset = get_extra(TestUtils.node_data(model, node), VariationalConstraintsFactorizationBitSetKey)
    @test tupled_contents(intersect!(constraint_bitset, mean_field_constraint!(BoundedBitSetTuple(3), 1))) == ((1,), (2, 3), (2, 3))
    @test tupled_contents(intersect!(constraint_bitset, mean_field_constraint!(BoundedBitSetTuple(3), 2))) == ((1,), (2,), (3,))

    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 1)
    constraint_bitset = get_extra(TestUtils.node_data(model, node), VariationalConstraintsFactorizationBitSetKey)
    # Here it is the mean field because the original model has `x ~ Normal(0, 1)` and `0` and `1` are constants
    @test tupled_contents(intersect!(constraint_bitset, mean_field_constraint!(BoundedBitSetTuple(3), 1))) == ((1,), (2,), (3,))
end

@testitem "materialize_constraints!(::Model, ::FactorNodeLabel)" setup = [TestUtils] begin
    using BitSetTuples
    import GraphPPL:
        create_model,
        with_plugins,
        materialize_constraints!,
        get_extra,
        set_extra!,
        VariationalConstraintsPlugin

    # 4.9 overwrote the extras of a model made with the plugin. In 5.0 an extra field is written one time (decision 0004).
    # This plugin declares the same fields as `VariationalConstraintsPlugin`, but has no hooks, so the fields stay empty.
    struct ConstraintsFieldsPlugin <: GraphPPL.AbstractPlugin end
    GraphPPL.variable_fields(::Type{ConstraintsFieldsPlugin}) = GraphPPL.variable_fields(VariationalConstraintsPlugin)
    GraphPPL.factor_fields(::Type{ConstraintsFieldsPlugin}) = GraphPPL.factor_fields(VariationalConstraintsPlugin)

    model = create_model(GraphPPL.with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(ConstraintsFieldsPlugin())))
    ctx = GraphPPL.get_context(model)
    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)

    # Test 1: Test materialize with a Full Factorization constraint
    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)

    set_extra!(TestUtils.node_data(model, node), :factorization_constraint_bitset, BoundedBitSetTuple(3))
    materialize_constraints!(model, node)
    @test Tuple.(get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices)) == ((1, 2, 3),)

    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 1)
    set_extra!(TestUtils.node_data(model, node), :factorization_constraint_bitset, BoundedBitSetTuple(((1,), (2,), (3,))))
    materialize_constraints!(model, node)
    @test Tuple.(get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices)) == ((1,), (2,), (3,))

    # Test 2: Test materialize with an applied constraint
    model = create_model(GraphPPL.with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(ConstraintsFieldsPlugin())))
    ctx = GraphPPL.get_context(model)
    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)

    set_extra!(TestUtils.node_data(model, node), :factorization_constraint_bitset, BoundedBitSetTuple(((1,), (2, 3), (2, 3))))
    materialize_constraints!(model, node)
    @test Tuple.(get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices)) == ((1,), (2, 3))

    # # Test 3: Check that materialize_constraints! throws if the constraint is not a valid partition
    model = create_model(GraphPPL.with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(ConstraintsFieldsPlugin())))
    ctx = GraphPPL.get_context(model)
    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)

    set_extra!(TestUtils.node_data(model, node), :factorization_constraint_bitset, BoundedBitSetTuple(((1,), (3,), (1, 3))))
    @test_throws ErrorException materialize_constraints!(model, node)

    # Test 4: Check that materialize_constraints! throws if the constraint is not a valid partition
    model = create_model(GraphPPL.with_plugins(TestUtils.simple_model(), GraphPPL.PluginsCollection(ConstraintsFieldsPlugin())))
    ctx = GraphPPL.get_context(model)
    node = GraphPPL.get_factor_node(ctx, TestUtils.NormalMeanVariance, 2)

    set_extra!(TestUtils.node_data(model, node), :factorization_constraint_bitset, BoundedBitSetTuple(((1,), (1,), (3,))))
    @test_throws ErrorException materialize_constraints!(model, node)
end

@testitem "Apply constraints to matrix variables" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        PluginsCollection,
        VariationalConstraintsPlugin,
        get_extra,
        get_context,
        with_plugins,
        create_model,
        NotImplementedError,
        @model

    # Test for constraints applied to a model with matrix variables
    c = @constraints begin
        q(x, y) = q(x)q(y)
    end
    model = create_model(with_plugins(TestUtils.filled_matrix_model(), PluginsCollection(VariationalConstraintsPlugin(c))))

    for node in GraphPPL.filter_factors(TestUtils.as_node(TestUtils.Normal), model)
        @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
    end

    @model function uneven_matrix()
        local prec
        local y
        for i in 1:3
            for j in 1:3
                prec[i, j] ~ Gamma(1, 1)
                y[i, j] ~ Normal(0, prec[i, j])
            end
        end
        prec[2, 4] ~ Gamma(1, 1)
        y[2, 4] ~ Normal(0, prec[2, 4])
    end
    constraints_1 = @constraints begin
        q(prec, y) = q(prec)q(y)
    end

    model = create_model(with_plugins(uneven_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_1))))
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
    end

    constraints_2 = @constraints begin
        q(prec[1], y) = q(prec[1])q(y)
    end

    model = create_model(with_plugins(uneven_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_2))))
    ctx = get_context(model)
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        if any(x -> x ∈ GraphPPL.variable_neighbors(model, node), GraphPPL.get_variable(ctx, :prec)[1])
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
        else
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1, 3], [2])
        end
    end

    constraints_3 = @constraints begin
        q(prec[2], y) = q(prec[2])q(y)
    end

    model = create_model(with_plugins(uneven_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_3))))
    ctx = get_context(model)
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        if any(x -> x ∈ GraphPPL.variable_neighbors(model, node), GraphPPL.get_variable(ctx, :prec)[2])
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
        else
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1, 3], [2])
        end
    end

    constraints_4 = @constraints begin
        q(prec[1, 3], y) = q(prec[1, 3])q(y)
    end
    model = create_model(with_plugins(uneven_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_4))))
    ctx = get_context(model)
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        if any(x -> x ∈ GraphPPL.variable_neighbors(model, node), GraphPPL.get_variable(ctx, :prec)[1, 3])
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
        else
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1, 3], [2])
        end
    end

    constraints_5 = @constraints begin
        q(prec, y) = q(prec[(1, 1):(3, 3)])q(y)
    end
    @test_throws GraphPPL.UnresolvableFactorizationConstraintError local model = create_model(
        with_plugins(uneven_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_5)))
    )

    @test_throws GraphPPL.NotImplementedError local constraints_5 = @constraints begin
        q(prec, y) = q(prec[(1, 1)]) .. q(prec[(3, 3)])q(y)
    end

    @model function inner_matrix(y, mat)
        for i in 1:2
            for j in 1:2
                mat[i, j] ~ Normal(0, 1)
            end
        end
        y ~ Normal(mat[1, 1], mat[2, 2])
    end

    @model function outer_matrix()
        local mat
        for i in 1:3
            for j in 1:3
                mat[i, j] ~ Normal(0, 1)
            end
        end
        y ~ inner_matrix(mat = mat[2:3, 2:3])
    end

    constraints_7 = @constraints begin
        for q in inner_matrix
            q(mat, y) = q(mat)q(y)
        end
    end
    @test_throws GraphPPL.UnresolvableFactorizationConstraintError local model = create_model(
        with_plugins(outer_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_7)))
    )

    @model function mixed_v(y, v)
        for i in 1:3
            v[i] ~ Normal(0, 1)
        end
        y ~ Normal(v[1], v[2])
    end

    @model function mixed_m()
        v1 ~ Normal(0, 1)
        v2 ~ Normal(0, 1)
        v3 ~ Normal(0, 1)
        y ~ mixed_v(v = [v1, v2, v3])
    end

    constraints_8 = @constraints begin
        for q in mixed_v
            q(v, y) = q(v)q(y)
        end
    end

    @test_throws GraphPPL.UnresolvableFactorizationConstraintError local model = create_model(
        with_plugins(mixed_m(), PluginsCollection(VariationalConstraintsPlugin(constraints_8)))
    )

    @model function ordinary_v()
        local v
        for i in 1:3
            v[i] ~ Normal(0, 1)
        end
        y ~ Normal(v[1], v[2])
    end

    constraints_9 = @constraints begin
        q(v[1:2]) = q(v[1])q(v[2])
        q(v, y) = q(v)q(y)
    end

    model = create_model(with_plugins(ordinary_v(), PluginsCollection(VariationalConstraintsPlugin(constraints_9))))
    ctx = get_context(model)
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
    end

    @model function operate_slice(y, v)
        local v
        for i in 1:3
            v[i] ~ Normal(0, 1)
        end
        y ~ Normal(v[1], v[2])
    end

    @model function pass_slice()
        local m
        for i in 1:3
            for j in 1:3
                m[i, j] ~ Normal(0, 1)
            end
        end
        v = GraphPPL.ResizableArray(m[:, 1])
        y ~ operate_slice(v = v)
    end

    constraints_10 = @constraints begin
        for q in operate_slice
            q(v, y) = q(v[begin]) .. q(v[end])q(y)
        end
    end

    @test_throws GraphPPL.NotImplementedError local model = create_model(
        with_plugins(pass_slice(), PluginsCollection(VariationalConstraintsPlugin(constraints_10)))
    )

    constraints_11 = @constraints begin
        q(x, z, y) = q(z)(q(x[begin + 1]) .. q(x[end]))(q(y[begin + 1]) .. q(y[end]))
    end

    model = create_model(with_plugins(TestUtils.vector_model(), PluginsCollection(VariationalConstraintsPlugin(constraints_11))))

    ctx = get_context(model)
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        if any(x -> x ∈ GraphPPL.variable_neighbors(model, node), GraphPPL.get_variable(ctx, :y)[1])
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2, 3])
        else
            @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
        end
    end

    constraints_12 = @constraints begin
        q(mat) = q(mat[begin]) .. q(mat[end])
    end
    @test_throws NotImplementedError local model = create_model(
        with_plugins(outer_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_12)))
    )

    @model function some_matrix()
        local mat
        for i in 1:3
            for j in 1:3
                mat[i, j] ~ Normal(0, 1)
            end
        end
        y ~ Normal(mat[1, 1], mat[2, 2])
    end

    constraints_13 = @constraints begin
        q(mat) = MeanField()
        q(mat, y) = q(mat)q(y)
    end
    model = create_model(with_plugins(some_matrix(), PluginsCollection(VariationalConstraintsPlugin(constraints_13))))
    ctx = get_context(model)
    for node in GraphPPL.filter_factors(as_node(Normal), model)
        @test get_extra(TestUtils.node_data(model, node), :factorization_constraint_indices) == ([1], [2], [3])
    end
end

@testitem "Test factorization constraint with automatically folded data/const variables" setup = [TestUtils] begin
    using Distributions
    import GraphPPL:
        PluginsCollection,
        VariationalConstraintsPlugin,
        get_or_create!,
        with_plugins,
        create_model,
        get_extra,
        VariationalConstraintsFactorizationIndicesKey,
        @model

    @model function fold_datavars(f, a, b)
        y ~ Normal(f(f(a, b), f(a, b)), 0.5)
    end

    @testset for f in (+, *, (a, b) -> a + b, (a, b) -> a * b), case in (1, 2, 3)
        model = create_model(with_plugins(fold_datavars(f = f), PluginsCollection(VariationalConstraintsPlugin()))) do model, ctx
            if case === 1
                return (
                    a = get_or_create!(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :constant, value = 0.35), :a, nothing),
                    b = get_or_create!(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :constant, value = 0.54), :b, nothing),
                )
            elseif case === 2
                return (
                    a = get_or_create!(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :a, nothing),
                    b = get_or_create!(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :constant, value = 0.54), :b, nothing),
                )
            elseif case === 3
                return (
                    a = get_or_create!(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :a, nothing),
                    b = get_or_create!(model, ctx, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :b, nothing),
                )
            end
        end

        @test length(collect(GraphPPL.filter_factors(as_node(Normal), model))) === 1
        @test length(collect(GraphPPL.filter_factors(as_node(f), model))) === 0

        foreach(collect(GraphPPL.filter_factors(as_node(Normal), model))) do node
            @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsFactorizationIndicesKey) == ([1], [2], [3])
        end
    end
end

@testitem "Applying a second form constraint warns and preserves the original" setup = [TestUtils] begin
    import GraphPPL:
        create_model,
        MarginalFormConstraint,
        MessageFormConstraint,
        IndexedVariable,
        apply_constraints!,
        get_extra,
        VariationalConstraintsMarginalFormConstraintKey,
        VariationalConstraintsMessagesFormConstraintKey


    struct FirstArbitraryFormConstraint end
    struct SecondArbitraryFormConstraint end

    # A node that already carries a marginal form constraint must warn (not throw) and keep the first one
    model = create_model(GraphPPL.with_plugins(simple_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    apply_constraints!(model, context, MarginalFormConstraint(IndexedVariable(:x, nothing), FirstArbitraryFormConstraint()))

    @test_logs (:warn, r"already has functional form constraint") match_mode = :any apply_constraints!(
        model, context, MarginalFormConstraint(IndexedVariable(:x, nothing), SecondArbitraryFormConstraint())
    )

    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMarginalFormConstraintKey) == FirstArbitraryFormConstraint()
    end

    # ... and the same for message form constraints
    model = create_model(GraphPPL.with_plugins(simple_model(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin())))
    context = GraphPPL.get_context(model)
    apply_constraints!(model, context, MessageFormConstraint(IndexedVariable(:x, nothing), FirstArbitraryFormConstraint()))

    @test_logs (:warn, r"already has functional form constraint") match_mode = :any apply_constraints!(
        model, context, MessageFormConstraint(IndexedVariable(:x, nothing), SecondArbitraryFormConstraint())
    )

    for node in GraphPPL.filter_variables(GraphPPL.as_variable(:x), model)
        @test get_extra(TestUtils.node_data(model, node), VariationalConstraintsMessagesFormConstraintKey) == FirstArbitraryFormConstraint()
    end
end

@testitem "The error for an expression without a name says what to do" begin
    using Distributions
    import GraphPPL: @model, @constraints, create_model, with_plugins, PluginsCollection, VariationalConstraintsPlugin, UnresolvableFactorizationConstraintError

    @model function unnamed()
        x[1] ~ Normal(0, 1)
        for k in 2:3
            u[k] ~ Normal(0, 1)
            x[k] ~ Normal(2 * x[k - 1] + 3 * u[k], 1)
        end
    end
    @model function named()
        x[1] ~ Normal(0, 1)
        for k in 2:3
            u[k] ~ Normal(0, 1)
            m[k] := 2 * x[k - 1] + 3 * u[k]
            x[k] ~ Normal(m[k], 1)
        end
    end
    build(model, constraints) = create_model(with_plugins(model(), PluginsCollection(VariationalConstraintsPlugin(constraints))))

    separate = @constraints begin
        q(x, u) = q(x)q(u)
    end
    err = try
        build(unnamed, separate)
    catch e
        e
    end
    @test err isa UnresolvableFactorizationConstraintError
    text = sprint(showerror, err)
    @test occursin("`q(x, u) = q(x)q(u)`", text)
    @test occursin(r"`x\[\d\]` and `u\[\d\]`", text)
    @test occursin("m := ", text)
    @test !occursin("GraphPPL.", text) # no internal types

    # The constraint can also omit a variable of the expression
    omitted = @constraints begin
        q(x[1], x[2:3]) = q(x[1])q(x[2:3])
    end
    @test_throws "does not treat them in the same way" build(unnamed, omitted)

    # The advice of the error works
    with_name = @constraints begin
        q(x, m, u) = q(x, m)q(u)
    end
    @test build(named, with_name) isa GraphPPL.Model
end
