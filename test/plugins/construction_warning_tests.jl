@testitem "A backend can silence optional model construction warnings" begin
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
        getcontext,
        getextra,
        with_plugins,
        VariationalConstraintsMarginalFormConstraintKey,
        VariationalConstraintsMessagesFormConstraintKey

    include("../testutils.jl")
    using .TestUtils: NormalMeanVariance, TestGraphPPLBackend
    using .TestUtils.ModelZoo: simple_model

    @test GraphPPL.warnings_enabled(GraphPPL.DefaultBackend())
    GraphPPL.warnings_enabled(::TestGraphPPLBackend) = false

    explicit = @constraints begin
        q(x, absent) = q(x)q(absent)
    end
    mean_field = @constraints begin
        q(x, absent) = MeanField()
    end
    metainfo = @meta begin
        NormalMeanVariance(x) -> (example_tag = 1,)
    end

    for constraints in (explicit, mean_field)
        plugins = PluginsCollection(VariationalConstraintsPlugin(constraints), MetaPlugin(metainfo))
        model = @test_logs min_level = Base.CoreLogging.Warn create_model(with_plugins(simple_model(), plugins))
        context = getcontext(model)
        @test getextra(model[context[NormalMeanVariance, 1]], :example_tag) == 1

        target = IndexedVariable(:x, nothing)
        node = first(filter(GraphPPL.as_variable(:x), model))
        for (form_constraint, key) in (
            (MarginalFormConstraint, VariationalConstraintsMarginalFormConstraintKey),
            (MessageFormConstraint, VariationalConstraintsMessagesFormConstraintKey)
        )
            apply_constraints!(model, context, form_constraint(target, :first))
            @test_logs min_level = Base.CoreLogging.Warn apply_constraints!(model, context, form_constraint(target, :second))
            @test getextra(model[node], key) === :first
        end
    end
end
