# 8. Crosscutting concepts and patterns

This section lists the patterns that GraphPPL uses in more than one layer.
Each pattern has a reason. Do not add a pattern without a reason.

## Dispatch on traits from the strategy

The strategy gives traits for each functional form: `Atomic` or `Composite`, and `Stochastic` or `Deterministic`.
`make_node!` dispatches on these traits. It does not use `if` statements on them.
Reason: the compiler selects the method at compile time. A new strategy can change the behavior of a node without a change to GraphPPL.

## Compile-time values

GraphPPL uses `Static.True`, `Static.False`, and `StaticInt` from Static.jl for values that the compiler must know.
For example, the decision to create a node (`materialize`) is a `True` or a `False`, and the number of interfaces is a `StaticInt`.
Reason: dispatch on these values is type stable (principle 1).

## Interfaces in the type domain

`StaticInterfaces{(:out, :μ, :σ)}` keeps the names of the interfaces of a node in its type.
The functions that sort, alias, and complete the interfaces work on these types.
Reason: the compiler knows the `NamedTuple` type of the interfaces. Thus, the edges are created with no dynamic dispatch.

## Lazy references

`VariableRef` and `ProxyLabel` refer to variables that maybe do not exist yet.
GraphPPL creates the variable nodes at the first use. `unroll` resolves a reference to its node.
Reason: a model can pass a variable to a submodel before the shape of the variable is known.

## Expression pipeline

The `@model` macro applies a sequence of passes to the body of the function. Each pass is a function from an expression to an expression.
`what_walk(pass)` tells how a pass walks the expression tree.
Reason: each pass is small and has its own test. A strategy can change the sequence of passes (`model_macro_interior_pipelines`).

## Typed keys and the schema

A key for the extras has a name and a type, for example `NodeDataExtraKey{:init_msg, Any}`. 5.0 keeps the name `NodeDataExtraKey` of 4.9.
The plugins declare their keys. `create_model` makes one schema for each element.
Reason: each read from the extras returns the declared type, with no hash lookup (decision 0004).

## Abstract types with fallback methods

Each interface is an abstract type. Each required function of the interface has a fallback method that gives `GraphPPLInterfaceNotImplemented`.
Reason: a missing method gives a clear error that tells the function and the interface.
Two kinds of functions are optional, and their fallback does not throw:
- The plugin hooks (`on_variable!`, `on_factor!`, `on_edge!`, `on_model!`). The fallback does nothing. A plugin implements only the hooks that it needs.
- `get_pretty_name(strategy, fform)` of a strategy. The fallback calls `get_pretty_name(fform)`, which returns `string(fform)`.
The fallback methods do not replace the conformance tests.

## Conformance tests

Each interface has one test function that takes an implementation type, for example `test_graph_storage_conformance(BipartiteStorage)`.
Each implementation must run it.
Reason: the conformance test is the executable form of the contract (see `README.md`).
