module GraphPPLGraphVizExt

using GraphPPL, GraphViz

import GraphPPL: VariableNodeLabel, FactorNodeLabel

# The extension draws a `GraphPPL.Model` with GraphViz.jl. It uses only the model reads of decision 0013:
# `get_variables`, `get_factors`, `get_variable_data`, `get_factor_data`, `variable_neighbors`, `factor_neighbors`.

"""
Abstract type defining node traversal strategies for graph visualization.

Concrete subtypes:
- `SimpleIteration`: Basic iteration through the nodes, in the sequence of their labels
- `BFSTraversal`: Breadth-first search traversal from the first node

The choice of strategy affects both performance and visual layout.
"""
abstract type TraversalStrategy end

struct SimpleIteration <: TraversalStrategy end
struct BFSTraversal <: TraversalStrategy end

"""
A 'wrapper' arround a user-specified Symbolic expression which returns
the associated traversal type.
"""
function convert_strategy(strategy::Symbol)
    if strategy == :simple
        return SimpleIteration()
    elseif strategy == :bfs
        return BFSTraversal()
    else
        error("Unknown traversal strategy: $strategy")
    end
end

const NodeLabel = Union{VariableNodeLabel, FactorNodeLabel}

# The extension keys the nodes by their labels (labels are values). It uses `GraphPPL.node_number` for the sequence
# of the drawing (the sequence of creation, storage invariant S13) and for unique names in the DOT string.
const node_number = GraphPPL.node_number
node_order(label::NodeLabel) = node_number(label)

# All nodes of the model, in the sequence of creation.
all_nodes(model::GraphPPL.Model) =
    sort!(NodeLabel[collect(GraphPPL.get_variables(model)); collect(GraphPPL.get_factors(model))]; by = node_order)

node_neighbors(model::GraphPPL.Model, label::VariableNodeLabel) = GraphPPL.factor_neighbors(model, label)
node_neighbors(model::GraphPPL.Model, label::FactorNodeLabel) = GraphPPL.variable_neighbors(model, label)

"""
    get_sanitized_node_name(model, label)

Returns a unique name for the node in the DOT string.
A variable node gives "name_number:value", where value is "nothing" if the node has no value.
A factor node gives "fform_number", without quotes and `#`.
"""
function get_sanitized_node_name(model::GraphPPL.Model, label::VariableNodeLabel)
    data = GraphPPL.get_variable_data(model, label)
    value = GraphPPL.get_value(data)
    return string(GraphPPL.get_name(data), "_", node_number(label), ":", isnothing(value) ? "nothing" : string(value))
end

function get_sanitized_node_name(model::GraphPPL.Model, label::FactorNodeLabel)
    data = GraphPPL.get_factor_data(model, label)
    return replace(string(GraphPPL.get_name(data), "_", node_number(label)), "\"" => "", "#" => "")
end

"""
    get_displayed_label(model, label) :: String

Returns the label that the drawing shows for the node:
- a factor node: the pretty name of its functional form, without the module prefix;
- a constant: its value in quotes (e.g. "5");
- an indexed variable: HTML with a subscript (e.g. x<sub>1</sub>);
- another variable: its name in quotes (e.g. "x").
"""
function get_displayed_label(model::GraphPPL.Model, label::FactorNodeLabel)
    name = GraphPPL.get_pretty_name(model, GraphPPL.get_functional_form(GraphPPL.get_factor_data(model, label)))
    # Strip module prefix (e.g. "Distributions.Normal" -> "Normal")
    name = last(split(name, "."))
    return replace(name, "\"" => "", "#" => "")
end

function get_displayed_label(model::GraphPPL.Model, label::VariableNodeLabel)
    data = GraphPPL.get_variable_data(model, label)
    if GraphPPL.is_constant(data)
        return "\"" * string(GraphPPL.get_value(data)) * "\""
    elseif !isnothing(GraphPPL.get_index(data))
        return string("<", GraphPPL.get_name(data), "<SUB><FONT POINT-SIZE=\"6\">", GraphPPL.get_index(data), "</FONT></SUB>", ">")
    else
        return "\"" * string(GraphPPL.get_name(data)) * "\""
    end
end

write_node!(io::IO, model, label::FactorNodeLabel) = write(
    io,
    "    \"$(get_sanitized_node_name(model, label))\" [shape=square, style=filled, fillcolor=\"#4A90D9\", fontcolor=white, penwidth=1.5, label=\"$(get_displayed_label(model, label))\"];\n"
)

write_node!(io::IO, model, label::VariableNodeLabel) = write(
    io,
    "    \"$(get_sanitized_node_name(model, label))\" [shape=circle, style=filled, fillcolor=white, penwidth=1.5, label=$(get_displayed_label(model, label))];\n"
)

write_edge!(io::IO, model, a, b, edge_length) = write(
    io, "    \"$(get_sanitized_node_name(model, a))\" -- \"$(get_sanitized_node_name(model, b))\" [len=$(edge_length)];\n"
)

# The nodes in the sequence of a breadth-first search from the first node. Each level is sorted by the node numbers.
# A node that the search does not reach (another connected component) is not in the result, as in 4.9.
function bfs_levels(model::GraphPPL.Model)
    nodes = all_nodes(model)
    isempty(nodes) && return Vector{Vector{NodeLabel}}()
    visited = Set{NodeLabel}([first(nodes)])
    levels = [NodeLabel[first(nodes)]]
    while true
        next_level = NodeLabel[]
        for node in last(levels), neighbor in node_neighbors(model, node)
            if !(neighbor in visited)
                push!(visited, neighbor)
                push!(next_level, neighbor)
            end
        end
        isempty(next_level) && break
        push!(levels, sort!(next_level; by = node_order))
    end
    return levels
end

"""
Writes DOT notation for the nodes of the model, in the sequence of the traversal strategy.
"""
function add_nodes!(io_buffer::IOBuffer, model::GraphPPL.Model, ::SimpleIteration)
    foreach(label -> write_node!(io_buffer, model, label), all_nodes(model))
end

function add_nodes!(io_buffer::IOBuffer, model::GraphPPL.Model, ::BFSTraversal)
    for level in bfs_levels(model), label in level
        write_node!(io_buffer, model, label)
    end
end

"""
Writes DOT notation for the edges of the model, in the sequence of the traversal strategy.
Each edge connects a factor node and a variable node. The node with the smaller number comes first.
"""
function add_edges!(io_buffer::IOBuffer, model::GraphPPL.Model, ::SimpleIteration, edge_length::Float64)
    edges = Tuple{NodeLabel, NodeLabel}[]
    for factor in GraphPPL.get_factors(model), variable in GraphPPL.variable_neighbors(model, factor)
        push!(edges, node_order(factor) < node_order(variable) ? (factor, variable) : (variable, factor))
    end
    sort!(edges; by = e -> (node_order(e[1]), node_order(e[2])))
    foreach(e -> write_edge!(io_buffer, model, e[1], e[2], edge_length), edges)
end

function add_edges!(io_buffer::IOBuffer, model::GraphPPL.Model, ::BFSTraversal, edge_length::Float64)
    written = Set{Tuple{VariableNodeLabel, FactorNodeLabel}}()
    for level in bfs_levels(model), node in level, neighbor in node_neighbors(model, node)
        edge = node isa VariableNodeLabel ? (node, neighbor) : (neighbor, node)
        if !(edge in written)
            write_edge!(io_buffer, model, node, neighbor, edge_length)
            push!(written, edge)
        end
    end
end

"""
    GraphVizGraphWrapper

A wrapper type for GraphViz.Graph that restricts display capabilities to SVG and text formats only.
This wrapper is designed to prevent display issues that can occur with PNG format on some systems
by limiting the available display formats to SVG and plain text.

# Fields
- `graph::GraphViz.Graph`: The wrapped GraphViz graph object
- `dot_string::String`: The DOT string representation of the graph
"""
struct GraphVizGraphWrapper
    graph::GraphViz.Graph
    dot_string::String
end

# Override showable to only allow SVG and text display
function Base.showable(mime::MIME, x::GraphVizGraphWrapper)
    if mime isa MIME"image/svg+xml" || mime isa MIME"text/plain"
        return showable(mime, x.graph)
    end
    return false
end

# Delegate show methods to the wrapped graph
Base.show(io::IO, mime::MIME"image/svg+xml", x::GraphVizGraphWrapper) = show(io, mime, x.graph)
Base.show(io::IO, mime::MIME"text/plain", x::GraphVizGraphWrapper) = show(io, mime, x.dot_string)

"""
    GraphViz.load(model::GraphPPL.Model; strategy::Symbol, kwargs...)

Converts a GraphPPL.Model to a DOT string, and loads it as a GraphViz.jl graph for visualization.

# Arguments
- `model::GraphPPL.Model`: The factor graph model to visualize
- `strategy::Symbol`: Graph traversal strategy (`:simple` or `:bfs`). Required.
- `font_size::Int=12`: Font size for node labels
- `edge_length::Float64=1.0`: Visual length of edges
- `layout::String="dot"`: GraphViz layout engine ("dot", "neato", "fdp", etc)
- `overlap::Bool=false`: Whether to allow node overlap
- `width::Float64=10.0`: Display width in inches
- `height::Float64=10.0`: Display height in inches
- `save_to::Union{String, Nothing}=nothing`: Optional path to save SVG output

# Returns
- `GraphVizGraphWrapper`: A wrapper around the GraphViz.Graph object that restricts display capabilities to SVG and text formats only.
Use `.graph` property to access the GraphViz.Graph object directly.
Use `.dot_string` property to access the DOT string representation of the graph.
"""
function GraphViz.load(
    model::GraphPPL.Model;
    strategy::Symbol,
    font_size::Int = 12,
    edge_length::Float64 = 1.0,
    layout::String = "dot",
    overlap::Bool = false,
    width::Float64 = 10.0,
    height::Float64 = 10.0,
    save_to::Union{String, Nothing} = nothing
)
    traversal_strategy = convert_strategy(strategy)

    io_buffer = IOBuffer()
    write(io_buffer, "graph G {\n")
    write(io_buffer, "    layout=$(layout);\n")
    write(io_buffer, "    rankdir=LR;\n")
    write(io_buffer, "    splines=ortho;\n")
    write(io_buffer, "    overlap=$(string(overlap));\n")
    write(io_buffer, "    size=\"$(width),$(height)!\";\n")
    write(io_buffer, "    node [fontsize=$(font_size), fontname=Helvetica];\n")
    write(io_buffer, "    edge [color=\"#888888\", penwidth=1.2];\n")

    add_nodes!(io_buffer, model, traversal_strategy)
    add_edges!(io_buffer, model, traversal_strategy, edge_length)

    write(io_buffer, "}")

    final_string = String(take!(io_buffer))
    final_graph = GraphViz.Graph(final_string)

    if !isnothing(save_to)
        open(save_to, "w") do io
            show(io, MIME"image/svg+xml"(), final_graph)
        end
    end

    return GraphVizGraphWrapper(final_graph, final_string)
end

end
