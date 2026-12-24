# [Migration Guide from version 4.x to 5.x](@id migration-4-to-5)

This guide explains how to update code that uses the internal API of `GraphPPL` 4.x. The model specification language does not change:
a correct model builds the same graph with `GraphPPL` 4.x and `GraphPPL` 5.x. Most changes concern inference packages and plugins,
which read the model graph and write data into the nodes.

Developers of inference packages: the [RxInfer migration guide](https://github.com/ReactiveBayes/GraphPPL.jl/blob/main/architecture/migration-rxinfer.md)
lists each change with the file and line in RxInfer. The contracts of the 5.x API are in the
[architecture documents](https://github.com/ReactiveBayes/GraphPPL.jl/tree/main/architecture/05-building-blocks), for example `public-api.md`.

## Changed behaviour

- `savegraph` and `loadgraph` are in a package extension: load JLD2 first (`using JLD2`). In 4.x, GraphPPL loaded JLD2 itself.
- A mistake in a model gives a `GraphPPL.ModelError`, see [Errors in a model](@ref migration-4-to-5-errors).
- The packages GraphViz and GraphPlot are not used anymore. A model shows itself as a picture, see [Visualization](@ref visualization).
- The constructor of the variable node data accepts only the kinds `:random`, `:data`, `:constant`, and `:unknown`.
- `get_variables`, `get_factors`, `variable_neighbors`, and `factor_neighbors` return read-only views. Use `collect` for a vector that you can change.
- A strategy (the 4.x backend) does not have to define the pretty name of a node: the default is `string(fform)`.
  Define `GraphPPL.get_pretty_name(::Type{MyNode}) = "..."` for the name in pictures.
- An index on a single variable in `@constraints` or `@meta`, such as `q(x[3])` for `x ~ ...`, is an error. In 4.x, the index had no effect.
- A nested call of data with keyword arguments, such as `gap(to = b, from = a)`, gets its arguments by their names. In 4.x, the names were lost and the arguments kept their order.
- `local x .~ ...` creates new variables each time the statement runs. In 4.x it lost its `local` without a warning: each step of a loop
  added one more prior to the same `x`, so the posterior was wrong.
- A variable of a `local x ~ ...` statement has a key such as `x#12` in the context. The name of the variable is still `x`.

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
| `add_edge!(model, factor, variable, interface[, index])` | `connect_interface!(model, factor, variable, interface[, index])`; `add_edge!(model, variable, factor, data)` is the model write function |
| `datalabel`, `proxylabel` | `data_label`, `proxy_label` |
| `getname`, `index`, `fform` | `get_name`, `get_index`, `get_functional_form` |
| `returnval(context)` | `get_return_value(context)` |
| `is_nodelabel` | `is_node_label` |
| `getkey(::NodeDataExtraKey)` | `get_key` |
| `withopts`, `withoutopts` | `with_options`, `without_options` |
| `getlink`, `value` (variable properties), `properties.kind` | `get_link`, `get_value`, `get_kind` (on the node data) |
| `makevarref` | `make_variable_ref` |
| `contains_nodelabel` | `contains_node_label` |
| `by_nodetag` | `by_node_tag` |
| `returnval!(context, value)` | `set_return_value!(context, value)` |
| `firstwithindex`, `lastwithindex` | `first_with_index`, `last_with_index` |
| `unroll_nocreate`, `set_maycreate` | `unroll_no_create`, `set_may_create` |
| `getbackend`, `getplugins`, `getmodel`, `getkwargs`, `getsource` | `get_strategy`, `get_plugins`, `get_model`, `get_kwargs`, `get_source` |
| `prettyname(fform)` | `get_pretty_name(fform)` (one argument, extend it for a type) or `get_pretty_name(strategy, fform)` (optional, extend it for a strategy) |
| Constraints plugin: `getconstraint`, `getconstraints`, `getindices`, `getnames`, `getsubmodel`, `getvariable`, `getvariables` | `get_constraint`, `get_constraints`, `get_indices`, `get_names`, `get_submodel`, `get_variable`, `get_variables` |
| Meta plugin: `getmetainfo`, `getmetaobjects`, `getnodedescriptor`, `getsubmodelmeta`, `getgeneralsubmodelmeta`, `getspecificsubmodelmeta`, `fargs` | `get_meta_info`, `get_meta_objects`, `get_node_descriptor`, `get_submodel_meta`, `get_general_submodel_meta`, `get_specific_submodel_meta`, `get_arguments` |

## Backends are strategies

The backend of 4.x is a strategy in 5.x. A strategy is a subtype of [`GraphPPL.AbstractStrategy`](@ref).

| 4.x | 5.x |
|:--- |:--- |
| A backend can be any type | A strategy must be a subtype of `GraphPPL.AbstractStrategy` (the type parameters of `Model` and `ModelGenerator` require it) |
| `DefaultBackend` | [`GraphPPL.DefaultStrategy`](@ref) |
| `with_backend(generator, backend)` | [`GraphPPL.with_strategy`](@ref) |
| `default_backend(model_function)` | [`GraphPPL.default_strategy`](@ref)`(model_function)` |
| `aliases`, `interfaces`, `factor_alias`, `interface_aliases`, `default_parametrization` | `get_aliases`, `get_interfaces`, `get_factor_alias`, `get_interface_aliases`, `get_default_parametrization` |
| `NodeType(backend, fform)`, `NodeBehaviour(backend, fform)` | `get_node_type(strategy, fform)`, `get_node_behaviour(strategy, fform)` |

`model_macro_interior(StrategyType, spec)` takes the strategy type, as in 4.x.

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
| `EdgeLabel` (fields `.name`, `.index`) | `EdgeData` (`get_name(edge)`, `get_index(edge)`) |
| `getextra(nodedata)` (all extras of a node) | No replacement. Read each key with `get_extra(nodedata, key)`. |

A label has no name. The name of a variable is in its node data.

## Reading the model

The model has no `getindex` methods. Of the `Graphs` functions, it has only `savegraph` and `loadgraph`.
`filter(predicate, model)` is now three functions: `filter_variables`, `filter_factors`, and `filter_nodes`. `filter_nodes` gives the variables, then the factors, each in the sequence of creation. In 4.x, the two kinds were mixed.

Use named functions:

| 4.x | 5.x |
|:--- |:--- |
| `model[label]` | [`GraphPPL.get_variable_data`](@ref)`(model, label)`, [`GraphPPL.get_factor_data`](@ref)`(model, label)` |
| `labels(model)`, `factor_nodes(model)`, `variable_nodes(model)` | [`GraphPPL.get_variables`](@ref)`(model)`, [`GraphPPL.get_factors`](@ref)`(model)` |
| `factor_nodes(model) do label, nodedata ... end` | `for label in get_factors(model); nodedata = get_factor_data(model, label); ...; end` |
| `neighbors(model, label)` | [`GraphPPL.variable_neighbors`](@ref), [`GraphPPL.factor_neighbors`](@ref) |
| `nv(model)`, `ne(model)` | `num_variables(model) + num_factors(model)`, `num_edges(model)` |
| `degree(model, label)` | `length(variable_neighbors(model, label))` or `length(factor_neighbors(model, label))` |
| `edges(model)` | `for f in get_factors(model), v in variable_neighbors(model, f); ...; end` |
| `isempty(model)` | `num_variables(model) == 0 && num_factors(model) == 0` |
| `model[factor, variable]` (edge data) | `get_edge_data(model, variable, factor)` |
| `model[]` (the root context) | `get_context(model)` |

The type of the model is `Model{S, T, P, X}` (storage, strategy, plugins, source). In 4.x, it wrapped a MetaGraphsNext graph.
The constructor `Model(fform, plugins, backend, source)` is now `Model(S, strategy, plugins, source, fform)`, where `S` is the storage type.
A user chooses the storage with `with_storage(generator, S)`. The default is `BipartiteStorage`.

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
| `parent(context)`, `shortname(context)`, `path_to_root(context)` | `get_parent(context)`, `get_short_name(context)`, `get_path_to_root(context)` |
| `Context(parent, fform)` | `create_child_context(parent, fform, options, interfaces)` |
| `context[name, index] = label` | `set_variable!(context, label, name, index)` |
| `fform(id)`, `index(id)` on a `FactorID` | `get_functional_form(id)`, `get_index(id)` |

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

- `GraphViz.load(model)` and `GraphPlot.gplot(model)`: removed with their extensions. A model shows itself as a picture, see [Visualization](@ref visualization).
- `prune!`: removed.
- `add_composite_factor_node!`, `copy_markov_blanket_to_child_context`, `generate_nodelabel`: internal functions, removed.
- `generate_factor_nodelabel`, `add_vertex!`, `neighbor_data`, `add_constant_node!`: internal functions, removed. To read the data of the neighbors, use `get_variable_data` with each label of `variable_neighbors(model, factor)`.
- `getcounter`, `setcounter!`, `to_symbol`: removed. The storage gives the labels.
- `UnknownPluginType`, `UnionPluginType`, `AbstractPluginTraitType`: removed with the plugin traits.

## [Errors in a model](@id migration-4-to-5-errors)

`create_model` throws a [`GraphPPL.ModelError`](@ref) for the known mistakes in a model. In 4.x, the same mistakes gave a `MethodError`, a `BoundsError`, an `UndefVarError`, or an `ErrorException` such as `Missing interface y`. Code that catches one of these types must use `error.cause`. See [Errors in a model](@ref model-errors).

An error in a function that the model calls, for example `error("...")` in your own function, stays as it is.
