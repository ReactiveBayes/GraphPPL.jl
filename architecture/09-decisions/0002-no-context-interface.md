# 0002: Keep one concrete Context, with no context interface

- Status: accepted
- Date: 2026-12-08

## Context

The branch `interface_disentanglement` added an abstract type `ContextInterface` with about 20 functions.
The branch `interface_disentanglement_index` then added an `Index{D}` type, to make `get_variable`, `has_variable`, and `set_variable!` dispatch on the number of dimensions.

The context keeps the names and the hierarchy of the model calls.
This is part of the semantics of the DSL. It is not a storage concern.
There is one implementation, and there is no known need for a second one.

## Decision

1. GraphPPL has one concrete `Context` type. There is no `ContextInterface`.
2. The model-construction layer and the plugins use the public functions of `Context`.
   They do not read its fields.
3. The `Index{D}` type is an internal choice of `Context`.
   Keep it only if it makes the concrete `Context` simpler or faster.
   Result (2026-12-09): `Context` dispatches directly on `nothing`, an integer, or a tuple. `Index{D}` and its tests are removed.
4. A context can hold node creation options, as in 4.x. The variational constraints plugin reads the inline constraints of a submodel from these options.

## Consequences

- The work to finish the context interface stops. This makes the next steps smaller.
- The `Context` still has a documented contract (`05-building-blocks/context.md`) and its own tests.
- The public functions of `Context` have names, as the reads of the model (decision 0013). `Context` has no `getindex`, `setindex!`, or `haskey` methods.
- If a second implementation becomes necessary later, a new decision can add an interface. The public functions of `Context` are the start for that interface.
