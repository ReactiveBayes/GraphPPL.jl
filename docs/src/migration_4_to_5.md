# [Migration Guide from version 4.x to 5.x](@id migration-4-to-5)

This guide explains how to update code that uses the internal API of `GraphPPL` 4.x. The model specification language does not change:
a model that works with `GraphPPL` 4.x builds the same graph with `GraphPPL` 5.x. Most changes concern inference packages and plugins,
which read the model graph and write data into the nodes.

## Exports

`GraphPPL` 5.x exports the same names as `GraphPPL` 4.x: `as_node`, `as_variable`, `as_context`, `savegraph`, `loadgraph`,
`@constraints`, `@meta`, `MeanField`, and `BetheFactorization`. Use other functions with the `GraphPPL.` prefix.

## Function names

Each function name of `GraphPPL` separates its words with an underscore. The old names are not kept as aliases.

| 4.x | 5.x |
|:--- |:--- |
| `getcontext` | `get_context` |
| `getextra`, `hasextra`, `setextra!` | `get_extra`, `has_extra`, `set_extra!` |
| `getorcreate!`, `getifcreated` | `get_or_create!`, `get_if_created` |
| `datalabel`, `proxylabel` | `data_label`, `proxy_label` |
| `getname`, `index`, `fform` | `get_name`, `get_index`, `get_functional_form` |
| `returnval(context)` | `get_return_value(context)` |
| `is_nodelabel` | `is_node_label` |
| `getkey(::NodeDataExtraKey)` | `get_key` |
| `withopts`, `withoutopts` | `with_options`, `without_options` |

## Backends are strategies

The backend of 4.x is a strategy in 5.x. A strategy is a subtype of [`GraphPPL.AbstractStrategy`](@ref).

| 4.x | 5.x |
|:--- |:--- |
| `DefaultBackend` | [`GraphPPL.DefaultStrategy`](@ref) |
| `with_backend(generator, backend)` | [`GraphPPL.with_strategy`](@ref) |
| `default_backend(model)` | [`GraphPPL.default_strategy`](@ref) |
| `aliases`, `interfaces`, `factor_alias`, `interface_aliases`, `default_parametrization` | `get_aliases`, `get_interfaces`, `get_factor_alias`, `get_interface_aliases`, `get_default_parametrization` |
| `model_macro_interior(backend_instance, spec)` | `model_macro_interior(StrategyType, spec)` |

See [Customizing the behaviour of the `@model` with a custom strategy](@ref custom-strategy).

## Labels and node data

The nodes of a model have two types of labels and two types of node data:

| 4.x | 5.x |
|:--- |:--- |
| `NodeLabel` | [`GraphPPL.VariableNodeLabel`](@ref), [`GraphPPL.FactorNodeLabel`](@ref) |
| `NodeData` with `VariableNodeProperties` | [`GraphPPL.VariableNodeData`](@ref) |
| `NodeData` with `FactorNodeProperties` | [`GraphPPL.FactorNodeData`](@ref) |
| `getproperties(nodedata)`, then `getname(properties)` | `get_name(nodedata)` (and the other accessors directly on the node data) |
| `is_factor(nodedata)`, `is_variable(nodedata)` | Dispatch on `FactorNodeData` and `VariableNodeData` |
| `NodeCreationOptions` | [`GraphPPL.VariableNodeCreationOptions`](@ref), [`GraphPPL.FactorNodeCreationOptions`](@ref) |

A label has no name. The name of a variable is in its node data.

## Reading the model

The model has no `getindex` and no `Graphs` methods. Use named functions:

| 4.x | 5.x |
|:--- |:--- |
| `model[label]` | [`GraphPPL.get_variable_data`](@ref)`(model, label)`, [`GraphPPL.get_factor_data`](@ref)`(model, label)` |
| `labels(model)`, `factor_nodes(model)`, `variable_nodes(model)` | [`GraphPPL.get_variables`](@ref)`(model)`, [`GraphPPL.get_factors`](@ref)`(model)` |
| `factor_nodes(model) do label, nodedata ... end` | `for label in get_factors(model); nodedata = get_factor_data(model, label); ...; end` |
| `neighbors(model, label)` | [`GraphPPL.variable_neighbors`](@ref), [`GraphPPL.factor_neighbors`](@ref) |
| `nv(model)`, `ne(model)` | `num_variables(model) + num_factors(model)`, `num_edges(model)` |

The neighbors of a factor node are in the order of its edges, as in 4.x.

## Reading the context

The context has no `getindex`, `setindex!`, or `haskey` methods:

| 4.x | 5.x |
|:--- |:--- |
| `context[:x]` | [`GraphPPL.get_variable`](@ref)`(context, :x)` |
| `haskey(context, :x)` | [`GraphPPL.has_variable`](@ref)`(context, :x)` |
| `context[Normal, 1]` (a factor node) | [`GraphPPL.get_factor_node`](@ref)`(context, Normal, 1)` |
| `context[submodel, 1]` (a submodel) | [`GraphPPL.get_child`](@ref)`(context, submodel, 1)` |
| `fform(context)`, `context_options(context)` | `get_functional_form(context)`, `get_options(context)` |

## Plugins

A plugin declares the extra fields that it writes, and it implements only the hooks that it needs:

| 4.x | 5.x |
|:--- |:--- |
| `plugin_type(plugin)` and the traits `FactorNodePlugin`, `VariableNodePlugin`, `FactorAndVariableNodesPlugin` | Remove them |
| `preprocess_plugin(plugin, model, context, label, nodedata, options)` | [`GraphPPL.on_variable!`](@ref)`(plugin, model, label, options)`, [`GraphPPL.on_factor!`](@ref)`(plugin, model, label, options)` |
| (no hook) | [`GraphPPL.on_edge!`](@ref)`(plugin, model, variable, factor)` |
| `postprocess_plugin(plugin, model)` | [`GraphPPL.on_model!`](@ref)`(plugin, model)` |
| Any extra key can be written | Declare the keys with [`GraphPPL.variable_fields`](@ref), [`GraphPPL.factor_fields`](@ref), [`GraphPPL.edge_fields`](@ref) |

A hook changes the node data in place with `set_extra!` and returns `nothing`. A hook cannot replace the node data.
A write to an undeclared key is an error, and each key is written at most once. A read of an undeclared key acts as in 4.x:
`has_extra` gives `false`, and `get_extra` with a default gives the default.

See the [plugin overview](plugins/overview.md) for an example.

## Removed functions

- `prune!`: removed.
- `add_composite_factor_node!`, `copy_markov_blanket_to_child_context`, `generate_nodelabel`: internal functions, removed.
