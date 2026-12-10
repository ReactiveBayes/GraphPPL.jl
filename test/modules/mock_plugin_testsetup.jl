@testsetup module MockPluginModule
    using GraphPPL

    # A plugin that declares one `Bool` field for each element kind,
    # and sets it to `true` in each hook. The tests use it to check that the
    # model calls the hooks after it adds an element.
    struct MockPlugin <: GraphPPL.AbstractPlugin end

    GraphPPL.variable_fields(::Type{MockPlugin}) = @NamedTuple{mock_plugin::Bool}
    GraphPPL.factor_fields(::Type{MockPlugin}) = @NamedTuple{mock_plugin::Bool}
    GraphPPL.edge_fields(::Type{MockPlugin}) = @NamedTuple{mock_plugin::Bool}

    function GraphPPL.on_variable!(::MockPlugin, model, label, options)
        GraphPPL.set_extra!(GraphPPL.get_variable_data(model, label), :mock_plugin, true)
        return nothing
    end

    function GraphPPL.on_factor!(::MockPlugin, model, label, options)
        GraphPPL.set_extra!(GraphPPL.get_factor_data(model, label), :mock_plugin, true)
        return nothing
    end

    function GraphPPL.on_edge!(::MockPlugin, model, variable, factor)
        GraphPPL.set_extra!(GraphPPL.get_edge_data(model, variable, factor), :mock_plugin, true)
        return nothing
    end
end
