# [Customizing the behaviour of the `@model` with a custom strategy](@id custom-strategy)

`GraphPPL` needs answers to questions such as these when it creates a model:

- Is `x ~ SomeType(y, z)` a stochastic or deterministic relationship? For example `SomeType` can be a `Gaussian`, in which case the answer
is clear, but what if `SomeType` is a `Matrix`? Or what if a user specified `const Matrix = Gaussian`?
- Should `x ~ Normal(a, b)` be interpreted as `x ~ Normal(mean = a, variance = b)` or `Normal(mean = a, standard_deviation = b)`?
- Should `x_next ~ HierarchicalGaussianFilter(x_prev, tau)` create an `Atomic` or a `Composite` node for `HierarchicalGaussianFilter`?
- Should `x := x1 + x2 + x3 + x4` be replaced with `x := sum(x1, x2, x3, x4)` or `x := sum(sum(sum(x1, x2), x3), x4)`. Or left untouched?
- What extra syntax transformations are allowed? For example should `not_x ~ ¬x` be interpreted as a boolean random variable `x` with the `¬` as a stochastic node
or as a function call?

The syntax alone does not answer these questions. A _strategy_ answers them when the model is created.

## Default strategy

For interactive purposes (plotting or testing) `GraphPPL` implements a `DefaultStrategy`, which properly handles objects from `Distributions.jl`.
The `@model` macro by itself is not exported by default. To use it, call:

```@example import-model-macro
import GraphPPL: @model
```

```@docs
GraphPPL.DefaultStrategy
```

## Recommended way of using `GraphPPL` from a strategy-specific inference package

An inference package should implement its own strategy structure, a subtype of [`GraphPPL.AbstractStrategy`](@ref), together with its own `@model` macro (or a different name).
This macro calls [`GraphPPL.model_macro_interior`](@ref)`(StrategyType, spec)` with the strategy type (see the pattern at the end of this page).

A strategy must implement these functions:

- [`GraphPPL.model_macro_interior_pipelines`](@ref)
- [`GraphPPL.get_node_behaviour`](@ref) (returns a [`GraphPPL.NodeBehaviour`](@ref))
- [`GraphPPL.get_node_type`](@ref) (returns a [`GraphPPL.NodeType`](@ref))
- [`GraphPPL.get_aliases`](@ref)
- [`GraphPPL.get_interfaces`](@ref)
- [`GraphPPL.get_factor_alias`](@ref)
- [`GraphPPL.get_interface_aliases`](@ref)
- [`GraphPPL.get_default_parametrization`](@ref)
- [`GraphPPL.instantiate`](@ref)

If one of the `get_*` functions or `instantiate` is missing, the call throws [`GraphPPL.GraphPPLInterfaceNotImplemented`](@ref).

Two functions are optional. [`GraphPPL.get_pretty_name`](@ref)`(strategy, fform)` gives the name of a factor node in the visualization.
The default calls `get_pretty_name(fform)`, which gives `string(fform)`. Extend `get_pretty_name(fform)` to change the name for one type.

[`GraphPPL.warnings_enabled`](@ref)`(strategy)` is also optional: it tells whether GraphPPL emits optional warnings during model construction. The default is `true`.

```@docs
GraphPPL.AbstractStrategy
GraphPPL.model_macro_interior_pipelines
GraphPPL.get_node_behaviour
GraphPPL.NodeBehaviour
GraphPPL.get_node_type
GraphPPL.NodeType
GraphPPL.get_aliases
GraphPPL.get_interfaces
GraphPPL.get_factor_alias
GraphPPL.get_interface_aliases
GraphPPL.get_default_parametrization
GraphPPL.get_pretty_name
GraphPPL.warnings_enabled
GraphPPL.instantiate
```

!!! note
    The `GraphPPL.model_macro_interior` automatically creates a method for `GraphPPL.default_strategy`.

```@docs
GraphPPL.default_strategy
GraphPPL.with_strategy
```

For inference packages, we recommend to implement the `@model` macro using the following pattern:

```@docs
GraphPPL.@model
GraphPPL.model_macro_interior
```
