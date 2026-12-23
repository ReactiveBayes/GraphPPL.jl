# RxInfer migration guide: GraphPPL 4.9 to 5.0

This guide is for a person or an agent that ports RxInfer to GraphPPL 5.0.
Each section gives the 4.9 API, the 5.0 API, and the RxInfer files that use it.

- Reference commit of RxInfer: `123c0d81` for the line numbers. The names were checked again against RxInfer 6.3.0 (`82e5b71f`); sections 26 and 27 are new since the reference commit. Find the uses again with the `grep` command in each section.
- Status column: **done** means that GraphPPL 5.0 has the code. At this time, all rows are done. The port of RxInfer is in the draft pull request ReactiveBayes/RxInfer.jl#717.
- The general guide for users is `docs/src/migration_4_to_5.md` (decision 0005). This file is only for RxInfer.
- Add one entry to this file for each change that RxInfer must follow.

## Summary

| # | 4.9 | 5.0 | Status | Decision |
|---|---|---|---|---|
| 1 | `plugin_type(plugin)` and the traits `FactorNodePlugin`, `VariableNodePlugin`, `FactorAndVariableNodesPlugin` | Remove. Define only the hooks that the plugin needs. | done | 0010 |
| 2 | `preprocess_plugin(plugin, model, context, label, nodedata, options)` for a variable node | `on_variable!(plugin, model, label::VariableNodeLabel, options)` | done | 0010 |
| 3 | `preprocess_plugin(plugin, model, context, label, nodedata, options)` for a factor node | `on_factor!(plugin, model, label::FactorNodeLabel, options)` | done | 0010 |
| 4 | (no edge hook) | `on_edge!(plugin, model, variable, factor)`, optional | done | 0010 |
| 5 | `postprocess_plugin(plugin, model)` | `on_model!(plugin, model)` | done | 0010 |
| 6 | Extras keys are not declared. Any key can be written. | Each plugin declares its keys with `variable_fields`, `factor_fields`, `edge_fields`. A write to an undeclared key is an error. A read of an undeclared key acts as in 4.9: `has_extra` is false, and `get_extra` with a default gives the default. | done | 0004 |
| 7 | `GraphPPL.with_backend(generator, backend)` | `GraphPPL.with_strategy(generator, strategy)` | done | 0003, 0009 |
| 8 | `GraphPPL.get_model_type(backend)` and similar backend functions | Remove. The caller chooses the storage with `with_storage`. The default is `BipartiteStorage`. | done | 0003 |
| 9 | `GraphPPL.Model` (one concrete type over MetaGraphsNext) | `GraphPPL.Model{S, T, P, X}`. Dispatch on `GraphPPL.Model` without parameters still works. | done | 0011 |
| 10 | `NodeLabel`, `NodeData`, `VariableNodeProperties`, `FactorNodeProperties` | `VariableNodeLabel`, `FactorNodeLabel`, `VariableNodeData{X}`, `FactorNodeData{X}`, `EdgeData{X}` | done | 0004 |
| 11 | `prune!` | Remove. RxInfer does not use it. | done | 0007 |
| 12 | `getproperties(nodedata)`, then `getname`, `fform`, `is_random`, and others on the properties | The accessors directly on the node data, with the names of row 15: `get_name(nodedata)`, `get_functional_form(nodedata)`, `is_random(nodedata)`. `getproperties` goes away. | done | 0004, 0012 |
| 13 | `neighbors(::FactorNodeProperties)`: a list of (label, edge label, data) | `variable_neighbors(model, label)` and `get_edge_data(model, variable, factor)`. Same order as in 4.9. | done | 0011 |
| 14 | `is_factor(nodedata)`, `is_variable(nodedata)` | Dispatch on `FactorNodeData` and `VariableNodeData`. | done | 0004 |
| 15 | Function names with joined words | Function names with an underscore between the words. See the section "15: renamed functions". | done | 0012 |
| 16 | A hook returns new node data | Not possible. A hook changes the extras in place. See the section "16: plugins cannot replace node data". | done | 0010 |
| 17 | `model[label]`, `nv`, `ne`, `degree(model, label)`, `neighbors(model, label)`, `labels(model)` | `get_variable_data`, `get_factor_data`, `num_variables`, `num_factors`, `num_edges`, `variable_neighbors`, `factor_neighbors`, `get_variables`, `get_factors`. See the table in decision 0013. | done | 0013 |
| 18 | `NodeCreationOptions` | `VariableNodeCreationOptions` for variables, `FactorNodeCreationOptions` for factors. See the section "18: two types of node creation options". | done | 0010 |
| 19 | `context[name]`, `context[fform, index]`, `haskey(context, ...)`, `fform(context)`, `context_options(context)`, `returnval(context)` | Named functions: `get_variable`, `get_child`, `get_factor_node`, `has_variable`, `get_functional_form`, `get_options`, `get_return_value`. See the section "19: context functions". | done | 0002, 0013 |
| 20 | `aliases`, `interfaces`, `factor_alias`, `interface_aliases`, `default_parametrization`, `NodeType`, `NodeBehaviour` | `get_aliases`, `get_interfaces`, `get_factor_alias`, `get_interface_aliases`, `get_default_parametrization`, `get_node_type`, `get_node_behaviour`. See the section "20 and 21: the strategy". | done | 0009, 0012 |
| 21 | A backend can be any type | A strategy must be a subtype of `GraphPPL.AbstractStrategy`. | done | 0009 |
| 22 | `getmodel`, `getkwargs`, `getbackend` | `get_model`, `get_kwargs`, `get_strategy` (row 15) | done | 0012 |
| 23 | `EdgeLabel` | `EdgeData{X}`. See the section "23: edge data". | done | 0004 |
| 24 | `variable_nodes(model) do label, data`, `factor_nodes(model) do label, data` | A loop over `get_variables(model)` or `get_factors(model)`. See the section "24: loops over the nodes". | done | 0013 |
| 25 | `__evaluate_fform` | `__evaluate_functional_form` | done | 0012 |
| 26 | `warnings_enabled(backend)` (4.10) | `warnings_enabled(strategy)`, same name. See the section "26: warnings". | done | 0009 |
| 27 | The extra `from_priors` (RxInfer 6.3) | Must be declared by the plugin that writes it. See the section "27: the `from_priors` extra". | done | 0004 |
| 28 | `filter(predicate, model)` | `filter_variables`, `filter_factors`, `filter_nodes`. RxInfer uses it only in tests. | done | 0021 |

The names of the backend type in RxInfer (`ReactiveMPGraphPPLBackend`) are RxInfer names. RxInfer can keep them or rename them to "strategy". But the type must be a subtype of `GraphPPL.AbstractStrategy` (row 21).

## 1 to 5: plugin hooks

```sh
grep -rn "plugin_type\|preprocess_plugin\|postprocess_plugin" src
```

At the reference commit, these files use the hooks:

- `src/model/plugins/reactivemp_inference.jl`
- `src/model/plugins/reactivemp_free_energy.jl`
- `src/model/plugins/reactivemp_force_marginal_computation_plugin.jl`
- `src/model/plugins/initialization_plugin.jl`

Rules for 5.0:

- Each hook has a default method that does nothing. If a 4.9 hook only returned `label, nodedata`, delete it.
- A hook runs after the storage adds the node. It gets the label, not the data.
  Read the data with `GraphPPL.get_variable_data(model, label)` or `GraphPPL.get_factor_data(model, label)`.
- A hook changes the data in place, with `set_extra!`. It returns `nothing`. It cannot replace the label or the data.
- The hook gets no context argument. The node data holds its context (decision 0004, point 7).

Example: the factor hook of `ReactiveMPInferencePlugin`.

```julia
# 4.9
GraphPPL.plugin_type(::ReactiveMPInferencePlugin) = FactorAndVariableNodesPlugin()
function GraphPPL.preprocess_plugin(plugin::ReactiveMPInferencePlugin, model::Model, context::Context,
                                    label::NodeLabel, nodedata::NodeData, options::NodeCreationOptions)
    preprocess_plugin(plugin, nodedata, getproperties(nodedata), options)
    return label, nodedata
end

# 5.0
function GraphPPL.on_factor!(plugin::ReactiveMPInferencePlugin, model::GraphPPL.Model,
                             label::GraphPPL.FactorNodeLabel, options)
    nodedata = GraphPPL.get_factor_data(model, label)
    # the body of the 4.9 method for `FactorNodeProperties`, unchanged
    return nothing
end
# The 4.9 method for `VariableNodeProperties` did nothing. Delete it.
```

## 6: declared extras

```sh
grep -rn "NodeDataExtraKey\|setextra!\|getextra\|hasextra" src
```

RxInfer already uses typed keys (`ReactiveMPExtraFactorNodeKey`, `ReactiveMPExtraVariableKey`, and others).
In 5.0, the plugin that writes a key must declare it. Use the type of the typed key as the declared type.

```julia
GraphPPL.variable_fields(::Type{<:ReactiveMPInferencePlugin}) = @NamedTuple{rmp_variable::ReactiveMP.AbstractVariable}
GraphPPL.factor_fields(::Type{<:ReactiveMPInferencePlugin}) =
    @NamedTuple{rmp_factornode::ReactiveMP.AbstractFactorNode, algorithm::Any}
```

- Declare on the plugin type, not on the instance.
- `NodeDataExtraKey{K, T}` stays as in 4.9. `hasextra`, `getextra`, `setextra!`, and `getkey` become `has_extra`, `get_extra`, `set_extra!`, and `get_key` (row 15).
- A second `set_extra!` to the same key on the same node throws an error, as in 4.9.

- Declare each key in one plugin only. Two declarations of the same key give an error at `create_model`.
- A key that a plugin reads but does not write needs no declaration in that plugin.
- If no plugin declares a key, `has_extra(data, key)` is false and `get_extra(data, key, default)` gives `default`, as in 4.9. Thus `getextra(nodedata, GraphPPL.MetaExtraKey, nothing)` in `reactivemp_inference.jl` works without the meta plugin. `get_extra(data, key)` without a default and `set_extra!` throw an error for an undeclared key.
- Use the narrowest correct type. `Any` is permitted, but a read of an `Any` slot is not type stable.
- The `MetaPlugin` declares only `meta` (for variables and factors). A `NamedTuple` meta object, for example `Normal(x, y) -> (meta = M, algorithm = A)`, writes each key, as in 4.9. But a key other than `meta` must be declared by another plugin of the model, for example `algorithm` by the RxInfer plugin. Otherwise `create_model` throws `UndeclaredMetaKeyError`. RxInfer reads only `MetaExtraKey` from the meta plugin.
- The `VariationalConstraintsPlugin` declares `factorized`, `marginal_form_constraint`, and `messages_form_constraint` for variables, and `factorization_constraint_bitset` and `factorization_constraint_indices` for factors. The keys `VariationalConstraints*Key` that RxInfer reads stay as in 4.9.
- The read and write API is in `05-building-blocks/node-data.md`.

## 7 and 8: strategy and storage

```sh
grep -rn "with_backend\|default_backend\|get_model_type" src
```

At the reference commit, `src/inference/streaming.jl` calls `GraphPPL.with_backend`. Replace it with `GraphPPL.with_strategy`.
RxInfer must not choose the storage. A user can choose it with `GraphPPL.with_storage`.

## 12 to 14: node data accessors and factor neighbors

```sh
grep -rn "getproperties\|VariableNodeProperties\|FactorNodeProperties\|GraphPPL.neighbors\|is_factor(\|is_variable(" src
```

At the reference commit, these calls are in `src/model/plugins/reactivemp_inference.jl` (lines 257, 317, 334, 344, 363, 498, 542, 582, 656, 780, 885, 909) and `src/model/plugins/reactivemp_free_energy.jl` (lines 68, 89, 96).

- Replace `getproperties(nodedata)::GraphPPL.VariableNodeProperties` with `nodedata::GraphPPL.VariableNodeData`, and call the accessors on `nodedata`.
- Replace `getproperties(nodedata)::GraphPPL.FactorNodeProperties` with `nodedata::GraphPPL.FactorNodeData`.
- A method that dispatches on `VariableNodeProperties` or `FactorNodeProperties` must dispatch on `VariableNodeData` or `FactorNodeData`.
- `GraphPPL.neighbors(nodeproperties)` gave tuples `(variable label, edge label, variable data)`. In 5.0, the factor data does not know its neighbors, so the call needs the model and the factor label:

  ```julia
  for variable in GraphPPL.variable_neighbors(model, factor)
      edge = GraphPPL.get_edge_data(model, variable, factor)      # interface name and index
      data = GraphPPL.get_variable_data(model, variable)
  end
  ```

  The order is the order of the edge creation, as in 4.9 (storage invariant S4).

## 15: renamed functions

Decision 0012: each GraphPPL function name splits its words with an underscore. The 4.9 names are not kept as aliases.
This table grows when a layer of GraphPPL gets the new names. Status "done" means that GraphPPL 5.0 has the new name.

| 4.9 | 5.0 | Status |
|---|---|---|
| `hasextra` | `has_extra` | done |
| `getextra` | `get_extra` | done |
| `setextra!` | `set_extra!` | done |
| `add_edge!(model, factor, variable, interface[, index])` | `connect_interface!` (RxInfer does not call it) | done |
| `getkey(::NodeDataExtraKey)` | `get_key` | done |
| `getname(properties)` | `get_name(nodedata)` | done |
| `index(properties)` | `get_index(nodedata)` | done |
| `getlink(properties)` | `get_link(nodedata)` | done |
| `value(properties)` | `get_value(nodedata)` | done |
| `properties.kind` | `get_kind(nodedata)` | done |
| `getcontext(nodedata)` | `get_context(nodedata)` | done |
| `fform(properties)` | `get_functional_form(nodedata)` | done |
| `getcontext(model)` | `get_context(model)` | done |
| `getbackend(model)`, `getbackend(generator)` | `get_strategy(model)`, `get_strategy(generator)` | done |
| `getplugins`, `getmodel`, `getkwargs` | `get_plugins`, `get_model`, `get_kwargs` | done |
| `getsource(generator)` | `get_source(generator)` | done |
| `getorcreate!` | `get_or_create!` | done |
| `getifcreated` | `get_if_created` | done |
| `makevarref` | `make_variable_ref` | done |
| `datalabel` | `data_label` | done |
| `proxylabel` | `proxy_label` | done |
| `is_nodelabel`, `contains_nodelabel` | `is_node_label`, `contains_node_label` | done |
| `by_nodetag` | `by_node_tag` | done |
| `getname`, `index` on `IndexedVariable` and `ProxyLabel` | `get_name`, `get_index` | done |
| `returnval(context)`, `returnval!(context, value)` | `get_return_value`, `set_return_value!` | done |
| `prettyname(fform)` | `get_pretty_name(fform)`, or `get_pretty_name(strategy, fform)` for a strategy. Both are optional. | done |
| `withopts`, `withoutopts` (node creation options) | `with_options`, `without_options` | done |
| `firstwithindex`, `lastwithindex` | `first_with_index`, `last_with_index` | done |
| `unroll_nocreate`, `set_maycreate` | `unroll_no_create`, `set_may_create` | done |
| Constraints plugin: `getconstraint`, `getconstraints`, `getindices`, `getname`, `getnames`, `getsubmodel`, `getvariable`, `getvariables`, `index`, `fform` | `get_constraint`, `get_constraints`, `get_indices`, `get_name`, `get_names`, `get_submodel`, `get_variable`, `get_variables`, `get_index`, `get_functional_form` | done |
| Meta plugin: `getmetainfo`, `getmetaobjects`, `getnodedescriptor`, `getsubmodel`, `getsubmodelmeta`, `getgeneralsubmodelmeta`, `getspecificsubmodelmeta`, `getkey`, `fform`, `fargs` | `get_meta_info`, `get_meta_objects`, `get_node_descriptor`, `get_submodel`, `get_submodel_meta`, `get_general_submodel_meta`, `get_specific_submodel_meta`, `get_key`, `get_functional_form`, `get_arguments` | done |

Names of Base and of other packages keep their style (`haskey`, `getindex`, `isassigned`). The common Julia abbreviations `args`, `kwargs`, `typeof`, and `eltype` stay in GraphPPL names.

At the reference commit, RxInfer calls these renamed functions:

| File | 4.9 | 5.0 |
|---|---|---|
| `src/model/plugins/reactivemp_inference.jl` (9 times) | `GraphPPL.getname` | `GraphPPL.get_name` |
| `src/model/plugins/reactivemp_inference.jl` (6 times) | `GraphPPL.getkey` | `GraphPPL.get_key` |
| `src/model/plugins/reactivemp_inference.jl` (3 times), `initialization_plugin.jl` (import and 1 time) | `fform` | `get_functional_form` |
| `src/model/plugins/reactivemp_inference.jl` (2 times) | `GraphPPL.index` | `GraphPPL.get_index` |
| `src/model/plugins/reactivemp_inference.jl` | `GraphPPL.is_nodelabel`, `GraphPPL.getifcreated`, `GraphPPL.returnval` | `GraphPPL.is_node_label`, `GraphPPL.get_if_created`, `GraphPPL.get_return_value` |
| `src/model/model.jl` (3 times) | `GraphPPL.datalabel` | `GraphPPL.data_label` |

```sh
grep -rnE "\b(hasextra|getextra|setextra!|getkey|getname|getlink|getcontext|fform|getorcreate!|getifcreated|datalabel|is_nodelabel|returnval|index)\(" src
```

## 16: plugins cannot replace node data

A 4.9 hook could return new node data, for example to make a variable a constant. In 5.0, this is not possible (decision 0010). RxInfer does not do this.

## 18: two types of node creation options

The 4.9 `NodeCreationOptions` is now two types: `VariableNodeCreationOptions` and `FactorNodeCreationOptions`.
Their methods are the same as in 4.9 (`haskey`, `getindex`, `get`, `keys`), and `withopts`, `withoutopts` are now `with_options`, `without_options` (row 15).

- A variable gets `VariableNodeCreationOptions`: `get_or_create!(model, context, options, name, index...)`, `data_label(model, context, options, name, collection)`, and `on_variable!(plugin, model, label, options)`.
- A factor gets `FactorNodeCreationOptions`: `make_node!`, `add_atomic_factor_node!`, and `on_factor!(plugin, model, label, options)`.

At the reference commit, `src/model/model.jl` lines 248, 261, and 272 create data variables. Change the type name and the function name (row 15):

```julia
# 4.9
GraphPPL.datalabel(model, context, GraphPPL.NodeCreationOptions(; kind = :data, factorized = true), key, collection)

# 5.0
GraphPPL.data_label(model, context, GraphPPL.VariableNodeCreationOptions(; kind = :data, factorized = true), key, collection)
```

The signatures of the hooks in `reactivemp_inference.jl`, `reactivemp_free_energy.jl`, `reactivemp_force_marginal_computation_plugin.jl`, and `initialization_plugin.jl` name `NodeCreationOptions`.
After the change to the hooks (sections 1 to 5), most of these methods go away. In the methods that stay, use the new type names, or remove the type of `options`.

```sh
grep -rn "NodeCreationOptions" src ext
```

## 19: context functions

The context has no `getindex`, `setindex!`, or `haskey` methods. It has named functions, as the model (decision 0013).
The full table is in `05-building-blocks/context.md`, section "4.9 names".
`FactorID`, `children(context)`, `individual_variables`, `vector_variables`, `tensor_variables`, `VarDict`, and `IndexedVariable` stay as in 4.9.

```sh
grep -rn "context\[\|fform(\|context_options\|returnval\|getcontext\|path_to_root" src/model
```

At the reference commit, RxInfer uses these functions:

| File and line | 4.9 | 5.0 |
|---|---|---|
| `initialization_plugin.jl` 6 to 14 | `import GraphPPL: ..., fform, ..., NodeLabel, context_options` | `get_functional_form`, `get_options`. Remove `NodeLabel` (row 10). |
| `initialization_plugin.jl` 157 | `context_options(child)` | `GraphPPL.get_options(child)` |
| `initialization_plugin.jl` 160, 166 | `fform(factor_id)` | `GraphPPL.get_functional_form(factor_id)` |
| `initialization_plugin.jl` 177 | `context[getvardescriptor(...)]` (an `IndexedVariable`) | `GraphPPL.get_variable(context, getvardescriptor(...))` |
| `initialization_plugin.jl` 261 | `GraphPPL.fform(GraphPPL.getcontext(model))` | `GraphPPL.get_functional_form(GraphPPL.get_context(model))` |
| `reactivemp_inference.jl` 786 | `GraphPPL.returnval(GraphPPL.getcontext(model))` | `GraphPPL.get_return_value(GraphPPL.get_context(model))` |
| `reactivemp_inference.jl` 792, 811 | `GraphPPL.getcontext(model)` | `GraphPPL.get_context(model)` |

- `pairs(children(context))` gives `FactorID => Context`, as in 4.9.
- The root context of a model has the model function as its functional form, as in 4.9.
- `get_return_value` throws `UndefRefError` before the model sets the return value, as in 4.9.

## 20 and 21: the strategy

```sh
grep -rn "GraphPPL.NodeType\|GraphPPL.NodeBehaviour\|GraphPPL.aliases\|GraphPPL.interfaces\|GraphPPL.factor_alias\|GraphPPL.interface_aliases\|GraphPPL.default_parametrization" src test ext
```

At the reference commit, there are about 60 uses: `src/model/graphppl.jl` (lines 203 to 417), `src/model/plugins/initialization_plugin.jl` (lines 368 to 381), and the tests.

- Add `get_` to each name: `GraphPPL.get_aliases(::ReactiveMPGraphPPLBackend, fform)`, and so on. `NodeType` and `NodeBehaviour` become `get_node_type` and `get_node_behaviour`. The return types (`Atomic`, `Composite`, `Stochastic`, `Deterministic`) stay as in 4.9.
- `ReactiveMPGraphPPLBackend` (`src/model/graphppl.jl`, line 11) must be a subtype of `GraphPPL.AbstractStrategy`:

  ```julia
  struct ReactiveMPGraphPPLBackend{T} <: GraphPPL.AbstractStrategy
      should_contract_node::T
  end
  ```

- A strategy must implement `get_aliases`, `get_factor_alias`, `get_interfaces`, `get_interface_aliases`, `get_default_parametrization`, `get_node_type`, `get_node_behaviour`, and `instantiate`. A missing method throws `GraphPPLInterfaceNotImplemented`.
- `get_pretty_name(strategy, fform)` is optional. The default calls `get_pretty_name(fform)`, which gives `string(fform)`. RxInfer does not have to implement it. The model view works without it.

## 23: edge data

```sh
grep -rn "EdgeLabel" src
```

At the reference commit, `src/model/plugins/reactivemp_inference.jl` (lines 629 and 635) dispatches on `GraphPPL.EdgeLabel`.
Dispatch on `GraphPPL.EdgeData`. Replace `edge.name` and `edge.index` with `GraphPPL.get_name(edge)` and `GraphPPL.get_index(edge)`.
Read the edge data with `GraphPPL.get_edge_data(model, variable, factor)` (rows 12 to 14).

## 24: loops over the nodes

```sh
grep -rn "variable_nodes\|factor_nodes" src
```

GraphPPL 5.0 does not define `variable_nodes(model)` or `factor_nodes(model)` (decision 0013). `factor_nodes(context)` stays.
At the reference commit, these files call them with a `do` block (about 14 calls):
`src/model/plugins/reactivemp_inference.jl` (import at line 19; lines 316 to 908), `reactivemp_free_energy.jl` (lines 55 and 67), `reactivemp_force_marginal_computation_plugin.jl` (line 29), `src/inference/batch.jl` (line 488), and `src/inference/streaming.jl` (line 283).

```julia
# 4.9
factor_nodes(model) do label, nodedata
    # ...
end

# 5.0
for label in GraphPPL.get_factors(model)
    nodedata = GraphPPL.get_factor_data(model, label)
    # ...
end
```

The same for variables, with `get_variables` and `get_variable_data`. The order is the order of creation, as in 4.9.
`return factor_nodes(model) do ... end` (`reactivemp_inference.jl`, line 361) returned `nothing` in 4.9. Use `return nothing` after the loop.

## 25: `__evaluate_fform`

`src/model/plugins/initialization_plugin.jl` (lines 373 and 377) calls `GraphPPL.__evaluate_fform`. In 5.0, it is `GraphPPL.__evaluate_functional_form`, with the same arguments.

## 26: warnings

`GraphPPL.warnings_enabled(::ReactiveMPGraphPPLBackend)` (`src/model/graphppl.jl`, RxInfer 6.3) needs no change, except that the backend must be a subtype of `GraphPPL.AbstractStrategy` (row 21).
The function is optional for a strategy, and the default is `true`.

## 27: the `from_priors` extra

`src/model/plugins/initialization_strategy.jl` (RxInfer 6.3) writes `FromPriorsExtraKey` to variable nodes from `postprocess_plugin`.
The plugin that writes it must declare it (section 6):

```julia
GraphPPL.variable_fields(::Type{<:InitializationPlugin}) = @NamedTuple{from_priors::Any}
```

`InitializationPlugin` (`src/model/plugins/initialization_plugin.jl`) has that `postprocess_plugin` method.
The same file calls `GraphPPL.Graphs.neighbors(model, label)` on a variable (now `factor_neighbors(model, label)`) and `GraphPPL.neighbors(getproperties(model[factor]))` (sections 12 to 14).
`src/report/approximations.jl` dispatches on `VariableNodeProperties` and reads `getname`, `index`, and `value` (sections 12 to 15).

## Notes from the port (2026-12-23)

- `node_algorithm` and `node_interface_key` in `reactivemp_inference.jl` need the model and the label of the factor, because the factor data does not know its neighbors.
- A label has no name. `getname(ref::GraphVariableRef)` reads it from the variable data, and the errors for half-edges and unused variables use `variable_display(data)`.
- A test that calls `apply_init!` on a model without `InitializationPlugin` fails, because no plugin declares `init_msg` and `init_mar`. Add a plugin that declares them.
- `infer` adds `GraphPPL.NodeStatementPlugin()`, so that the model of a result can be drawn with its loops.
- `getmodel` is now a function of RxInfer only. It was an extension of `GraphPPL.getmodel`.
