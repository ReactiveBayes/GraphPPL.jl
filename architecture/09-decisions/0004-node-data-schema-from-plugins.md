# 0004: Node data with a typed schema that the plugins declare

- Status: accepted
- Date: 2026-12-08

## Context

Type stability is the first priority for GraphPPL 5.0 (see `01-goals.md`, "Quality goals").

In 4.x, each node has an extras store of type `UnorderedDictionary{Symbol, Any}`.
Each read is a hash lookup, and the result has the type `Any` until a type assertion.
The compiler cannot know which extras a node has.

In RxInfer, many plugins put optional data on the nodes:

| RxInfer plugin | Key | Declared type |
|---|---|---|
| inference | `:rmp_factornode` | `ReactiveMP.AbstractFactorNode` |
| inference | `:rmp_variable` | `ReactiveMP.AbstractVariable` |
| inference | `:algorithm`, `:stream_postprocessors`, `:initial_messages` | `Any` |
| inference | `:hidden_constants` | `Int` |
| initialization | `:init_msg`, `:init_mar` | `Any` |
| free energy | `:bfe_stream` | `Any` |
| forced marginals | `:marginal_stream` | `Any` |

The set of keys is known before model creation: it follows from the set of plugins.
The set of plugins is a type parameter of the model (`PluginsCollection{Tuple{...}}`).
Thus, the compiler can know the complete layout of the node data.

In 4.x, each node data also holds its context. The constraints plugin, the meta plugin, and RxInfer use it.

## Decision

Revised on 2026-12-09: the reads of an undeclared key act as in 4.9 (point 6). The oracle tests of main and RxInfer read keys that no plugin in the model declares, for example `MetaExtraKey`.

1. Each plugin declares the extra fields that it adds, for each element:
   `variable_fields(P)`, `factor_fields(P)`, and `edge_fields(P)`, where `P` is the plugin type.
   Each function returns a `NamedTuple` type, for example `@NamedTuple{init_msg::Any, hidden_constants::Int}`.
   The default for each function is `@NamedTuple{}`.
   The declaration is on the type, so that the compiler knows the schema from the type of the `PluginsCollection`.
2. At `create_model`, GraphPPL makes the schema of each element from the fields of all plugins.
   If two plugins declare the same key, `create_model` gives an error.
3. The node data types are parametric on their schema:
   `VariableNodeData{X}`, `FactorNodeData{X}`, `EdgeData{X}`.
   The extras store `X` keeps one typed slot for each declared key.
   A slot is empty until a plugin writes to it.
4. The storage implementations are parametric on the three data types.
   Thus, `BipartiteStorage{V, F, E}` has concrete element types, and each read from the storage is type stable.
5. A read or a write uses a typed key. A read returns the declared type of the key.
   A read and a write do not allocate.
6. A write to an undeclared key is an error. There is no untyped fallback store.
   A read of an undeclared key acts as in 4.9: `has_extra` is false, and `get_extra` with a default gives the default.
   A read without a default is an error.
7. The core fields are the same for all models:
   - variable data: name, index, kind, value, link, context;
   - factor data: functional form, context;
   - edge data: interface name, index.
8. The variable kind is a `Symbol` (`:random`, `:data`, `:constant`, `:unknown`), as in 4.x.
9. Anonymous is a property of the name, not a kind (see `12-glossary.md`).
10. A plugin can change the data of a node. It must not replace the data with a value of a different type.

## Limits of this decision

A node data type is the same for all nodes of one kind in one model.
Thus, some fields keep an abstract type:

- The functional form is different for each factor node, for example `Normal` or `Gamma`.
- The value of a constant is different for each constant.
- RxInfer keeps `ReactiveMP` factor nodes of many concrete types.

For these fields, the compiler knows the declared type, but not the concrete type.
A downstream package should narrow its declared types where possible.
A hot loop over many nodes should use a function barrier.
To remove these limits completely, the storage must keep different node types in separate collections. That is a possible later decision. It is not part of 5.0.

## Consequences

- The model type depends on the set of plugins. Each new combination of plugins compiles new methods. This is the same as in 4.x, because the plugins are already a type parameter.
- A plugin must declare its fields before it can use them. A missing declaration gives an error at the first write.
- RxInfer must declare its fields in its plugins. This is part of the RxInfer pull request for 5.0 (see decision 0005).
- A probe showed that a typed store of `Ref` slots, one slot for each key, gives reads and writes with zero allocations, and that each read returns the declared type.
  The implementation uses a small mutable struct for each slot, not a `Ref`, so that the slot keeps its declared type (see `05-building-blocks/node-data.md`, "Implementation notes"). The tests confirm zero allocations.
