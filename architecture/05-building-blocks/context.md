# Context

- Concrete types: `Context`, `FactorID`
- Decisions: 0002, 0012, 0013 (the same rule for reads: named functions, no `getindex`)
- Uses: `node-data.md` (labels), the node creation options (`FactorNodeCreationOptions`)
- Source: `src/context/context.jl`
- Tests: `test/context/context_tests.jl` (main's 4.9 context tests with the new names, and C1 to C5), `test/core/vardict_tests.jl`

## Responsibility

A context keeps the names and the hierarchy of one model call or submodel call.

- It maps each variable name of the call to a variable label, a collection of labels, or a proxy to a variable of the parent.
- It keeps the factor nodes and the child contexts of the call, each under a `FactorID`.
- It keeps the node creation options of the submodel call (decision 0002, point 4) and the return value of the call.

A context does not hold node data. The graph storage holds the node data (`graph-storage.md`).
There is one concrete `Context` type, and no context interface (decision 0002).

## FactorID

`FactorID(fform, index)` identifies a factor node or a child context in its parent context.
`index` counts the calls of `fform` in the context, from 1.

| Function | Returns |
|---|---|
| `get_functional_form(id)` | `fform` |
| `get_index(id)` | `index` |

Two `FactorID`s are equal if their indices are equal and their `factor_key`s are equal.
`factor_key(fform)` is `fform` for a function or a type, and the type of `fform` for any other object (main, commit ae5afda).
Thus GraphPPL never hashes or compares the value of a distribution object on the right side of `~`.

## Construction

| Function | Result |
|---|---|
| `Context()` | A root context with the functional form `identity`. |
| `Context(fform)` | A root context with the functional form `fform`. The model makes its root context with the model function. |
| `create_child_context(parent, fform, options, interfaces)` | A new child context. See below. |

`create_child_context(parent, fform, options::FactorNodeCreationOptions, interfaces::NamedTuple)`:

1. Makes a context with the depth `depth(parent) + 1` and the prefix `"<parent prefix>_<fform>"` (only `"<fform>"` below a root).
2. Adds it to `parent` under the next `FactorID(fform, index)`.
3. Keeps `options`.
4. For each `ProxyLabel` in `interfaces`, adds a proxy in the child under the interface name (the Markov blanket of the call). Other objects are constants, and the child does not keep them.

## Properties

| Function | Returns |
|---|---|
| `get_functional_form(context)` | The function of the call |
| `get_parent(context)` | The parent context, or `nothing` for a root |
| `get_depth(context)` | 0 for a root |
| `get_prefix(context)` | The names of the calls from the root, joined with `_` |
| `get_short_name(context)` | The prefix as a `String` |
| `get_path_to_root(context)` | A vector of contexts, from `context` to the root |
| `get_options(context)` | The `FactorNodeCreationOptions` of the call (empty options for a root) |
| `get_return_value(context)` | The return value of the call. Throws `UndefRefError` before `set_return_value!`, as in 4.9. |
| `set_return_value!(context, value)` | Sets the return value. A `VariableRef` or a `ProxyLabel` in `value` becomes its label. |

## Variables

`index` is `nothing`, one integer, or a tuple of integers.
A name has one kind: an individual variable, a vector variable, a tensor variable, or a proxy.

| Function | Returns |
|---|---|
| `has_variable(context, name)` | `true` if `name` is a variable of any kind, or a proxy |
| `has_variable(context, name, index)` | `true` if the variable `name` exists at `index` |
| `get_variable(context, name)` | The label, the collection (`ResizableArray`), or the proxy of `name`. Throws `KeyError`. |
| `get_variable(context, name, index)` | The label of `name` at `index` |
| `get_variable(context, ivar::IndexedVariable)` | The label or the collection that `ivar` names |
| `set_variable!(context, label, name, index)` | Adds `label` under `name` and `index`. Makes the collection if necessary. |
| `set_variable!(context, proxy::ProxyLabel, name)` | Adds a proxy under `name` |
| `individual_variables(context)`, `vector_variables(context)`, `tensor_variables(context)`, `proxies(context)` | The dictionaries by name, for reads |

## Factor nodes and children

| Function | Returns |
|---|---|
| `add_factor_node!(context, fform, label)` | Adds `label` under the next `FactorID(fform, index)`. Returns the `FactorID`. |
| `has_factor_node(context, fform, index)`, `has_factor_node(context, id)` | `true` if the factor node exists |
| `get_factor_node(context, fform, index)`, `get_factor_node(context, id)` | The `FactorNodeLabel`. Throws `KeyError`. |
| `factor_nodes(context)` | The dictionary from `FactorID` to `FactorNodeLabel` |
| `has_child(context, fform, index)`, `has_child(context, id)` | `true` if the child context exists |
| `get_child(context, fform, index)`, `get_child(context, id)` | The child `Context`. Throws `KeyError`. |
| `children(context)` | The dictionary from `FactorID` to the child `Context` |

The factor nodes and the children of one `fform` share one counter.
A function is atomic or composite for one strategy, so in practice one `fform` has factor nodes or children, not both.

## Invariants

| ID | Invariant |
|---|---|
| C1 | **One kind for each name.** A name is at most one of: an individual variable, a vector variable, a tensor variable. `get_or_create!` throws an error if a call uses a name with another kind. A proxy is not a kind: a proxy and an individual variable can have the same name (for example, a submodel with the interface `x` that makes `local x`). Then `get_or_create!` and `get_variable` give the individual variable, as in 4.9. |
| C2 | **Unique FactorIDs.** In one context, each `FactorID` names at most one factor node or one child. The indices of one `fform` are 1, 2, 3, ... in the sequence of the calls. |
| C3 | **Tree.** `get_parent(get_child(context, id)) === context`, and `get_depth(child) == get_depth(context) + 1`. |
| C4 | **No node data.** A context holds labels, not node data. |
| C5 | **Type stability.** `get_variable(context, name, index)` with an integer index returns a `VariableNodeLabel`. |

## 4.9 names

Decision 0013 removed `getindex` from the model. The context follows the same rule.

| 4.9 | 5.0 |
|---|---|
| `haskey(context, name)` | `has_variable(context, name)` |
| `context[name]` | `get_variable(context, name)` |
| `context[ivar::IndexedVariable]` | `get_variable(context, ivar)` |
| `context[name, index] = label` | `set_variable!(context, label, name, index)` |
| `context[fform, index]` for a child | `get_child(context, fform, index)` |
| `context[fform, index]` for a factor node | `get_factor_node(context, fform, index)` |
| `context[id::FactorID]` | `get_child(context, id)` or `get_factor_node(context, id)` |
| `haskey(context, id::FactorID)` | `has_child(context, id)` or `has_factor_node(context, id)` |
| `Context(parent, fform, options)` and `copy_markov_blanket_to_child_context(child, interfaces)` | `create_child_context(parent, fform, options, interfaces)` |
| `fform(context)`, `parent(context)`, `shortname(context)`, `path_to_root(context)` | `get_functional_form`, `get_parent`, `get_short_name`, `get_path_to_root` |
| `returnval(context)`, `returnval!(context, value)` | `get_return_value`, `set_return_value!` |
| `context_options(context)` | `get_options(context)` |
| `fform(id)`, `index(id)` for a `FactorID` | `get_functional_form(id)`, `get_index(id)` |
| `count(context, fform)`, `generate_factor_nodelabel(context, fform)` | Internal. `add_factor_node!` and `create_child_context` make the `FactorID`. |

## Implementation notes

- The dictionaries are `UnorderedDictionary` from Dictionaries.jl, as in 4.9.
- The branch type `Index{D}` and `ContextInterface` are removed (decision 0002, points 1 and 3). Dispatch on `nothing`, `Integer`, and `Tuple` is direct.
- A label is `isbits` (one `Int`). An empty slot of a `Vector` of an `isbits` type holds a random value, and `isassigned` is true for it.
  Thus `ResizableArray` fills new empty slots with `unassigned_value(T)`, and its `isassigned` checks for that value. For the labels, the value is label 0. The storage gives labels from 1.
  In 4.9, `NodeLabel` was not `isbits`, so this problem did not occur.
- The label types act as scalars in broadcast and iteration (`length`, `size`, `broadcastable`, `iterate`), as the 4.9 `NodeLabel`.
