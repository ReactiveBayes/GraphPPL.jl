# Model construction

- Source: `src/operations/variable_node_creation.jl` (`get_or_create!`, `get_if_created`, `add_variable_node!`), `src/operations/factor_node_materialization.jl` (`make_node!`, interfaces, edges, submodels), `src/core/variable_ref.jl` (`VariableRef`, `data_label`), `src/core/proxy_label.jl` (`ProxyLabel`, `unroll`), `src/core/anonymous_variable.jl` (anonymous variables and folding)
- Decisions: 0002, 0004, 0010, 0011, 0012
- Uses: [`model.md`](model.md) (the write functions), [`context.md`](context.md), [`strategy.md`](strategy.md), [`node-data.md`](node-data.md)
- Called by: the code that the `@model` macro generates ([`dsl.md`](dsl.md)), and `create_model`
- Tests: `test/graph_construction_tests.jl` (the end-to-end oracle, decision 0006), `test/model/model_operations_tests.jl`, `test/operations/variable_node_creation_tests.jl`, `test/operations/factor_node_materialization_tests.jl`, `test/model/model_construction_tests.jl`, `test/multi_and_zero_output_tests.jl`, `test/model/graph/indexing_refs_tests.jl`. The table of invariants names the test for each ID.

## Responsibility

The model-construction layer applies the semantics of the model syntax.
It decides which variable nodes, factor nodes, and edges to create, and in which sequence.
It writes to the graph only through the write functions of the model (model invariant M1).
It writes names and factor IDs to the context.

## Statements

The `@model` macro converts each statement to calls of this layer (`dsl.md`).

| Syntax | Meaning |
|---|---|
| `x ~ f(args...)` | Connect `x` to a new node for `f`. Generated code: `make_node!(model, context, options, f, lhs, rhs)`. |
| `x ~ f(args...) where { k = v, ... }` | The same, with node creation options. The plugins read them in `on_factor!`. |
| `x := f(args...)` | A deterministic statement. The macro converts it to `x ~ f(args...) where { is_deterministic = true }`. GraphPPL does not read `is_deterministic`. A plugin can read it. |
| `x .~ f(args...)` | Broadcast: one `make_node!` call for each element. See the scenario "broadcast statement". |
| `local x ~ f(args...)` | Make a new variable for each run of the statement (also in a loop). The name of the variable is `x`. The context keeps it under a key with the number of its label, for example `x#12`, which is not a valid name in the code of a model. A variable `x` outside the loop does not change. |
| `local x .~ f(args...)` | The same, with new variables for each element. The left side must be a name without an index. |
| `x[i] ~ ...`, `x[i, j] ~ ...` | The left side is an element of a vector variable or a tensor variable. |
| `f(new(x[i]))` | On the right side: the use of `x[i]` can create the variable `x[i]`. See "`new`". |
| `(a, b) ~ m(x = x)` | A multi-output submodel call, by position. |
| `(o1 = a, o2 = b) ~ m(x = x)` | A multi-output submodel call, by interface name. |
| `return value` | The return value of the model function. `set_return_value!` keeps it in the context. A `VariableRef` or a `ProxyLabel` in the value becomes its label. |

A nested call on the right side, for example `sqrt(σ2)` in `x ~ Normal(μ, sqrt(σ2))`, becomes an anonymous variable with its own `~` statement and the option `anonymous = true`.
An index on the right side (`x[i]`) is not converted.

## Variables

### Shape from the index

`get_or_create!(model, context, options, name, index...)` gets a variable, or creates it if it does not exist (`src/operations/variable_node_creation.jl`).

| Index | Kind of name | Result |
|---|---|---|
| `nothing` | individual variable | the `VariableNodeLabel` |
| one integer | vector variable | the collection (`ResizableArray`) |
| more integers | tensor variable | the collection |
| a range, or more ranges | vector or tensor variable | creates each element of the range, and returns the collection |
| an empty range | — | error |
| another index | — | the variable if `has_variable(context, name)`, otherwise an error |

If the name has another kind in the context, `get_or_create!` throws (`throw_if_individual_variable`, `throw_if_vector_variable`, `throw_if_tensor_variable`, context invariant C1).
For an individual variable, only an individual variable with the same name counts. A proxy with the same name does not count (as in 4.9). See `11-risks.md` for the C1 proxy rule.

`add_variable_node!` makes the node data from the options: `kind` (default `:random`), `value`, and `link`. Then it calls `add_variable!(model, data, options)`, which runs `on_variable!`. Then it adds the label to the context.

### Constants

A value on the right side that is not a label, a proxy, or a collection of labels becomes a new constant variable node, one for each use (`get_if_created`).
Its name is `:constvar`, its kind is `:constant`, and its value is the value.
The context keeps it under a unique key (`add_unique_variable_node!`), so that it does not replace another variable with the same name.

### `VariableRef`

The generated code makes a `VariableRef` for a name on the left side of `~` that is not defined yet (`make_variable_ref`, `src/core/variable_ref.jl`).

- For an atomic node, `make_variable_ref` creates the variable at once (unless the index is empty), and the reference keeps the label or the collection.
- For a composite node (a submodel), it creates the variable at once only if the index has a value. Otherwise, the reference is lazy. The shape comes from the first use, maybe inside the submodel.
- A `VariableRef` can keep an external collection. `data_label` uses one. Then `check_external_collection_compatibility` checks each index against the collection. An index that is not in the collection throws an error.

A `VariableRef` always creates its variable in its own context (`ref.context`), also when the use is in a child context.

### `ProxyLabel`

The generated code wraps each variable on the left side and on the right side of `~` in a proxy label (`proxy_label(name, object, index, maycreate)`, `src/core/proxy_label.jl`).

- An object that cannot be proxied (`is_proxied` is `False()`, for example a number) is not wrapped. With an index, `proxy_label` returns `object[index...]`.
- On the left side, `maycreate` is `True()`. On the right side, it is `False()`, except in `new(...)`.
- A proxy of a proxy gets `proxied.maycreate | maycreate`. A data label has `maycreate = True()`, so each use of a data label can create its element.
- `unroll(proxy)` resolves the proxy to a label or a collection. If the chain ends in a `VariableRef` and `maycreate` is `True()`, `unroll` calls `get_or_create!` with the index of the chain (`lift_index`). If `maycreate` is `False()`, it calls `get_if_created`. If the chain ends in another object, `unroll` only indexes it.
- An index into a single label throws an error.

### `new`

`new(x[i])` on the right side makes a proxy with `maycreate = True()`.
If `x` is a `VariableRef`, `unroll` creates `x[i]` if it does not exist. Without `new`, the use of an `x[i]` that does not exist throws an error (a `BoundsError` in the test).

### Anonymous variables and folding

`create_anonymous_variable!(model, context)` gives a lazy `AnonymousVariable`.
`make_node!` decides what it becomes (`src/core/anonymous_variable.jl`, `src/operations/factor_node_materialization.jl`). This is "folding" in the glossary.

| Node behavior | Labels on the right side | Linked data of the labels | Result |
|---|---|---|---|
| `Deterministic` | none | — | No node. `make_node!` returns `(nothing, f(args...))`. The caller gets the value. |
| `Deterministic` | none, but the left side is a named variable | — | Error: "`f` cannot be used as a factor node. Both the arguments and the node are not stochastic." |
| `Deterministic` | some | all constant | A new constant anonymous variable with the value `f(values...)`. No factor node. |
| `Deterministic` | some | all constant or data | A new data anonymous variable with the value `(f, args)`. No factor node. |
| `Deterministic` | some | other | A new random anonymous variable and a factor node. |
| `Stochastic` | any | — | A new random anonymous variable and a factor node. |

The anonymous variable keeps the node data of the linked labels in `link`. Its name is `VariableNameAnonymous`. The context keeps it under a unique key.

## Factor nodes

`make_node!(model, context, options, fform, lhs, rhs)` dispatches on `get_node_type`, then on `get_node_behaviour`, then on a `True()` or `False()` decision to create the node (`08-patterns.md`).
The method that creates an atomic node does these steps:

1. Replace interface aliases in `rhs` (`get_interface_aliases`). Get the aliased functional form (`get_factor_alias`).
2. Add the left side under the one interface that `rhs` does not give (`prepare_interfaces`). If no interface or more than one interface is missing, throw an error.
3. Sort the interfaces in the sequence of `get_interfaces` (`sort_interfaces`).
4. Resolve each interface: `unroll`, then `get_if_created` (`materialize_interfaces`). This can create variables and constants.
5. Create the factor node (`add_atomic_factor_node!`): `add_factor!` (storage, then `on_factor!`), then `add_factor_node!(context, fform, label)`.
6. Add one edge for each interface, in the sorted sequence. An interface with a collection gets one edge for each element, with the indices 1, 2, ... (`connect_interface!(model, factor, variables, name, index)`).
7. Return `(factor label, unroll(lhs))`.

Positional arguments go through `get_default_parametrization` before step 1.
A distribution object on the right side (`θ ~ Beta(1, 1)`, `rhs` is `nothing`) becomes an atomic stochastic node with no inputs.

## Submodels

A composite `fform` (a model function) makes no factor node. The `@model` macro defines its `make_node!` method (`dsl.md`). That method does these steps:

1. `prepare_interfaces`: put the left side (or the tuple of left sides) under the missing interfaces of the submodel, in the sequence of its signature.
2. `create_child_context(parent, fform, options, interfaces)`: a new child context under the next `FactorID(fform, index)`. Each `ProxyLabel` in `interfaces` becomes a proxy in the child under the interface name. This is the Markov blanket of the call. Other objects are constants. The child does not keep them (`context.md`).
3. `add_terminated_submodel!`: run the body of the submodel in the child context.
4. `set_return_value!(child, value)`.
5. Return `(child context, lhs)`.

A submodel call must use keyword arguments. A positional argument throws an error.
For a multi-output call, the number of left sides must equal the number of interfaces that the right side does not give. Otherwise a fallback `make_node!` method throws an error that tells the numbers.

`add_toplevel_model!(model, context, fform, interfaces)` runs the top-level model in the root context with the option `created_by = fform`, then runs `on_model!` of each plugin (model invariant M5).

## Error cases

| Case | Error | Where | Test |
|---|---|---|---|
| A number on the left side of `~`, for example `y ~ Normal(x, 1)` with `m(y = 1.0)` | The message tells that the left side must be a variable and tells how to use `data_label` | `make_node!(::True, ..., lhs_interface::Number, ...)` | `test/graph_construction_tests.jl`, "A number on the left side of `~` gives a clear error" |
| The same variable on two interfaces of one node, for example `Normal(x, x)` or `x ~ Normal(x, 1)` | "Trying to create duplicate edge ... Make sure that all the arguments to the `~` operator are unique" (model invariant M4) | `add_edge!(model, variable, factor, data)`, `src/model/model.jl` | `test/graph_construction_tests.jl`, "Node arguments must be unique" |
| Positional and keyword arguments together, for a node that must be created | "MixedArguments not supported for `f` ..." | `make_node!(::True, ..., rhs_interfaces::MixedArguments)` | `test/graph_construction_tests.jl`, "Mixed positional and keyword arguments in the comma form `f(a, b = c)`" |
| A deterministic node with no labels and a named left side, for example `θ ~ Matrix([1.0 0.0; 0.0 1.0])` | "`f` cannot be used as a factor node ..." | `make_node!(::False, ::Atomic, ::Deterministic, ...)` | `test/graph_construction_tests.jl`, "Model creation should throw if a `~` using with a constant on RHS" |
| An empty slot of a sparse vector or tensor variable, for example `x[2]` after `x[1]` and `x[3]` | `UndefRefError`, as in 4.9 | `ResizableArray` `getindex`, during step 4 of factor creation | `test/model/model_construction_tests.jl`, "Using an empty slot of a sparse vector variable throws" and "A failed statement with an empty slot adds no factor" |
| An index of a data label that is not in its collection | "The index ... is not compatible with the underlying collection ..." | `check_external_collection_compatibility` | `test/graph_construction_tests.jl`, "Simple model with lazy data creation with attached data but out of bounds" |
| An index into a single variable | "Indexing a single node label `x` with an index ... is not allowed." | `checked_getindex` | `test/graph_construction_tests.jl`, "Simple model but wrong indexing into a single random variable" |
| A name used with a different kind (individual, vector, tensor) | An error from `throw_if_*_variable` | `get_or_create!` | `test/model/model_operations_tests.jl`, "get_or_create!" |
| A wrong number of interfaces | "Node `f` needs to be defined with one unspecified interface" or "... is defined with too few interfaces" | `prepare_interfaces` | `test/model/model_operations_tests.jl`, "make_node!(::Atomic)" (the first message only) |
| A wrong number of outputs of a multi-output call | "Node `m` cannot be called with ... output(s) ..." | the fallback `make_node!(::Composite, ..., ::StaticInt{N})` | `test/multi_and_zero_output_tests.jl`, "Multi-output submodel: wrong number of LHS variables" |
| A comparison of a variable with a value (`x == 1`) | "Comparing Factor Graph variable ... with a value" | `==` of `VariableRef` | `test/graph_construction_tests.jl`, "Comparing variables throws warning" |

## Invariants

| ID | Invariant | Test |
|---|---|---|
| MC1 | **Shape from the first use.** The first use of a name fixes its kind: individual, vector, or tensor. A later use with another kind throws an error. | `test/model/model_operations_tests.jl`, "get_or_create!" |
| MC2 | **Edge sequence.** The edges of an atomic factor node are added in the sequence of `get_interfaces` (storage invariant S4). The elements of a collection on one interface get the indices 1, 2, ... in sequence. | `test/model/model_operations_tests.jl`, "make_node!(::Atomic)" (`variable_neighbors` equals `[out, μ, σ]`) |
| MC3 | **Interfaces before the factor.** `make_node!` resolves all interfaces before it creates the factor node. If the resolution throws (for example `UndefRefError` or `BoundsError`), the statement adds no factor node and no edge. Variables that were created before the error stay in the model (for example the left side, which the generated code creates first for an atomic node). A duplicate edge (M4) is found after the factor node exists. Then the factor node and its earlier edges stay. | `test/model/model_construction_tests.jl`, "A failed statement with an empty slot adds no factor" |
| MC4 | **Hooks before the context.** For a new variable or factor node, the hooks run before the label is in the context (`plugins.md`). | `test/plugins_collection_tests.jl`, "hooks run in the sequence of the collection, after the storage adds the element" (it checks the storage side only) |
| MC5 | **Folding.** A deterministic node folds as in the table above. It makes no factor node when all linked variables are constants or data. | `test/graph_construction_tests.jl`, "data/const variables should automatically fold when used with anonymous variable and deterministic relationship" and "Anonymous variables should not be created from arithmetical operations on pure constants" |
| MC6 | **Constants per use.** Each constant value on the right side becomes a new constant variable node. Two constant variables never share a context key. | `test/graph_construction_tests.jl`, "Multiple anonymous variables in one context should not collapse to a single key" |
| MC7 | **Submodels make contexts, not factors.** A composite call makes one child context and no factor node. The proxies of the child are the `ProxyLabel` arguments of the call. | `test/graph_construction_tests.jl`, "Nested model structure"; `test/model/model_operations_tests.jl`, "make_node!(::Composite)" |
| MC8 | **Lazy references.** A `VariableRef` creates its variables in its own context, with the shape of the first use. | `test/model/graph/indexing_refs_tests.jl`, "`VariableRef` in combination with `ProxyLabel` should create variables in the model" |
| MC9 | **Local names.** Each run of `local x ~ ...` or `local x .~ ...` creates new variables, and does not change another `x`. | `test/graph_construction_tests.jl`, "A `local x ~ ...` statement creates a new variable each time" and "A `local x .~ ...` statement creates new variables each time"; `test/nested_arguments_tests.jl`, "`local x ~ ...` never merges with another variable" |
| MC10 | **Distinct priors.** Two equal distribution objects on the right side make two factor nodes (factor key, `context.md`). | `test/graph_construction_tests.jl`, "Equal distribution objects as priors make distinct nodes" |

## Scenarios

These scenarios show the calls for typical statements. Section 6 (`06-runtime.md`) gives the stages around them.
The models use `Distributions`, so `Normal` is `Atomic` and `Stochastic`, with the interfaces `(:out, :μ, :σ)` (`ext/GraphPPLDistributionsExt.jl`).

### One `~` statement with an atomic stochastic node: `x ~ Normal(μ, 1.0)`

1. The generated code calls `make_variable_ref(Normal, model, context, VariableNodeCreationOptions(), :x, (nothing,))`, if `x` is not defined yet. `Normal` is atomic, so `get_or_create!` creates the variable `x` now: `add_variable!` (storage, `on_variable!`), then `set_variable!`.
2. The generated code calls `make_node!(model, context, FactorNodeCreationOptions((; created_by = ...)), Normal, proxy_label(:x, x, nothing, True()), (proxy_label(:μ, μ, nothing, False()), 1.0))`.
3. `get_node_type` gives `Atomic()`. `get_node_behaviour` gives `Stochastic()`. The node must be created.
4. `get_default_parametrization` maps `(μ, 1.0)` to `(μ = μ, σ = 1.0)`.
5. `prepare_interfaces` adds `out = x`. `sort_interfaces` gives `(out, μ, σ)`.
6. `materialize_interfaces`: `x` and `μ` unroll to their labels. `1.0` becomes a new constant variable (`:constvar`).
7. `add_atomic_factor_node!`: the storage adds the factor node, `on_factor!` runs, the context adds `FactorID(Normal, k)`.
8. Three edges, in the sequence `out`, `μ`, `σ`. For each edge, `on_edge!` runs.

Test: `test/graph_construction_tests.jl`, "Simple model 1".

### A deterministic node and folding: `x ~ Normal(f(1.0), 1.0)`

1. The macro converts `f(1.0)` to `let anon = create_anonymous_variable!(model, context); anon ~ f(1.0) where { anonymous = true, created_by = ... } end`.
2. `make_node!` for `f`: with `DefaultStrategy`, a function is `Atomic()` and `Deterministic()`.
3. `contains_node_label((1.0,))` is `False()`, and the left side is an `AnonymousVariable`. Thus `make_node!` returns `(nothing, f(1.0))`. No node is created.
4. The `let` block gives the value `f(1.0)`. The statement for `Normal` gets it as a number, and step 6 of the first scenario makes a constant variable for it.

If an argument of `f` is a label, `materialize_anonymous_variable!` decides with the table "Anonymous variables and folding".
Tests: `test/graph_construction_tests.jl`, "Anonymous variables should not be created from arithmetical operations on pure constants" and "data/const variables should automatically fold ...".

### A submodel call with a `VariableRef` that becomes a vector in the submodel: `y ~ submodel(x = x)`

```julia
@model function submodel(y, x)
    for i in 1:3
        y[i] ~ Normal(x, 1)
    end
end
```

1. The generated code calls `make_variable_ref(submodel, ...)` for `y`. `submodel` is composite and the index is `(nothing,)`, so the reference is lazy. No variable exists yet.
2. `make_node!(model, context, options, submodel, proxy_label(:y, y, nothing, True()), (x = proxy_label(:x, x, nothing, False()),))`.
3. The `make_node!` method of `submodel` (from the macro) calls `prepare_interfaces`: `(y = <proxy of y>, x = <proxy of x>)`.
4. `create_child_context`: the child gets the proxies `y` and `x`.
5. `add_terminated_submodel!` runs the body in the child. `y` is the proxy from the interfaces.
6. `y[i] ~ Normal(x, 1)`: the left side is `proxy_label(:y, y, (i,), True())`. `unroll` goes along the chain to the `VariableRef`, with the lifted index `(i,)`, and calls `get_or_create!(model, parent context, ref, (i,))`.
   Thus, `y` becomes a vector variable in the parent context, with the elements 1, 2, 3.
7. `set_return_value!(child, value)`. The parent gets `(child, lhs)`.

Tests: `test/model/graph/indexing_refs_tests.jl`, "`VariableRef` in combination with `ProxyLabel` should create variables in the model"; `test/graph_construction_tests.jl`, "Nested model structure".

### A broadcast statement: `y .~ Normal(x, 1.0)`

1. The generated code makes the tuple of the arguments: `combinable = (x, 1.0)`.
2. If `y` is not defined, `make_variable_ref(Normal, model, context, options, :y, __combine_axes(combinable...))`. The index is the broadcast axes, for example `(Base.OneTo(n),)`. `get_or_create!` with a range creates `y[1]` to `y[n]`.
3. `broadcast(y, combinable...) do ilhs, args... make_node!(model, context, options, Normal, ilhs, <args>) end`. Each element gives one `make_node!` call, as in the first scenario.
4. `__check_vectorized_input` gives the left sides of the results. If the left side is one variable and the inputs are scalars, it throws "Cannot broadcast scalar inputs over an unspecified or one-dimensional return array".

If `y` is a data label with a collection, `Base.broadcastable(ref)` creates all elements first.
Tests: `test/graph_construction_tests.jl`, "Broadcasting in the model", "Broadcasting with datalabels", "Ambiguous broadcasting should give a descriptive error", "Broadcasting with mixed positional and keyword arguments".

### A data label with an external collection

```julia
model = create_model(m()) do model, ctx
    y = data_label(model, ctx, VariableNodeCreationOptions(kind = :data), :y, [1.0, 2.0, 3.0])
    return (; y = y)
end
```

1. `data_label` checks that `kind` is `:data`. It returns `proxy_label(:y, VariableRef(model, ctx, options, :y, (nothing,), collection), nothing, True())`. No variable node exists yet.
2. `create_model` passes `y` to the model as an interface. In the body, `y` is the proxy.
3. `y[i] ~ Normal(θ, 1)`: the left side is `proxy_label(:y, y, (i,), True())`. `unroll` reaches the `VariableRef` with the index `(i,)`. `check_external_collection_compatibility` checks `i` against the collection. Then `get_or_create!` creates the data variable `y[i]` with the options of the data label. `on_variable!` gets these options (for example `factorized`).
4. An index out of the collection throws an error. `length(y)`, `eachindex(y)`, and iteration use the collection.

Tests: `test/graph_construction_tests.jl`, "Simple model with lazy data creation with attached data", "... but out of bounds", "data_label should support empty indices if array is passed".

### A multi-output submodel call: `(a, b) ~ submodel(x = x)`

1. The generated code calls `make_variable_ref` for `a` and for `b`. The references are lazy, because `submodel` is composite.
2. `make_node!(model, context, options, submodel, (proxy_label(:a, a, nothing, True()), proxy_label(:b, b, nothing, True())), (x = ...,))`.
3. The method for a composite node with a `Tuple` left side counts `length(rhs) + length(lhs)` interfaces and calls the `make_node!` method of `submodel` for that number.
4. `prepare_interfaces` puts `a` and `b` under the interfaces that the right side does not give, in the sequence of the signature of `submodel`.
5. The child context, the body, and the return value, as for a single-output call.

The named form `(o1 = a, o2 = b) ~ submodel(x = x)` merges the left side and the right side by name. An interface name on both sides, or a name that is not an interface, throws an error.
Tests: `test/multi_and_zero_output_tests.jl`.
