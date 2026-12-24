# 0010: Plugin hooks change data and do not replace it

- Status: accepted
- Date: 2026-12-08

## Context

In 4.9, a plugin hook gets the label and the data of a new node, and returns a label and data.
Thus, a plugin can replace them.
The plugin type trait (`FactorNodePlugin`, `VariableNodePlugin`, `FactorAndVariableNodesPlugin`) tells which nodes a plugin processes.

An early version of 5.0 changed this:

- A hook got the data and returned data of the same type.
- Three functions (`is_factor_plugin`, `is_variable_plugin`, `is_edge_plugin`) replaced the trait.
- Edges had a hook.

A replacement of the data with a different type breaks type stability (principle 1 in `01-goals.md`).
RxInfer does not replace labels or data.

## Decision

Revised on 2026-12-08: the hooks run after the storage adds the element, and they have new names.
Revised on 2026-12-09: `on_variable!` gets the node creation options of the variable, as in 4.9.

1. A plugin has these hooks. Each hook has a default method that does nothing:

   | Hook | When it runs |
   |---|---|
   | `on_variable!(plugin, model, label::VariableNodeLabel, options::VariableNodeCreationOptions)` | After the storage adds a variable node. `options` are the node creation options of the variable, for example `factorized` from `datalabel`. |
   | `on_factor!(plugin, model, label::FactorNodeLabel, options::FactorNodeCreationOptions)` | After the storage adds a factor node. `options` are the node creation options of the statement. |
   | `on_edge!(plugin, model, variable::VariableNodeLabel, factor::FactorNodeLabel)` | After the storage adds an edge. |
   | `on_model!(plugin, model)` | One time, after model creation. |

2. A hook gets the label. It reads the data with the read functions of the model, for example `get_variable_data(model, label)`.
3. A hook changes the data in place: it writes to the typed extras (decision 0004). It must not change the core fields.
   A hook returns `nothing`. It cannot replace the data or the label.
4. Because each hook has a default that does nothing, the functions `is_factor_plugin`, `is_variable_plugin`, and `is_edge_plugin` go away.
   The compiler removes a call to an empty default method.
5. A plugin declares its extra fields (decision 0004).
6. GraphPPL calls the plugins in the sequence of the `PluginsCollection`.

## Consequences

- The data type of a node never changes. Model creation stays type stable.
- A hook can see the label of its node, as in 4.9.
- A hook can read the node creation options of its node, as in 4.9. For example, the variational constraints plugin reads `factorized` of a data variable.
  There are two option types: `VariableNodeCreationOptions` and `FactorNodeCreationOptions` (they replace the 4.9 `NodeCreationOptions`).
- The names `preprocess_plugin`, `postprocess_plugin`, and `plugin_type` go away.
  The RxInfer migration guide (`migration-rxinfer.md`) tells how to change the RxInfer plugins.
