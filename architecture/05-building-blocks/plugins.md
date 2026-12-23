# Plugins

- Hooks: `on_variable!`, `on_factor!`, `on_edge!`, `on_model!`, in `src/interfaces/plugins_interface.jl`
- Field declarations: `variable_fields`, `factor_fields`, `edge_fields`, in `src/nodedata/extras.jl`
- Collection: `PluginsCollection`, in `src/plugins/plugins_collection.jl` (it runs the hooks)
- Optional supertype: `AbstractPlugin` (decision 0015)
- Decisions: 0004, 0010, 0015
- Uses: [`model.md`](model.md) (the write path that runs the hooks), [`node-data.md`](node-data.md) (the extras)
- Built-in plugins: `NodeCreatedByPlugin`, `NodeIdPlugin`, `NodeTagPlugin`, `NodeStatementPlugin` (`src/plugins/`), `VariationalConstraintsPlugin` (`src/plugins/variational_constraints/`), `MetaPlugin` (`src/plugins/meta/`)
- Tests: `test/plugins_collection_tests.jl`, `test/plugins/plugin_lifecycle_tests.jl`. The table of invariants names the test for each ID.

## Responsibility

A plugin adds behavior to model creation.
It can write data to each new variable node, factor node, and edge.
It can process the complete model one time, at the end.

A plugin writes only to the extras of the node data. It declares the keys of these extras before model creation (decision 0004).
A plugin cannot replace a label or a data object (decision 0010).

A plugin is any object. It does not have to subtype `AbstractPlugin` (decision 0015).
The hooks and the field declarations dispatch on the type of the plugin.

## Hooks

Each hook has a default method that does nothing and returns `nothing`.
A plugin adds methods only for the hooks that it needs. A plugin with no methods changes nothing.
This is different from the other interfaces, where a missing method throws `GraphPPLInterfaceNotImplemented` (`08-patterns.md`).

| Hook | Called by | When it runs |
|---|---|---|
| `on_variable!(plugin, model, label::VariableNodeLabel, options::VariableNodeCreationOptions)` | `add_variable!(model, data, options)`, `src/model/model.jl` | After the storage adds the variable node. Before the caller adds the label to the context. |
| `on_factor!(plugin, model, label::FactorNodeLabel, options::FactorNodeCreationOptions)` | `add_factor!(model, data, options)`, `src/model/model.jl` | After the storage adds the factor node. Before `add_factor_node!` adds the label to the context. |
| `on_edge!(plugin, model, variable::VariableNodeLabel, factor::FactorNodeLabel)` | `add_edge!(model, variable, factor, data)`, `src/model/model.jl` | After the storage adds the edge. |
| `on_model!(plugin, model)` | `add_toplevel_model!(model, context, fform, interfaces)`, `src/operations/factor_node_materialization.jl` | One time, after the body of the top-level model has run. |

The `options` of `on_variable!` are the node creation options of the variable.
Examples: `kind`, `value`, `link`, and the key `factorized` from `data_label`.
The `options` of `on_factor!` are the options of the statement: the `where { ... }` block, and the `created_by` option of the `@model` macro (see [`dsl.md`](dsl.md)).

A hook reads the data with the read functions of the model, for example `get_variable_data(model, label)`.
It writes with `set_extra!` (`node-data.md`). It returns `nothing`.

### What a hook can see

The model writes to the storage first, then runs the hooks, then the model-construction layer writes to the context.
The code that does this:

- Variables: `new_variable_node!` calls `add_variable!` (which runs `on_variable!`). Then `add_variable_node!` or `add_unique_variable_node!` calls `set_variable!` (`src/operations/variable_node_creation.jl`, `src/core/anonymous_variable.jl`).
- Factors: `add_atomic_factor_node!` calls `add_factor!` (which runs `on_factor!`). Then it calls `add_factor_node!(context, fform, label)` (`src/operations/factor_node_materialization.jl`).

Thus:

- In `on_variable!` and `on_factor!`, the node is in the storage, but its name is not in the context yet.
  A hook must not look up its own node in the context. It can read the context of the node with `get_context(data)`.
- In `on_factor!`, the factor has no edges yet. `make_node!` adds the edges after the factor node.
  To use the neighbors of a factor, use `on_edge!` or `on_model!`. The variational constraints plugin does its work in `on_model!` for this reason.
- In `on_edge!`, both nodes and the edge are in the storage. The factor node is in the context.
- In `on_model!`, the complete graph and the complete context tree exist.

### Sequence

`PluginsCollection` keeps the plugins in a tuple.
`run_on_variable!`, `run_on_factor!`, `run_on_edge!`, and `run_on_model!` call the hook of each plugin with `foreach` over that tuple.
Thus, the hooks run in the sequence of the collection, and each call has a known plugin type.

`with_plugins(generator, plugins)` adds `plugins` after the plugins that the generator has.
`collection + plugin` and `add_plugin(collection, plugin)` add a plugin at the end.

## Field declarations

A plugin declares its extra fields on its type:

| Function | Default | Description |
|---|---|---|
| `variable_fields(::Type{P})` | `@NamedTuple{}` | The extra fields of each variable node |
| `factor_fields(::Type{P})` | `@NamedTuple{}` | The extra fields of each factor node |
| `edge_fields(::Type{P})` | `@NamedTuple{}` | The extra fields of each edge |

- `Model(S, strategy, plugins, source, fform)` calls `node_data_types(plugin_types(P))`. This merges the declarations of all plugins in the collection type `P` (`merge_extra_fields`, `src/nodedata/extras.jl`).
- If two plugins declare the same key for the same record kind, the merge throws `DuplicateExtraFieldError`. The error names the key and the two plugin types.
- A write to an undeclared key throws `UndeclaredExtraError` (invariant N1 in `node-data.md`).
- A plugin that only reads a key does not declare it. If no plugin declares a key, `has_extra` is false and `get_extra(data, key, default)` gives `default`.

## Built-in plugins

| Plugin | Declares | Hooks |
|---|---|---|
| `NodeStatementPlugin` | factor: `statement::StatementInfo` | `on_factor!`: writes the code, the line, and the loops of the statement. Pictures use it (decision 0019). |
| `NodeCreatedByPlugin` | factor: `created_by::CreatedBy` | `on_factor!`: writes the `created_by` option, or an empty expression |
| `NodeIdPlugin` | variable and factor: `id::Int` | `on_variable!`, `on_factor!`: write `num_variables(model) + num_factors(model)` |
| `NodeTagPlugin` | variable and factor: `tag::Any` | `on_variable!`, `on_factor!`: write the `tag` option if it is present |
| `MetaPlugin` | variable and factor: `meta::Any` | `on_factor!`: writes the `meta` option if it is present. `on_model!`: applies the `@meta` specification (`apply_meta!`) |
| `VariationalConstraintsPlugin` | variable: `factorized`, `marginal_form_constraint`, `messages_form_constraint`. factor: `factorization_constraint_bitset`, `factorization_constraint_indices` | `on_variable!`: writes the `factorized` option if it is present. `on_model!`: attaches the bit sets, applies the `@constraints` specification, and materializes the constraints |

## Invariants

| ID | Invariant | Test |
|---|---|---|
| H1 | **After the storage write.** When a hook runs, the storage has the new element. | `test/plugins_collection_tests.jl`, "hooks run in the sequence of the collection, after the storage adds the element" |
| H2 | **Once, in sequence.** For each write, each plugin runs the matching hook one time, in the sequence of the `PluginsCollection` (model invariant M2). | Same test set (also `test/plugins/plugin_lifecycle_tests.jl`, "Check that factor node plugins are uniquely recreated") |
| H3 | **Extras only.** A hook changes only the extras of the data, in place. The data object and its type do not change (model invariant M3). The records are immutable structs (`src/nodedata/node_data.jl`), so a hook cannot change a core field. | `test/plugins/plugin_lifecycle_tests.jl` covers `on_factor!` only (see `11-risks.md`) |
| H4 | **Optional hooks.** A plugin with no hook methods changes nothing: the model has the same nodes and edges as without the plugin. | `test/plugins_collection_tests.jl`, "a plugin without hooks changes nothing" |
| H5 | **Model hook once.** `add_toplevel_model!` runs `on_model!` of each plugin one time, after all other hooks (model invariant M5). `create_model` does not run it a second time. | `test/plugins_collection_tests.jl`, "add_toplevel_model! runs the model hooks one time (as in 4.9)" and the `:model` entry in the sequence test |
| H6 | **Declared keys.** A plugin writes only keys that a plugin of the model declares. Two plugins never declare the same key for the same record kind (node-data invariant N1). | `test/nodedata/node_data_tests.jl`, "node data: schema" (the duplicate key) and "N1: the error of an undeclared key names the key, ..." |
| H7 | **Known types.** The collection type `PluginsCollection{Tuple{P1, P2, ...}}` holds the plugin types, so the schema is known from the type. | `test/plugins_collection_tests.jl`, "plugin types are part of the collection type" |

## 4.9 names

See `migration-rxinfer.md`, rows 1 to 6 and 16. `plugin_type`, `preprocess_plugin`, `postprocess_plugin`, and the plugin traits go away (decision 0010).
