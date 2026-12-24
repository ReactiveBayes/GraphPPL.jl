@testitem "A strategy can silence optional model construction warnings" setup = [TestUtils] begin
    import GraphPPL:
        @constraints,
        @meta,
        MeanField,
        MetaPlugin,
        PluginsCollection,
        VariationalConstraintsPlugin,
        MarginalFormConstraint,
        MessageFormConstraint,
        IndexedVariable,
        apply_constraints!,
        create_model,
        get_context,
        get_extra,
        get_factor_data,
        get_factor_node,
        get_variable_data,
        with_plugins,
        with_strategy,
        VariationalConstraintsMarginalFormConstraintKey,
        VariationalConstraintsMessagesFormConstraintKey

    import .TestUtils: NormalMeanVariance, TestGraphPPLStrategy, simple_model

    # A separate strategy: a method for `TestGraphPPLStrategy` would silence the warnings in the other test items
    struct SilentStrategy <: GraphPPL.AbstractStrategy end
    for f in (:get_node_behaviour, :get_node_type, :get_aliases, :get_interface_aliases)
        @eval GraphPPL.$f(::SilentStrategy, fform) = GraphPPL.$f(TestGraphPPLStrategy(), fform)
    end
    GraphPPL.get_interfaces(::SilentStrategy, fform, n) = GraphPPL.get_interfaces(TestGraphPPLStrategy(), fform, n)
    GraphPPL.get_factor_alias(::SilentStrategy, fform, i) = GraphPPL.get_factor_alias(TestGraphPPLStrategy(), fform, i)
    GraphPPL.get_default_parametrization(::SilentStrategy, nodetype, fform, rhs) =
        GraphPPL.get_default_parametrization(TestGraphPPLStrategy(), nodetype, fform, rhs)
    GraphPPL.warnings_enabled(::SilentStrategy) = false

    @test GraphPPL.warnings_enabled(GraphPPL.DefaultStrategy())
    @test GraphPPL.warnings_enabled(TestGraphPPLStrategy())

    explicit = @constraints begin
        q(x, absent) = q(x)q(absent)
    end
    mean_field = @constraints begin
        q(x, absent) = MeanField()
    end
    metainfo = @meta begin
        NormalMeanVariance(x) -> (example_tag = 1,)
    end

    # The meta plugin writes only declared keys (decision 0004)
    struct ExampleTagPlugin end
    GraphPPL.factor_fields(::Type{ExampleTagPlugin}) = @NamedTuple{example_tag::Int}

    for constraints in (explicit, mean_field)
        plugins = PluginsCollection(VariationalConstraintsPlugin(constraints), MetaPlugin(metainfo), ExampleTagPlugin())
        generator = with_plugins(simple_model(), plugins)

        # With the default the same model warns
        @test_logs (:warn, r"not present in the context") (:warn, r"does not have a meta field") match_mode = :any create_model(generator)

        silent = with_strategy(generator, SilentStrategy())
        model = @test_logs min_level = Base.CoreLogging.Warn create_model(silent)
        loud = @test_logs (:warn,) match_mode = :any create_model(generator)
        context = get_context(model)
        @test get_extra(get_factor_data(model, get_factor_node(context, NormalMeanVariance, 1)), :example_tag) == 1

        target = IndexedVariable(:x, nothing)
        for (form_constraint, key) in (
                (MarginalFormConstraint, VariationalConstraintsMarginalFormConstraintKey),
                (MessageFormConstraint, VariationalConstraintsMessagesFormConstraintKey),
            )
            apply_constraints!(model, context, form_constraint(target, :first))
            @test_logs min_level = Base.CoreLogging.Warn apply_constraints!(model, context, form_constraint(target, :second))
            node = first(GraphPPL.filter_variables(GraphPPL.as_variable(:x), model))
            @test get_extra(get_variable_data(model, node), key) === :first

            # The warning gives the name of the variable, not its label
            apply_constraints!(loud, get_context(loud), form_constraint(target, :first))
            @test_logs (:warn, r"Variable x already has functional form constraint") apply_constraints!(
                loud, get_context(loud), form_constraint(target, :second)
            )
        end
    end
end
