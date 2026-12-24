# Developers guide

The [architecture documents](https://github.com/ReactiveBayes/GraphPPL.jl/tree/main/architecture) describe the design of `GraphPPL`: its scope, the contract of each part, the reasons for the decisions, and the known limitations. They change together with the code. If a change of the code affects the design, update the document in the same pull request.

This page is aimed at developers of inference packages who aim to integrate `GraphPPL` into their packages. `GraphPPL` stores a factor graph model in a graph storage, see [`GraphPPL.AbstractGraphStorage`](@ref). In `GraphPPL`, both variables and factors are represented by nodes, and the edges denote the inclusion of variables in factors.

## Model Creation
A model in `GraphPPL` is represented by the `GraphPPL.Model` structure.
```@docs
GraphPPL.Model
```
Any model is a bipartite graph of variable and factor nodes, with edges denoting which variables are used in which factors. A node is identified by a label: a [`GraphPPL.VariableNodeLabel`](@ref) or a [`GraphPPL.FactorNodeLabel`](@ref). The label of a variable node points to a [`GraphPPL.VariableNodeData`](@ref), and the label of a factor node points to a [`GraphPPL.FactorNodeData`](@ref). These records contain all relevant information to do Bethe Free Energy minimization in the factor graph. The model gives the data of a node and its neighbors with named functions:
```@docs
GraphPPL.get_variable_data
GraphPPL.get_factor_data
GraphPPL.get_variables
GraphPPL.get_factors
GraphPPL.variable_neighbors
GraphPPL.factor_neighbors
GraphPPL.has_edge
GraphPPL.get_edge_data
GraphPPL.num_variables
GraphPPL.num_factors
GraphPPL.num_edges
GraphPPL.get_storage
GraphPPL.get_strategy
GraphPPL.get_plugins
GraphPPL.get_source
```

These functions read the data of a node or an edge:
```@docs
GraphPPL.get_name
GraphPPL.get_index
GraphPPL.get_kind
GraphPPL.is_random
GraphPPL.is_data
GraphPPL.is_constant
GraphPPL.is_anonymous
GraphPPL.get_value
GraphPPL.get_link
```

!!! note
    The representation of a `GraphPPL.Model` is a bipartite graph where both variables and factor functions are represented as nodes. The internal representation is therefore not a Forney-style factor graph.

## Contexts, Submodels and retrieving node labels
After creating a `GraphPPL.Model` structure, it is important to know about the attached `Context`. The `Context` structure contains all variable and factor nodes in the scope of the model, and contains a `Context` structure for all submodels. The context of a model can be accessed by the `GraphPPL.get_context()` function:
```@docs
GraphPPL.get_context
```

A context gives the node labels with named functions. As a variable with the same name can also live in submodels, we nest the `Context` structures in the same hierarchy as the submodels themselves. Variables can be retrieved from the context using a `Symbol`, whereas factors and submodels can be retrieved with their type and index. For example, to access the first `Normal` factor in the context, we can use the following syntax:
``` @example dev-guide-factors
using GraphPPL # hide
using Distributions # hide
import GraphPPL: @model, create_model, get_context # hide
@model function test_model() # hide
    x ~ Normal(0, 1) # hide
end # hide
model = create_model(test_model()) # hide
context = get_context(model) # hide

GraphPPL.get_factor_node(context, Normal, 1)
```

```@docs
GraphPPL.get_variable
GraphPPL.has_variable
GraphPPL.get_factor_node
GraphPPL.get_child
GraphPPL.has_factor_node
GraphPPL.has_child
GraphPPL.children
GraphPPL.get_parent
GraphPPL.get_return_value
```

A submodel is not a factor node in the context. Get the context of a submodel with [`GraphPPL.get_child`](@ref), and then read its nodes in the same way. For example, to access the `Normal` factor in the first submodel, we can use the following syntax:
```julia
GraphPPL.get_factor_node(GraphPPL.get_child(context, submodel_name, 1), Normal, 1)
```

## Variable Creation
Variables in the graph can be created by the `GraphPPL.get_or_create!` function, that takes the model, the context, the name and the index of the variable, as well as node creation options (such as additional information that should be saved in nodes).
```@docs
GraphPPL.get_or_create!
```

## Model macro

The `GraphPPL.jl` does not export the `@model` macro by default. For interactive usages (e.g. testing or plotting) `GraphPPL.jl` implements [`GraphPPL.DefaultStrategy`](@ref), but any downstream packages must define their own `@model` macro and implement their [custom strategy](@ref custom-strategy). 

```@example dev-guide
import GraphPPL: @model
```

## Piecing everything together

In this section we will create a factor graph from scratch, materializing the underlying factor graph and applying constraints.
First, let's define a model, we'll use the `gcv` model from the Nested Models section:

```@example dev-guide
using GraphPPL, Distributions

@model function gcv(κ, ω, z, x, y)
    log_σ := κ * z + ω
    σ := exp(log_σ)
    y ~ Normal(x, σ)
end

GraphPPL.visualize(gcv(); κ = 1.0, ω = 1.0, z = 1.0, x = 1.0, y = 1.0)
```
Let's also define a mean-field constraint around the `Normal` node:
``` @example dev-guide
constraints = @constraints begin
    q(x, y, σ) = q(x)q(y)q(σ)
end
```

This defines the `gcv` submodel, but now we have to materialize this model. Let's create a model and hook up all interfaces to variables that will later have to be supplied by the user.

```@docs
GraphPPL.create_model
```

```@example dev-guide
model = GraphPPL.create_model(GraphPPL.with_plugins(gcv(), GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin(constraints)))) do model, context
    return (;
        κ = GraphPPL.get_or_create!(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :κ, nothing),
        ω = GraphPPL.get_or_create!(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :ω, nothing),
        z = GraphPPL.get_or_create!(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :z, nothing),
        x = GraphPPL.get_or_create!(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :x, nothing),
        y = GraphPPL.get_or_create!(model, context, GraphPPL.VariableNodeCreationOptions(kind = :data, factorized = true), :y, nothing)
    )
end
```

Now we have a fully materialized model that can be passed to an inference engine. Factorization constraints are saved in two ways: as a tuple of lists of indices of interfaces that represent the individual clusters (e.g. `([1], [2, 3])`) and as a [BoundedBitSetTuple](http://github.com/wouterwln/BitSetTuples.jl). The `BoundedBitSetTuple` is a more efficient way to store the factorization constraints, which stores a `BitMatrix` under the hood representing the factorization clusters. Both can be accessed by the `GraphPPL.get_extra` function:

```@example dev-guide
context = GraphPPL.get_context(model)
node = GraphPPL.get_factor_data(model, GraphPPL.get_factor_node(context, Normal, 1))
@show GraphPPL.get_extra(node, :factorization_constraint_indices)
@show GraphPPL.get_extra(node, :factorization_constraint_bitset)
nothing # hide
```

## ResizableArrays

`GraphPPL` uses `ResizableArrays` to store arrays of random variables. A `ResizableArray` is a mutable array that can grow dynamically when data is assigned to it. This is why the `x[i] ~ Normal(0, 1)` syntax is allowed in `GraphPPL`; the `ResizableArray` `x` will check if `i` is a valid index and grow the array if necessary. 
```@docs
GraphPPL.ResizableArray
```
`ResizableArray` is a subtype of `AbstractArray`, and implements all the functions that are expected from an array. Note that `size` returns the largest size of the array across each dimension, so an array of size `(2, 3)` does not necessarily has to have an element stored at index `(2, 3)`, instead there exists a vector of length 3 along the second dimension.

## Model creation engine internal 

```@docs
GraphPPL.Context
GraphPPL.FactorID
GraphPPL.factor_key
GraphPPL.VariableNodeLabel
GraphPPL.FactorNodeLabel
GraphPPL.VariableNodeData
GraphPPL.FactorNodeData
GraphPPL.ProxyLabel
GraphPPL.Splat
GraphPPL.indexed_last
GraphPPL.lift_index
GraphPPL.data_label
GraphPPL.StaticInterfaces
GraphPPL.VariableRef
GraphPPL.make_variable_ref
GraphPPL.MissingCollection
GraphPPL.VarDict
GraphPPL.AnonymousVariable
GraphPPL.NodeDataExtraKey
GraphPPL.IndexedVariable

GraphPPL.VariableKindRandom
GraphPPL.VariableKindData
GraphPPL.VariableKindConstant
GraphPPL.VariableKindUnknown

GraphPPL.Deterministic
GraphPPL.Stochastic
GraphPPL.Atomic
GraphPPL.Composite
GraphPPL.VariableNodeCreationOptions
GraphPPL.FactorNodeCreationOptions

GraphPPL.factor_nodes
GraphPPL.missing_interfaces

GraphPPL.has_extra
GraphPPL.get_extra
GraphPPL.set_extra!

GraphPPL.ModelGenerator
GraphPPL.with_plugins
GraphPPL.with_source

GraphPPL.make_node!
GraphPPL.add_atomic_factor_node!
GraphPPL.add_toplevel_model!
GraphPPL.add_variable_node!

GraphPPL.FunctionalIndex
GraphPPL.FunctionalRange
```

## Model macro internals

```@docs
GraphPPL.combine_args
GraphPPL.convert_local_statement
GraphPPL.add_get_or_create_expression
GraphPPL.keyword_expressions_to_named_tuple
GraphPPL.convert_anonymous_variables
GraphPPL.is_kwargs_expression
GraphPPL.convert_to_kwargs_expression
GraphPPL.split_positional_and_keyword_args
GraphPPL.mixed_kwargs_rhs
GraphPPL.reconstruct_call
GraphPPL.convert_deterministic_statement
GraphPPL.proxy_args
GraphPPL.save_expression_in_tilde
GraphPPL.convert_meta_object
GraphPPL.get_boilerplate_functions
GraphPPL.apply_pipeline_collection
GraphPPL.convert_tilde_expression
GraphPPL.check_reserved_variable_names_model
GraphPPL.generate_get_or_create
GraphPPL.add_meta_construction
GraphPPL.apply_pipeline
GraphPPL.options_vector_to_named_tuple
GraphPPL.get_created_by
GraphPPL.convert_to_anonymous
GraphPPL.convert_meta_variables
GraphPPL.is_inside_indexing
GraphPPL.conditional_walk
```

## Graph storage

A model stores its graph in a graph storage. The default storage is `GraphPPL.BipartiteStorage`, which keeps the nodes and the edges in plain vectors.
Choose another storage with [`GraphPPL.with_storage`](@ref):

```julia
model = GraphPPL.create_model(GraphPPL.with_storage(my_model(), MyStorage))
```

A storage is a subtype of [`GraphPPL.AbstractGraphStorage`](@ref)`{V, F, E}`. `V`, `F`, and `E` are the types of the variable data, the factor data, and the edge data.
`create_model` computes these types from the plugins, and then calls [`GraphPPL.create_storage`](@ref)`(S, V, F, E)` to make an empty storage.
The storage keeps the data, but it does not read them. It knows nothing about contexts, strategies, or plugins.

A new storage must implement these functions. If a function is missing, the call throws [`GraphPPL.GraphPPLInterfaceNotImplemented`](@ref).

| Function | Returns |
|:-------- |:------- |
| `create_storage(S, V, F, E)` | An empty storage |
| `add_variable!(s, data)`, `add_factor!(s, data)` | The new label |
| `add_edge!(s, variable, factor, data)` | `false` if the edge exists, otherwise `true` |
| `has_edge(s, variable, factor)` | `Bool` |
| `get_variable_data(s, variable)`, `get_factor_data(s, factor)`, `get_edge_data(s, variable, factor)` | The data |
| `get_variables(s)`, `get_factors(s)` | All labels, in the order of creation. Variables and factors have separate numbers |
| `variable_neighbors(s, factor)`, `factor_neighbors(s, variable)` | The neighbors, in the order of the edges |
| `num_variables(s)`, `num_factors(s)`, `num_edges(s)` | `Int` |

`variable_data_type(s)`, `factor_data_type(s)`, and `edge_data_type(s)` have a default that reads the type parameters.
The results of the read functions are read-only. There are no functions to remove a node or an edge.
The model has the same read functions, for example `GraphPPL.get_edge_data(model, variable, factor)` and `GraphPPL.num_variables(model)`.
They forward to the storage.

The full contract is in `architecture/05-building-blocks/graph-storage.md`.
The function `test_graph_storage_conformance(S)` in `test/storage/graph_storage_conformance.jl` checks each rule of the contract.
Run it on a new storage type.

```@docs
GraphPPL.AbstractGraphStorage
GraphPPL.BipartiteStorage
GraphPPL.ReadOnlyVector
GraphPPL.node_number
GraphPPL.create_storage
GraphPPL.with_storage
GraphPPL.node_data_types
GraphPPL.plugin_types
GraphPPL.EdgeData
GraphPPL.add_variable!
GraphPPL.add_factor!
GraphPPL.add_edge!
GraphPPL.connect_interface!
GraphPPL.as_node
GraphPPL.as_variable
GraphPPL.as_context
GraphPPL.filter_variables
GraphPPL.filter_factors
GraphPPL.filter_nodes
```

## Extra data in the nodes

Each variable node, factor node, and edge has a store for extra data. A plugin writes to this store.
A plugin must declare each key that it writes, with [`GraphPPL.variable_fields`](@ref), [`GraphPPL.factor_fields`](@ref), and [`GraphPPL.edge_fields`](@ref).
The declaration is on the plugin type, and it gives the name and the type of each key:

```julia
GraphPPL.variable_fields(::Type{<:MyPlugin}) = @NamedTuple{init_msg::Any, hidden_constants::Int}
```

Read and write the extras with [`GraphPPL.has_extra`](@ref), [`GraphPPL.get_extra`](@ref), and [`GraphPPL.set_extra!`](@ref).
The key is a `Symbol` or a typed key [`GraphPPL.NodeDataExtraKey`](@ref)`{K, T}()`. A read with a typed key returns a `T`.

- `set_extra!(data, key, value)` converts the value to the declared type and writes it. It returns the converted value.
- A second `set_extra!` with the same key on the same node throws an error, as in 4.x.
- `set_extra!` and `get_extra(data, key)` throw an error for a key that no plugin declares.
- For a key that no plugin declares, `has_extra(data, key)` is `false` and `get_extra(data, key, default)` gives `default`, as in 4.x.
- If two plugins declare the same key, `create_model` throws an error.

The full contract is in `architecture/05-building-blocks/node-data.md`.

## Other internals

```@docs
GraphPPL.add_factor_node!
GraphPPL.add_unique_variable_node!
GraphPPL.create_child_context
GraphPPL.get_if_created
GraphPPL.get_principal_submodel
GraphPPL.add_local_variable_node!
GraphPPL.add_local_variable_nodes!
GraphPPL.get_tensor_variable
GraphPPL.KeywordCall
GraphPPL.partition_clusters
GraphPPL.postprocess_return_value
GraphPPL.set_variable!
GraphPPL.StaticInterfaceAliases
GraphPPL.unassigned_value
GraphPPL.unique_variable_key
GraphPPL.VariableNameAnonymous
GraphPPL.with_options
GraphPPL.without_options
GraphPPL.GraphPPLInterfaceNotImplemented
GraphPPL.DuplicateExtraFieldError
GraphPPL.UndeclaredExtraError
GraphPPL.UndeclaredMetaKeyError
```
