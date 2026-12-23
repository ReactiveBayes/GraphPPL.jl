# Strategy

- Abstract type: `AbstractStrategy`, in `src/interfaces/nodestrategy_interface.jl`
- Default implementation: `DefaultStrategy`, in `src/strategies/default.jl`. The Distributions extension (`ext/GraphPPLDistributionsExt.jl`) adds methods for `Distributions.Distribution` types.
- Other implementations: RxInfer (`ReactiveMPGraphPPLBackend`, see `migration-rxinfer.md`, sections 20 and 21)
- Conformance test: `test_strategy_conformance(strategy)` in `test/strategies/strategy_conformance.jl`. Test code is only in `test/`. There is no test function in the package.
- If a strategy does not implement a required function, the call throws `GraphPPLInterfaceNotImplemented`.
- Decisions: 0003, 0009, 0012
- Used by: [`model-construction.md`](model-construction.md) (through the forwarding methods on `Model`, `src/model/model.jl`), [`dsl.md`](dsl.md), the filter predicates (`src/operations/model_filtering.jl`), the model view (`src/visualization/`)

## Responsibility

A strategy tells GraphPPL how to interpret each functional form:

- the node type: `Atomic` (one factor node) or `Composite` (a submodel);
- the node behavior: `Stochastic` or `Deterministic` (this controls folding, see `model-construction.md`);
- the names and the sequence of the interfaces;
- the aliases of functional forms and of interface names;
- the default parametrization of positional arguments;
- the sequence of passes of the `@model` macro.

A strategy does not choose the graph storage (dependency rule 4, decision 0003).
A strategy does not create nodes. The model-construction layer calls the strategy and creates the nodes.

A strategy must be a subtype of `AbstractStrategy`.
The type bounds of `Model{S, T <: AbstractStrategy, ...}` and `ModelGenerator{..., T <: AbstractStrategy, ...}` require it.

## Required functions

In the table, `s` is a strategy instance, and `fform` is a functional form.
`Model` forwards each function: `get_node_type(model, fform)` calls `get_node_type(get_strategy(model), fform)` (`src/model/model.jl`).

| Function | Returns | Called by | Description |
|---|---|---|---|
| `get_node_type(s, fform)` | `Atomic()` or `Composite()` | `make_node!`, `make_variable_ref` | The node type. `make_node!` dispatches on the result. |
| `get_node_behaviour(s, fform)` | `Stochastic()` or `Deterministic()` | `make_node!` (atomic nodes), `materialize_anonymous_variable!` | The node behavior. `make_node!` always makes a node for `Stochastic`. For `Deterministic`, it can fold. |
| `get_interfaces(s, fform, ninterfaces)` | `StaticInterfaces{I}` | `prepare_interfaces`, `missing_interfaces`, `sort_interfaces` | All interface names of `fform` for `ninterfaces` interfaces (an `Integer` or a `StaticInt`). The sequence of `I` is the sequence of the edges (storage invariant S4). |
| `get_interface_aliases(s, fform)` | `StaticInterfaceAliases{A}` | `make_node!` (atomic nodes) | Pairs `alias => name`. `make_node!` replaces each alias in the keyword arguments by its name. |
| `get_factor_alias(s, fform, interfaces::StaticInterfaces)` | a functional form | `make_node!` (atomic nodes) | The functional form that the factor node gets, for the given interface names. Return `fform` for no alias. |
| `get_aliases(s, fform)` | a collection of functional forms | `as_node(fform)` (`FactorNodePredicate`, `src/operations/model_filtering.jl`) | The functional forms that `as_node(fform)` matches. `DefaultStrategy` and the `@model` macro return `(fform,)`. |
| `get_default_parametrization(s, nodetype, fform, rhs::Tuple)` | `NamedTuple` | `make_node!`, when a node that must be created has positional arguments | Maps the positional arguments to interface names. `DefaultStrategy` gives `(in = rhs,)` for an atomic node, and an error for a composite node. |
| `instantiate(::Type{S})` | an instance of `S` | `model_macro_interior` | The default instance of the strategy type. The `@model` macro puts it in the method `default_strategy(model function)`. |
| `model_macro_interior_pipelines(s)` | a collection of functions | `model_macro_interior` (`src/dsl/model_macro.jl`) | The passes of the `@model` macro, in sequence. See [`dsl.md`](dsl.md). |

Each required function has a fallback method on `AbstractStrategy` that throws `GraphPPLInterfaceNotImplemented(function, typeof(s), AbstractStrategy)`.
The fallback of `model_macro_interior_pipelines` is in `src/dsl/model_macro.jl`. The other fallbacks are in `src/interfaces/nodestrategy_interface.jl`.

## Optional functions

| Function | Default | Description |
|---|---|---|
| `get_pretty_name(s, fform)` | `get_pretty_name(fform)`, which returns `string(fform)` | The name of a factor node in a drawing. The model view calls `get_pretty_name(model, fform)` and removes the module prefix. A package can also add a method of the one-argument `get_pretty_name(fform)` for its own type, for all strategies. |
| `warnings_enabled(s)` | `true` | Whether GraphPPL emits optional warnings during model construction (4.10). `Model` forwards it. |

## Methods that the `@model` macro adds

For each model function `m`, the `@model` macro adds these methods for the strategy type that it was given (`get_boilerplate_functions`, `src/dsl/model_macro.jl`):

- `get_node_type(::S, ::typeof(m)) = Composite()`
- `get_node_behaviour(::S, ::typeof(m)) = Stochastic()`
- `get_interfaces(::S, ::typeof(m), ::StaticInt{N})`: the arguments of `m`, in the sequence of the signature. For another number of interfaces, an error.
- `get_aliases(::S, ::typeof(m)) = (m,)`
- `default_strategy(::typeof(m)) = instantiate(S)`

Thus, a strategy does not have to know the model functions.

## Invariants

The conformance test has one test set for each ID.
A package with its own strategy runs the test in its own test suite:

```julia
using GraphPPL, Test
include(joinpath(pkgdir(GraphPPL), "test", "strategies", "strategy_conformance.jl"))
@testset "MyStrategy conformance" begin
    test_strategy_conformance(MyStrategy())
end
```

The conformance test for the graph storage works in the same way: `include(joinpath(pkgdir(GraphPPL), "test", "storage", "graph_storage_conformance.jl"))`, then `test_graph_storage_conformance(StorageType)` (`graph-storage.md`).

| ID | Invariant |
|---|---|
| ST1 | **Subtype.** The strategy is a subtype of `AbstractStrategy`. |
| ST2 | **Complete.** Each required function has a method for the strategy. No call throws `GraphPPLInterfaceNotImplemented`. |
| ST3 | **Instance.** `instantiate(typeof(s))` returns an instance of `typeof(s)`. |
| ST4 | **Traits.** `get_node_type` returns `Atomic()` or `Composite()`. `get_node_behaviour` returns `Stochastic()` or `Deterministic()`. |
| ST5 | **Static interfaces.** `get_interfaces` returns a `StaticInterfaces`. `get_interface_aliases` returns a `StaticInterfaceAliases`. |
| ST6 | **Parametrization agrees with the interfaces.** For an atomic node, the keys of `get_default_parametrization(s, Atomic(), fform, rhs)` are interface names of `get_interfaces(s, fform, length(rhs) + 1)`. |
| ST7 | **Aliases include the form.** `fform in get_aliases(s, fform)`. Otherwise `as_node(fform)` does not find the nodes of `fform`. |
| ST8 | **Passes.** `model_macro_interior_pipelines(s)` returns a collection of functions. Each function takes an `Expr` and returns an expression. |
| ST9 | **Pretty name.** `get_pretty_name(s, fform)` returns a `String`. |
| ST10 | **Type stability.** For a constant `fform`, `get_node_type` and `get_node_behaviour` are inferred to a concrete type. `make_node!` dispatches on these results (`08-patterns.md`, "Dispatch on traits from the strategy"). |

`test/strategies/default_tests.jl` also checks `DefaultStrategy` ("default strategy: get_node_behaviour", "default strategy: get_node_type", "DefaultStrategy for submodels"), and that a strategy with no methods throws `GraphPPLInterfaceNotImplemented` for each required function and not for `get_pretty_name` ("A strategy without methods throws GraphPPLInterfaceNotImplemented").

## 4.9 names

See `migration-rxinfer.md`, sections 20 and 21. In 4.9, a backend could be any type, and the functions had no `get_` prefix (`NodeType`, `NodeBehaviour`, `interfaces`, `aliases`, ...). `prettyname(fform)` is now `get_pretty_name`.
