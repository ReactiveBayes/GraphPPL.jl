# Node data

- Names: decision 0012
- Concrete types: `VariableNodeData{X}`, `FactorNodeData{X}`, `EdgeData{X}`, `NodeDataExtraKey{K, T}`
- Decisions: 0004, 0010
- Used by: [`model.md`](model.md), [`graph-storage.md`](graph-storage.md) (as opaque `V`, `F`, `E`), the plugins
- Source: `src/nodedata/extras.jl` (the typed store and the schema), `src/nodedata/node_data.jl` (the records and the accessors)
- Tests: `test/nodedata/node_data_tests.jl`, one test set for each invariant

## Responsibility

The node data are the records that the storage keeps for each variable node, factor node, and edge.
Each record has core fields, which are the same for all models, and an extras store.
The plugins declare the keys and the types of the extras store (decision 0004).

The node data types are concrete GraphPPL types. They are not a variation point: there is no abstract interface for them.
The variation is in the schema `X`, which the plugins give.

## Core fields

| Record | Field | Type | Accessor |
|---|---|---|---|
| `VariableNodeData` | name | `Symbol` | `get_name` |
| | index | `Any` | `get_index` |
| | kind | `Symbol`: `:random`, `:data`, `:constant`, or `:unknown`. The constructor throws an `ArgumentError` for another value. | `get_kind`, `is_random`, `is_data`, `is_constant`, `is_kind` |
| | link | `Any` | `get_link` |
| | value | `Any` | `get_value` |
| | context | `Context` | `get_context` |
| `FactorNodeData` | functional form | `Any` | `get_functional_form`; `get_name` gives `string(functional_form)`, a `String` (not a `Symbol`) |
| | context | `Context` | `get_context` |
| `EdgeData` | interface name | `Symbol` | `get_name` |
| | index | `Any` | `get_index` |

- The core fields are immutable after creation.
- `is_anonymous(data)` is true when the name is the anonymous name (decision 0004, point 9).
- The 4.9 factor field `neighbors` goes away. Use `variable_neighbors(model, label)` and `get_edge_data` (storage invariant S4).
- `getproperties` and the types `VariableNodeProperties` and `FactorNodeProperties` go away. The accessors take the node data directly.

## The extras schema

A plugin declares its extra fields with a `NamedTuple` type, on the plugin type:

```julia
GraphPPL.variable_fields(::Type{<:MyPlugin}) = @NamedTuple{init_msg::Any, hidden_constants::Int}
GraphPPL.factor_fields(::Type{<:MyPlugin})   = @NamedTuple{rmp_factornode::ReactiveMP.AbstractFactorNode}
GraphPPL.edge_fields(::Type{<:MyPlugin})     = @NamedTuple{}
```

- The default of each function is `@NamedTuple{}`.
- The declaration is on the type, not on the instance. Thus, the compiler knows the schema from the type of the `PluginsCollection`.
- `create_model` merges the declarations of all plugins into one schema for each record kind.
  If two plugins declare the same key for the same record kind, `create_model` throws an error that names the two plugins.
- `X` is the merged schema. The storage gets `VariableNodeData{Xv}`, `FactorNodeData{Xf}`, and `EdgeData{Xe}`.

## Read and write of extras

The names follow decision 0012. The functions keep the 4.9 meaning of `has_extra`, `get_extra`, and `set_extra!`.

| Function | Returns | Description |
|---|---|---|
| `NodeDataExtraKey{K, T}()` | key | A typed key for the field `K`. As in 4.9. |
| `has_extra(data, key)` | `Bool` | True if a value was written to the field. False if the schema does not declare the key. |
| `is_extra_declared(data, key)` | `Bool` | True if a plugin of the model declares the key for this record, with or without a value. The meta plugin uses it to find the `NamedTuple` keys that it can write. |
| `get_extra(data, key)` | `T` | Returns the value. Throws an error if no value was written. |
| `get_extra(data, key, default)` | `T` or `typeof(default)` | Returns the value, or `default` if no value was written or the schema does not declare the key. With a typed key `NodeDataExtraKey{K, T}`, `default` must be a `T` (a `MethodError` otherwise), and the result is a `T`, as in 4.9. |
| `set_extra!(data, key, value)` | `T` | Converts the value to the declared type `T`, writes it, and returns the converted value. |

`key` is a `NodeDataExtraKey{K, T}` or a `Symbol`.
With a `Symbol`, the declared type of the field is the return type.

## Invariants

| ID | Invariant |
|---|---|
| N1 | **Declared keys only.** A write (`set_extra!`) or a read without a default (`get_extra(data, key)`) with a key that the schema does not declare throws an error. The error names the key and tells the user to declare it with `variable_fields`, `factor_fields`, or `edge_fields`. This is new in 5.0 (decision 0004, point 6). For an undeclared key, `has_extra` is false and `get_extra(data, key, default)` gives `default`, as in 4.9. For a constant key, these two reads are inferred and do not allocate. |
| N2 | **Empty start.** A new record has no extras values. `has_extra` is false for each key. |
| N3 | **Write once.** A second `set_extra!` to the same field of the same record throws an error. This is the 4.9 behavior (4.9 used `insert!` in `setextra!`). |
| N4 | **Declared type.** `set_extra!` converts the value to the declared type. If the conversion fails, it throws an error and the field stays empty. |
| N5 | **Typed key agrees.** For a `NodeDataExtraKey{K, T}`, the declared type of `K` must be a subtype of `T`. Otherwise, the read or write throws an error. |
| N6 | **Nothing is a value.** If the declared type permits `nothing`, a write of `nothing` makes `has_extra` true. An empty field and a field that holds `nothing` are different. |
| N7 | **Type stability.** For a concrete schema and a constant key, `has_extra`, `get_extra`, and `set_extra!` are inferred, and they do not allocate. |
| N8 | **Concrete records.** For a concrete schema, `VariableNodeData{X}`, `FactorNodeData{X}`, and `EdgeData{X}` are concrete types, and all their field types are concrete or are the declared abstract types of the core fields. |
| N9 | **Independent records.** A write to one record does not change any other record. Two records never share an extras slot. |

## Implementation notes

These notes are not part of the contract.

- The extras store is a `NamedTuple` with one `ExtraSlot{T}` for each key. `ExtraSlot{T}` is a mutable struct with one field of type `Union{EmptyExtra, T}`.
  A `Ref` is not sufficient: `Union{EmptyExtra, Any}` is `Any`, so the declared type would be lost, and N5 could not be checked.
- `EmptyExtra` is a private singleton type. It is not `nothing`, so that N6 is true.
- `node_data_types(Tuple{P1, P2, ...})` merges the schema. The merge uses only types, and it is marked `:foldable`. Thus, the compiler folds it to a constant (the test "the schema is inferred").
- The `Symbol` methods use `Base.@constprop :aggressive`. A read with a constant `Symbol` is inferred.
- A new record allocates one slot for each declared key. This occurs one time, at node creation.

## Limits

See decision 0004, "Limits of this decision". A field with an abstract declared type (for example `Any`) gives a read with that abstract type.
