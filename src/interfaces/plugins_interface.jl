# The plugin hooks. Specification: decision 0010 (`architecture/09-decisions/0010-plugin-hooks.md`).
# A plugin is any object in a `PluginsCollection`. A plugin type can subtype `AbstractPlugin`, but it does not have to.
# Each hook has a default method that does nothing. A plugin adds methods only for the hooks that it needs.
# A plugin declares its extra fields with `variable_fields`, `factor_fields`, and `edge_fields` (`src/nodedata/extras.jl`).

"""
    AbstractPlugin

An optional supertype for plugins.
"""
abstract type AbstractPlugin end

"""
    on_variable!(plugin, model, label::VariableNodeLabel, options::VariableNodeCreationOptions)

Runs after the model adds a variable node. `options` are the node creation options of the variable
(for example `factorized` from `data_label`). Change the node data in place with `set_extra!`. Return `nothing`.
"""
on_variable!(plugin, model, label, options) = nothing

"""
    on_factor!(plugin, model, label::FactorNodeLabel, options::FactorNodeCreationOptions)

Runs after the model adds a factor node. `options` are the node creation options of the statement
(for example from a `where { ... }` block). Change the node data in place with `set_extra!`. Return `nothing`.
"""
on_factor!(plugin, model, label, options) = nothing

"""
    on_edge!(plugin, model, variable::VariableNodeLabel, factor::FactorNodeLabel)

Runs after the model adds an edge. Change the edge data in place with `set_extra!`. Return `nothing`.
"""
on_edge!(plugin, model, variable, factor) = nothing

"""
    on_model!(plugin, model)

Runs one time, after `add_toplevel_model!` (called by `create_model`) has added the complete model. Return `nothing`.
"""
on_model!(plugin, model) = nothing
