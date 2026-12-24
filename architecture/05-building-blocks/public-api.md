# Public API

- Decision: 0005, point 3. Names: decisions 0009, 0012, 0013.
- Exports: the 4.9 exports only (rule A3, decision 0005, and the comment in `src/GraphPPL.jl`): `as_node`, `as_variable`, `as_context`, `savegraph`, `loadgraph`, `@constraints`, `@meta`, `MeanField`, `BetheFactorization`. All other names are used with the `GraphPPL.` prefix, as RxInfer does.
- Downstream use: `migration-rxinfer.md` lists the names that RxInfer uses.
- Tests: each name has the test of its contract document. Aqua (`test/runtests.jl`) checks the package as a whole.

## Responsibility

This document lists the names that downstream packages (RxInfer, the extensions, user code) can use.
A name in this list is public: a change of its meaning is a breaking change of GraphPPL.
A name that is not in this list is internal. It can change in a minor release.

GraphPPL does not mark these names with the keyword `public`, because Julia 1.10 does not have it. This list is the source of truth.

## Rules

| ID | Rule |
|---|---|
| A1 | A downstream package uses only the names of this list. A plugin also follows dependency rule 5 (`README.md`): no internal functions of the model-construction layer. |
| A2 | Generated code of a `@model` macro (also the macro of a downstream package) calls only the functions that `dsl.md` lists (dependency rule 6). These functions are stable for generated code, but a person or a package does not call them by hand. |
| A3 | The exports stay the 4.9 exports. A new public name is not exported. |
| A4 | Each public function name splits its words with an underscore (decision 0012). |
| A5 | Each 4.9 name that 5.0 removes or renames has a line in `docs/src/migration_4_to_5.md` (requirement F3). |

## Model reads

Contract: [`model.md`](model.md). Source: `src/model/model.jl`, `src/operations/model_filtering.jl`, `src/core/labels.jl`.

| Name | Description |
|---|---|
| `Model`, `Model{S, T, P, X}` | The model type. Dispatch on `Model` without parameters works. |
| `get_context(model)`, `get_principal_submodel(model)` | The root context |
| `get_strategy(model)`, `get_plugins(model)`, `get_source(model)`, `get_storage(model)` | The parts of the model |
| `get_variable_data(model, v)`, `get_factor_data(model, f)`, `get_edge_data(model, v, f)`, `has_edge(model, v, f)` | Node data and edge data |
| `get_variables(model)`, `get_factors(model)` | All labels, in the sequence of creation |
| `variable_neighbors(model, f)`, `factor_neighbors(model, v)` | Neighbors, in the sequence of the edges |
| `num_variables(model)`, `num_factors(model)`, `num_edges(model)` | Counts |
| `variable_data_type(model)`, `factor_data_type(model)`, `edge_data_type(model)` | The node data types |
| `VariableNodeLabel`, `FactorNodeLabel`, `node_number(label)` | Labels, and the number of a label. Variables and factors have separate numbers (decision 0021). Do not read the field `label.label`. |
| `filter_variables(predicate, model)`, `filter_factors(predicate, model)`, `filter_nodes(predicate, model)` | The labels that match a predicate, in the sequence of creation. `filter_nodes` gives the variables, then the factors. |
| `as_node()`, `as_node(fform)`, `as_variable()`, `as_variable(name)`, `as_context(fform; children = false)`, `by_node_tag(tag)`, `&` and `|` of predicates | Filter predicates |
| `get_node_type(model, fform)`, `get_node_behaviour(model, fform)`, `get_interfaces(model, fform, n)`, `get_aliases(model, fform)`, `get_factor_alias(model, fform, interfaces)`, `get_interface_aliases(model, fform)`, `get_default_parametrization(model, nodetype, fform, rhs)`, `get_pretty_name(model, fform)` | The strategy functions with the strategy of the model |

## Context reads

Contract: [`context.md`](context.md). Source: `src/context/context.jl`.

| Name | Description |
|---|---|
| `Context`, `FactorID`, `get_functional_form(id)`, `get_index(id)` | Types and the parts of a factor ID |
| `get_functional_form(context)`, `get_parent`, `get_depth`, `get_prefix`, `get_short_name`, `get_path_to_root`, `get_options`, `get_return_value` | Properties |
| `has_variable`, `get_variable`, `individual_variables`, `vector_variables`, `tensor_variables`, `proxies` | Variables |
| `has_factor_node`, `get_factor_node`, `factor_nodes`, `has_child`, `get_child`, `children` | Factor nodes and child contexts |
| `IndexedVariable`, `VarDict` | As in 4.9 |

The write functions of the context (`set_variable!`, `add_factor_node!`, `create_child_context`, `set_return_value!`) are for the model-construction layer and for generated code (A2). A plugin does not call them.

## Node data and extras

Contract: [`node-data.md`](node-data.md). Source: `src/nodedata/node_data.jl`, `src/nodedata/extras.jl`.

| Name | Description |
|---|---|
| `VariableNodeData`, `FactorNodeData`, `EdgeData` | The records. Dispatch on them, not on a property type. |
| `get_name`, `get_index`, `get_kind`, `get_link`, `get_value`, `get_context`, `get_functional_form` | Core fields |
| `is_random`, `is_data`, `is_constant`, `is_kind`, `is_anonymous` | Kind and name checks |
| `VariableKindRandom`, `VariableKindData`, `VariableKindConstant`, `VariableKindUnknown` | The kind symbols |
| `NodeDataExtraKey{K, T}`, `get_key` | Typed keys |
| `has_extra`, `get_extra`, `set_extra!`, `is_extra_declared` | Extras |
| `MetaExtraKey`, `VariationalConstraintsFactorizationIndicesKey`, `VariationalConstraintsFactorizationBitSetKey`, `VariationalConstraintsMarginalFormConstraintKey`, `VariationalConstraintsMessagesFormConstraintKey` | The keys of the built-in plugins, as in 4.9 |

## Plugin hooks and field declarations

Contract: [`plugins.md`](plugins.md). Source: `src/interfaces/plugins_interface.jl`, `src/plugins/`, `src/core/node_creation_options.jl`.

| Name | Description |
|---|---|
| `AbstractPlugin` | Optional supertype (decision 0015) |
| `on_variable!`, `on_factor!`, `on_edge!`, `on_model!` | Hooks. Add methods for the plugin type. |
| `variable_fields`, `factor_fields`, `edge_fields` | Field declarations. Add methods for the plugin type. |
| `PluginsCollection`, `add_plugin`, `+` | The collection |
| `VariableNodeCreationOptions`, `FactorNodeCreationOptions`, `with_options`, `without_options` | Node creation options. `haskey`, `getindex`, `get`, and `keys` work on them. |
| `NodeCreatedByPlugin`, `NodeIdPlugin`, `NodeTagPlugin`, `NodeStatementPlugin`, `MetaPlugin`, `VariationalConstraintsPlugin` | Built-in plugins |
| `@constraints`, `@meta`, `MeanField`, `BetheFactorization`, `default_constraints` | Specifications for the constraints and meta plugins |

## Strategy

Contract: [`strategy.md`](strategy.md). Source: `src/interfaces/nodestrategy_interface.jl`, `src/strategies/default.jl`, `src/operations/factor_node_materialization.jl`.

| Name | Description |
|---|---|
| `AbstractStrategy`, `DefaultStrategy` | The strategy types. A strategy must subtype `AbstractStrategy`. |
| `get_node_type`, `get_node_behaviour`, `get_interfaces`, `get_default_parametrization`, `get_aliases`, `get_factor_alias`, `get_interface_aliases`, `instantiate`, `model_macro_interior_pipelines` | Required functions. Add methods for the strategy type. |
| `get_pretty_name(strategy, fform)`, `get_pretty_name(fform)`, `warnings_enabled(strategy)` | Optional |
| `NodeType`, `Atomic`, `Composite`, `NodeBehaviour`, `Stochastic`, `Deterministic` | The trait values |
| `StaticInterfaces`, `StaticInterfaceAliases` | The return types of `get_interfaces` and `get_interface_aliases` |
| `default_strategy(model function)` | The strategy that the `@model` macro gives a model function |
| `GraphPPLInterfaceNotImplemented` | The error of a missing required method |

## Graph storage

Contract: [`graph-storage.md`](graph-storage.md). Source: `src/storage/`.

| Name | Description |
|---|---|
| `AbstractGraphStorage`, `BipartiteStorage` | The storage types |
| `create_storage` and the other functions of the storage contract | For a package that implements a storage. A user reads the graph through the model reads. |

## Generator and model creation

Contract: [`model.md`](model.md). Source: `src/generators/model_generator.jl`, `src/model/model.jl`, `src/core/variable_ref.jl`.

| Name | Description |
|---|---|
| `ModelGenerator`, `get_model`, `get_kwargs`, `get_plugins`, `get_strategy`, `get_source` | The generator and its parts |
| `with_plugins`, `with_strategy`, `with_storage`, `with_source`, `with_statements` | Configuration. `with_statements` adds the `NodeStatementPlugin`. |
| `create_model(generator)`, `create_model(callback, generator)` | Model creation |
| `data_label(model, context, options, name, collection)`, `MissingCollection` | Data for the callback of `create_model` |
| `Model(S, strategy, plugins, source, fform)`, `add_toplevel_model!(model, fform, interfaces)` | An empty model and its top-level call, for tests and for packages that do not use `create_model` |

## Model construction (downstream use)

Contract: [`model-construction.md`](model-construction.md). RxInfer uses these names at the reference commit (`migration-rxinfer.md`, section 15).

| Name | Description |
|---|---|
| `get_or_create!(model, context, options, name, index...)`, `get_if_created(model, context, var)` | Get or create a variable |
| `is_node_label(x)`, `contains_node_label(collection)` | Checks for labels |
| `VariableRef`, `ProxyLabel`, `proxy_label`, `unroll`, `unroll_no_create`, `set_may_create` | References. Read them; do not depend on their fields. |
| `__evaluate_functional_form(fform, args)` | The evaluation of a folded node. RxInfer calls it (row 25 of `migration-rxinfer.md`). The leading underscores stay for 4.9 compatibility. |

## DSL entry points

Contract: [`dsl.md`](dsl.md). Source: `src/dsl/model_macro.jl`, `src/dsl/macro_utils.jl`.

| Name | Description |
|---|---|
| `GraphPPL.@model` | The macro with `DefaultStrategy` |
| `model_macro_interior(StrategyType, specification)` | For the `@model` macro of a downstream package |
| The passes of `DefaultStrategy` (`check_reserved_variable_names_model`, ..., `convert_tilde_expression`), `apply_pipeline`, `what_walk`, `walk_until_occurrence`, `guarded_walk`, `not_created_by`, `not_enter_indexed_walk` | For a strategy that changes the sequence of passes |

## Errors

Decision: 0017. Source: `src/core/model_errors.jl`. Test: `test/model_errors_tests.jl`.

| Name | Description |
|---|---|
| `ModelError` | The error of `create_model` for a known mistake in a model. The field `kind` is `:random_variable`, `:index`, `:name`, `:arguments`, or `:statement`. The field `cause` has the original error. |

## Visualization and save

Decision: 0019. Test: `test/visualization/`.

Source: `src/visualization/`, `ext/GraphPPLJLD2Ext.jl`.

| Name | Load | Description |
|---|---|---|
| `show` of a `Model` or a `ModelView` | - | An interactive picture (HTML), an SVG picture, or text. The names of the factor nodes come from `get_pretty_name(model, fform)`. |
| `visualize(model)`, `visualize(generator; data...)` | - | The picture of a model. It is declared `public`, and not exported, because the name is common. RxInfer has its own function, `visualize_model`, that starts from this picture. |
| `add_link!`, `add_mark!`, `add_note!`, `note_text`, `view_node` | - | Add an arrow, a mark, or a tag to a picture, and choose the text of a tag |
| `ModelView`, `model_view`, `mermaid(view)` | - | The data of the picture, and a Mermaid flowchart. `visualize` calls `model_view`. |
| `StatementInfo` | - | The code, the line, and the loops of a statement |
| `savegraph(file, model)`, `loadgraph(file, Model)` | `using JLD2` | Save and load the complete model (decision 0008) |

## Internal names

These names are internal. A downstream package or a plugin must not call them.

| Name | Where | Use instead |
|---|---|---|
| `add_atomic_factor_node!`, `materialize_factor_node!`, `materialize_interfaces`, `materialize_interface`, `sort_interfaces`, `missing_interfaces` | `src/operations/factor_node_materialization.jl` | `make_node!` through a `~` statement |
| The `make_node!` methods that take the traits (`make_node!(::True, ::Atomic, ...)`, `make_node!(::Composite, ..., ::StaticInt{N})`, and the others) | `src/operations/factor_node_materialization.jl`, generated by `@model` | The six-argument `make_node!(model, context, options, fform, lhs, rhs)`, which only generated code calls (A2) |
| `prepare_interfaces`, `add_terminated_submodel!`, `create_anonymous_variable!`, `make_variable_ref`, `add_variable_node!`, `add_local_variable_node!`, `add_local_variable_nodes!`, `MixedArguments`, `Splat`, `FunctionalIndex`, `__combine_axes`, `__check_vectorized_input` | `src/operations/`, `src/core/`, `src/dsl/` | Generated code only (A2) |
| `add_variable!(model, ...)`, `add_factor!(model, ...)`, `add_edge!(model, ...)`, `connect_interface!(model, factor, variable, interface[, index])` | `src/model/model.jl`, `src/operations/factor_node_materialization.jl` | The model-construction layer only (model invariant M1) |
| `new_variable_node!`, `add_unique_variable_node!`, `add_anonymous_variable_node!`, `materialize_anonymous_variable!`, `linked_variables`, `new_variable_data`, `new_factor_data`, `new_edge_data` | `src/operations/variable_node_creation.jl`, `src/core/anonymous_variable.jl`, `src/model/model.jl` | — |
| `run_on_variable!`, `run_on_factor!`, `run_on_edge!`, `run_on_model!`, `plugin_types` | `src/plugins/plugins_collection.jl` | The model runs the hooks |
| `node_data_types`, `merge_extra_fields`, `ExtraSlot`, `EmptyExtra`, the record constructors with an extras store | `src/nodedata/` | `create_model` makes the records |
| `apply` of a predicate | `src/operations/model_filtering.jl` | `filter_variables`, `filter_factors`, `filter_nodes` |
| `factor_neighbor_data` | `src/plugins/variational_constraints/variational_constraints_engine.jl` | `variable_neighbors` and `get_edge_data` (decision 0013) |
| The fields of a storage, a label (`label.label`), a context, and a node data record | — | The accessors |
