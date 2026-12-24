# DSL

- Entry points: `GraphPPL.@model` (`src/GraphPPL.jl`), `model_macro_interior(strategy_type, model_specification)` (`src/dsl/model_macro.jl`)
- Passes and walks: `src/dsl/model_macro.jl`, `src/dsl/macro_utils.jl`
- The default passes: `model_macro_interior_pipelines(::DefaultStrategy)`, `src/strategies/default.jl`
- Other macros: `@constraints` (`src/plugins/variational_constraints/variational_constraints_macro.jl`) and `@meta` (`src/plugins/meta/meta_macro.jl`). They belong to their plugins. This contract covers `@model`.
- Decisions: 0005, 0009, 0012
- Uses: [`model-construction.md`](model-construction.md), [`strategy.md`](strategy.md), [`model.md`](model.md) (the generator)
- Tests: `test/model_macro_tests.jl` (one test item for each pass), `test/multi_and_zero_output_tests.jl` (the multi-output passes). The table of invariants names the test for each ID.

## Responsibility

The DSL converts a model specification (a Julia function with `~`, `:=`, and `.~` statements) into Julia code.
The generated code calls the model-construction API. It does not write to the storage or the context directly.

A downstream package defines its own `@model` macro with its own strategy type:

```julia
macro model(model_specification)
    return esc(GraphPPL.model_macro_interior(MyStrategy, model_specification))
end
```

`GraphPPL.@model` does the same with `DefaultStrategy`.

## `model_macro_interior`

`model_macro_interior(strategy_type, model_specification)` does these steps:

1. Match a full function definition `function name(args...) ... end`. Otherwise throw "Model specification language requires full function definition".
2. If the signature has keyword arguments, throw an error. The interfaces are the positional arguments. The caller gives them by name.
3. Make the methods for the strategy (`get_boilerplate_functions`): `get_interfaces`, `get_node_type` (`Composite()`), `get_node_behaviour` (`Stochastic()`), `get_aliases`, and `default_strategy(::typeof(name)) = instantiate(strategy_type)`. A type annotation on an argument gives a warning.
4. Convert the body:
   - add the option `__statement__ = StatementInfo(...)` to each statement (`annotate_statements`, `src/core/statement.jl`);
   - get the passes, `model_macro_interior_pipelines(instantiate(strategy_type))`, and apply them in sequence (`apply_pipeline_collection`);
   - give the generated code the line numbers of the statement in the file of the user (`keep_lines_of`).
5. Make the methods of the model function (`get_make_node_function`):
   - three `make_node!(::Composite, model, parent_context, options, ::typeof(name), lhs, rhs::NamedTuple, ::StaticInt{N})` methods, for a single left side, a `Tuple` left side, and a `NamedTuple` left side;
   - `add_terminated_submodel!(model, context, options, ::typeof(name), interfaces, ::StaticInt{N})`, which reads each interface from `__interfaces__` and runs the converted body;
   - a fallback `add_terminated_submodel!` for another number of interfaces, which throws an error;
   - `name(; kwargs...)`, which returns `ModelGenerator(name, kwargs)` with the source code (`with_source`);
   - `name(args...; kwargs...)`, which throws an error: positional arguments are not supported.

The strategy instance is made at macro expansion time. `instantiate(strategy_type)` must work then.

## The passes

A pass is a function from an expression to an expression.
`apply_pipeline(e, pass)` walks the body with `what_walk(pass)` and applies `pass` to each `Expr` node (`__guard_f` skips other nodes).
The default walk is `MacroTools.postwalk`.

The passes of `DefaultStrategy`, in sequence:

| # | Pass | What it does | `what_walk` |
|---|---|---|---|
| 1 | `check_reserved_variable_names_model` | Throws an error if the body uses a reserved name. | `postwalk` |
| 2 | `save_expression_in_tilde` | Adds `created_by = () -> :(statement)` to the `where { ... }` options of each `~`, `.~`, and `:=` statement, also with `local`. Each of these statements then has a `where` block. | `walk_until_occurrence` of the six statement forms, so that a `local` statement is not changed two times |
| 3 | `convert_deterministic_statement` | `x := f(a) where {...}` becomes `x ~ f(a) where {..., is_deterministic = true}`. | `walk_until_occurrence(:(lhs_ := rhs_ where {options__}))`, so that the `created_by` expression does not change |
| 4 | `convert_local_statement` | `local x ~ ...` becomes `local x = add_local_variable_node!(__model__, __context__, :x)` and `x ~ ...`. `local x .~ ...` becomes `x .~ ...` with the option `is_local = true`, because only pass 9 knows the number of variables. `local x[i] .~ ...` is an error. | `postwalk` |
| 5 | `convert_to_kwargs_expression` | A call with only keyword arguments gets the `f(; ...)` form. A call with positional and keyword arguments (`f(a, b = c)`) gets the `f(a; b = c)` form. | `not_created_by` |
| 6 | `add_get_or_create_expression` | Before each `~` statement, adds `x = if !@isdefined(x) make_variable_ref(f, __model__, __context__, VariableNodeCreationOptions(), :x, index) else x end` for each variable on the left side. | `not_created_by` |
| 7 | `convert_anonymous_variables` | A call in an argument (not in an index, not in `new(...)`) becomes `let anon = create_anonymous_variable!(__model__, __context__); anon ~ f(args) where { anonymous = true, created_by = ... } end`. A broadcast call `f.(args)` gives `.~`. | `walk_until_occurrence` of `~` and `.~` with options; the arguments use `not_enter_indexed_walk` |
| 8 | `replace_begin_end` | `begin` and `end` in an index become `FunctionalIndex{:begin}(firstindex)` and `FunctionalIndex{:end}(lastindex)`. | `postwalk` |
| 9 | `convert_tilde_expression` | Each `~` statement becomes a `make_node!` call with proxy labels (`proxy_args`). Each `.~` statement becomes a `broadcast` over `make_node!` calls. With `is_local = true`, it first creates new variables with `add_local_variable_nodes!`, and it removes the option. | `not_created_by` |

The walks (`src/dsl/macro_utils.jl`):

| Walk | Behavior |
|---|---|
| `postwalk` | The default of `what_walk`. Applies the pass to each node, from the leaves up. |
| `walk_until_occurrence(patterns)` | Does not go into a node that matches one of the patterns. Thus, the pass changes each statement one time, and does not change the `created_by` copy of the statement. |
| `guarded_walk(guard)` | Does not go into a node for which `guard` is true. |
| `not_created_by` | A `guarded_walk` that does not go into a `created_by = ...` option. |
| `not_enter_indexed_walk` | A `guarded_walk` that does not go into an index (`x[...]`) or a `new(...)` call. |
| `conditional_walk(condition)`, `is_inside_indexing` | Applies the pass only inside a node for which `condition` is true. The `@constraints` macro uses it. |

A strategy can return other passes, in another sequence. The passes of `DefaultStrategy` expect each other's output. For example, pass 7 reads the `created_by` option of pass 2, and pass 9 expects the `where` block of pass 2.

## Reserved names

The body must not use these names (`check_reserved_variable_names_model`, `src/dsl/model_macro.jl`).
The generated code uses them for its own variables:

`__parent_options__`, `__debug__`, `__model__`, `__context__`, `__parent_context__`, `__lhs_interface__`, `__rhs_interfaces__`, `__interfaces__`, `__n_interfaces__`, `__options__`, `__returnval__`, `__fform__`.

## `created_by`

`save_expression_in_tilde` writes the statement, after `prettify`, as a closure `() -> :(statement)` in the option `created_by`.
The closure is in the `FactorNodeCreationOptions` of each node of the statement, also of its anonymous variables.

- `NodeCreatedByPlugin` reads the option in `on_factor!` and writes `CreatedBy(created_by)` to the factor extra `created_by`. `show` of `CreatedBy` calls the closure and prints the expression (`src/plugins/node_created_by.jl`).
- `add_terminated_submodel!(model, context, fform, interfaces)` gives the top-level model the option `created_by = () -> :(fform)`.
- The passes 3, 5, 6, 7, and 9 do not go into the `created_by` option (see the walks). Thus the option keeps the statement as the user wrote it.
- `convert_anonymous_variables` uses the `created_by` of the statement for the nested `~` statements (`get_created_by`). It throws "Contains no `created_by` option." if the option is missing.

## Runtime functions that the generated code calls

Dependency rule 6 (`README.md`): generated code calls only the functions in this list.
A change to one of these functions is a change of this contract.

| Function or type | Generated by | Contract |
|---|---|---|
| `make_node!(model, context, options, fform, lhs, rhs)` | pass 9 | `model-construction.md` |
| `make_variable_ref(fform, model, context, options, name, index)` | passes 6 and 9 (`.~`) | `model-construction.md` |
| `add_local_variable_node!(model, context, name)`, `add_local_variable_nodes!(model, context, name, axes)` | pass 4, pass 9 (`.~`) | `model-construction.md` |
| `create_anonymous_variable!(model, context)` | pass 7 | `model-construction.md` |
| `proxy_label(name, object, index, maycreate)`, `Splat`, `True()`, `False()` | pass 9 | `model-construction.md` |
| `MixedArguments(args, kwargs)` | pass 9 | `model-construction.md` |
| `FactorNodeCreationOptions(namedtuple)`, `VariableNodeCreationOptions()` | passes 6 and 9 | `plugins.md` |
| `FunctionalIndex{:begin}(firstindex)`, `FunctionalIndex{:end}(lastindex)` | pass 8 | `model-construction.md` |
| `__combine_axes(args...)`, `__check_vectorized_input(results)` | pass 9 (`.~`) | `model-construction.md` |
| `prepare_interfaces(model, fform, lhs, rhs)`, `create_child_context(parent, fform, options, interfaces)`, `add_terminated_submodel!(...)`, `set_return_value!(context, value)` | the `make_node!` methods of step 5 | `model-construction.md`, `context.md` |
| `throw_arguments_error(name, expected, given)` | `add_terminated_submodel!` of step 5, if an interface is missing or the number of interfaces is wrong | Throws the error of invariant D7. |
| `throw_submodel_arguments_error(name, expected, given)` | the `make_node!` methods of step 5, if a submodel call has other arguments | The same, with the name of the submodel (decision 0017) |
| `ModelGenerator(fform, kwargs)`, `with_source(generator, source)` | the model function of step 5 | `model.md` |
| Methods of `get_interfaces`, `get_node_type`, `get_node_behaviour`, `get_aliases`, `default_strategy`; the types `StaticInterfaces`, `StaticInt`, `Composite`, `Stochastic`, `Model`, `Context`, `VariableNodeLabel`, `ProxyLabel`, `VariableRef` | step 3 and step 5 (method definitions and type annotations) | `strategy.md` |

The generated code also uses Base functions (`broadcast`, `haskey`, `error`, `@isdefined`).
The functions that run at macro expansion time (for example `proxy_args`, `options_vector_to_named_tuple`, `get_boilerplate_functions`, `instantiate`, `model_macro_interior_pipelines`) are not in the generated code.

## Invariants

| ID | Invariant | Test |
|---|---|---|
| D1 | **Only listed calls.** The generated code calls only the runtime functions of the list above, with the `GraphPPL.` prefix. | Review. `test/model_macro_tests.jl`, "convert_tilde_expression", "add_get_or_create_expression", and "convert_local_statement" compare the generated code of each pass. No test checks the complete list. |
| D2 | **Reserved names.** A body that uses a reserved name throws an error at macro expansion. | `test/model_macro_tests.jl`, "check_reserved_variable_names_model" |
| D3 | **One `created_by` for each statement.** After pass 2, each `~`, `.~`, and `:=` statement has exactly one `created_by` option, which holds the original statement. | `test/model_macro_tests.jl`, "save_expression_in_tilde" |
| D4 | **Passes in sequence.** `model_macro_interior` applies the passes in the sequence that `model_macro_interior_pipelines` returns. | `test/model_macro_tests.jl`, "apply_pipeline" (one pass and its walk). No test checks the sequence of a collection. |
| D5 | **Keyword interfaces.** A model function takes its interfaces as keyword arguments at the call. A positional argument at the call, or a keyword argument in the signature, throws an error. | `test/model_macro_tests.jl`, "`@model` should reject keyword arguments in the model signature", "ModelGenerator based constructor is being created" |
| D6 | **Default strategy.** `default_strategy(model function)` returns `instantiate(strategy_type)` of the macro. | `test/model_macro_tests.jl`, "`default_strategy` should be set from the `model_macro_interior`" |
| D7 | **Wrong number of interfaces.** A call of a model function with another number of interfaces throws an error that names the model. | `test/model_macro_tests.jl`, "error message for other number of interfaces" |
