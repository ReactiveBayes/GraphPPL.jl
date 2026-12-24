module GraphPPL

using MacroTools
using Static
using Dictionaries
using Graphs: Graphs, savegraph, loadgraph
using BitSetTuples
using PrecompileTools: @recompile_invalidations

import Base: haskey, getindex, setindex!, vec, iterate, showerror

export as_node, as_variable, as_context, savegraph, loadgraph

# Public without an export, because the name is common in other packages. Julia 1.10 cannot parse `public visualize`.
VERSION >= v"1.11" && eval(Expr(:public, :visualize))

# The sequence of the includes follows the layers (architecture/05-building-blocks/README.md).
# `Model` holds a `Context`, and `Context` needs some core types. Thus, the core files that use `Model`
# come after `src/model/model.jl`.

# Core types without dependencies
include("core/errors.jl")
include("core/labels.jl")
include("core/statement.jl")

# Graph storage (graph-storage.md)
include("storage/graph_storage_interface.jl")
include("storage/bipartite_storage.jl")

# Strategy and plugins (the hooks, and the collection)
include("interfaces/nodestrategy_interface.jl")
include("interfaces/plugins_interface.jl")
include("plugins/plugins_collection.jl")

# Core types that the context uses
include("core/functional_indices.jl")
include("core/resizable_array.jl")
include("core/node_creation_options.jl")
include("core/indexed_variable.jl")
include("core/proxy_label.jl")

# Context (context.md)
include("context/context.jl")
include("core/var_dict.jl")

# Node data (node-data.md)
include("nodedata/extras.jl")
include("nodedata/node_data.jl")

# Model (model.md)
include("model/model.jl")

# Core types that use the model
include("core/anonymous_variable.jl")
include("core/variable_ref.jl")
include("core/model_errors.jl")

# The public names of 4.9 stay the only exports (decision 0005): `as_node`, `as_variable`, `as_context`, `savegraph`,
# `loadgraph` (above), and `@constraints`, `@meta`, `MeanField`, `BetheFactorization` (plugins).
# Other functions are used with the `GraphPPL.` prefix, as RxInfer does.

# Operations
include("operations/variable_node_creation.jl")
include("operations/factor_node_materialization.jl")
include("operations/model_filtering.jl")

# Visualization (decision 0019)
include("visualization/model_view.jl")
include("visualization/clusters.jl")
include("visualization/text.jl")
include("visualization/mermaid.jl")
include("visualization/layout.jl")
include("visualization/svg.jl")
include("visualization/html.jl")
include("visualization/display.jl")

include("dsl/macro_utils.jl")

# Plugins
include("plugins/node_created_by.jl")
include("plugins/node_statement.jl")
include("plugins/node_id.jl")
include("plugins/node_tag.jl")
include("plugins/variational_constraints/variational_constraints.jl")
include("plugins/meta/meta.jl")

# Model generation
include("generators/model_generator.jl")

# Macros
include("dsl/model_macro.jl")

# Default strategy
include("strategies/default.jl")

"""
    @model function model_name(model_arguments)
        ...
    end

Note that the `@model` macro is not exported by default and the recommended way of using it is 
in the combination with some inference package. The `GraphPPL` package provides the [`DefaultStrategy`](@ref) structure
for plotting and test purposes, but some strategies may specify different behaviour for different structures. For example,
the interface names of a node `Normal` or its behaviour may (and should) depend on the specified strategy. 

The recommended way of using the `GraphPPL.@model` macro from other packages is to define their own 
`@model` macro, which will call the `GraphPPL.model_macro_interior` function with the type of their strategy. For example 

```julia
module SamplingBasedInference

struct SamplingBasedStrategy <: GraphPPL.AbstractStrategy end

macro model(model_specification)
    return esc(GraphPPL.model_macro_interior(SamplingBasedStrategy, model_specification))
end

end
```

Read more about the strategy interface in the corresponding section of the documentation.

To use `GraphPPL` package as a standalone package for plotting and testing, use the `import GraphPPL: @model` explicitly to add 
the `@model` macro to the current scope. 
"""
macro model(model_specification)
    return esc(GraphPPL.model_macro_interior(DefaultStrategy, model_specification))
end

include("precompile.jl")

function __init__()
    return if isdefined(Base.Experimental, :register_error_hint)
        Base.Experimental.register_error_hint(MethodError) do io, exc, argtypes, kwargs
            if any(x -> x <: VariableRef, argtypes)
                print(io, "\nOne of the arguments to ")
                printstyled(io, "`$(exc.f)`", color = :cyan)
                print(io, " is of type ")
                printstyled(io, "`GraphPPL.VariableRef`", color = :cyan)
                print(io, ". Did you mean to create a new random variable with ")
                printstyled(io, "`:=`", color = :cyan)
                print(io, " operator instead?")
            end
            # Save and load are in the JLD2 extension (decision 0008)
            if (exc.f === savegraph || exc.f === loadgraph) && any(x -> x <: Model || x == Type{Model}, argtypes) &&
                    isnothing(Base.get_extension(GraphPPL, :GraphPPLJLD2Ext))
                print(io, "\nTo save or load a GraphPPL model, load JLD2 first: ")
                printstyled(io, "`using JLD2`", color = :cyan)
                print(io, ".")
            end
        end
    end
end

end # module
