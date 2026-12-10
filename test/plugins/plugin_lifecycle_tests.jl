# main: test/graph_engine_tests.jl, with the hooks of decision 0010.
# main's item "Check that plugins may change the options" is not ported: in 4.9 a plugin could replace the node
# data of a variable in `preprocess_plugin`. Decision 0010 removes this: the hooks run after the storage adds the
# node, and a plugin writes only its declared extras. See architecture/migration-rxinfer.md, section 16.

@testitem "Check that factor node plugins are uniquely recreated" setup = [TestUtils] begin
    import GraphPPL: create_model, with_plugins, get_factors, PluginsCollection, set_extra!, get_extra, get_factor_data

    struct AnArbitraryPluginForTestUniqeness <: GraphPPL.AbstractPlugin
        count::Base.RefValue{Int}
    end

    GraphPPL.factor_fields(::Type{AnArbitraryPluginForTestUniqeness}) = @NamedTuple{count::Int}

    function GraphPPL.on_factor!(plugin::AnArbitraryPluginForTestUniqeness, model, label, options)
        set_extra!(get_factor_data(model, label), :count, plugin.count[])
        plugin.count[] = plugin.count[] + 1
        return nothing
    end

    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(with_plugins(model_fn(), PluginsCollection(AnArbitraryPluginForTestUniqeness(Ref(0)))))
        for f1 in get_factors(model), f2 in get_factors(model)
            if f1 !== f2
                @test get_extra(get_factor_data(model, f1), :count) !== get_extra(get_factor_data(model, f2), :count)
            else
                @test get_extra(get_factor_data(model, f1), :count) === get_extra(get_factor_data(model, f2), :count)
            end
        end
    end
end
