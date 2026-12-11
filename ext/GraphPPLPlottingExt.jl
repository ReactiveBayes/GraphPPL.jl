module GraphPPLPlottingExt

using GraphPPL, GraphPlot, Cairo, GraphPlot.Compose

import GraphPPL: VariableNodeLabel, FactorNodeLabel
import GraphPPL.Graphs: SimpleGraph, add_edge!

# The extension draws a `GraphPPL.Model` with GraphPlot.jl. It uses only the model reads of decision 0013.

# The sequence of the nodes in the drawing: the sequence of creation (storage invariant S13).
node_order(label::Union{VariableNodeLabel, FactorNodeLabel}) = GraphPPL.node_number(label)

node_neighbors(model::GraphPPL.Model, label::VariableNodeLabel) = GraphPPL.factor_neighbors(model, label)
node_neighbors(model::GraphPPL.Model, label::FactorNodeLabel) = GraphPPL.variable_neighbors(model, label)

# The name that the drawing shows: the variable name, or the functional form (as the 4.9 `label.name`)
node_name(model::GraphPPL.Model, label::VariableNodeLabel) = GraphPPL.get_name(GraphPPL.get_variable_data(model, label))
node_name(model::GraphPPL.Model, label::FactorNodeLabel) = GraphPPL.get_functional_form(GraphPPL.get_factor_data(model, label))

# A `SimpleGraph` of the nodes `nodes` (in the sequence of their numbers), with the edges between them, and the node names.
function simple_graph(model::GraphPPL.Model, nodes)
    nodes = sort!(collect(nodes); by = node_order)
    position = Dict{Union{VariableNodeLabel, FactorNodeLabel}, Int}(node => i for (i, node) in enumerate(nodes))
    g = SimpleGraph(length(nodes))
    for factor in nodes
        factor isa FactorNodeLabel || continue
        for variable in GraphPPL.variable_neighbors(model, factor)
            haskey(position, variable) && add_edge!(g, position[factor], position[variable])
        end
    end
    return g, [node_name(model, node) for node in nodes]
end

function draw_graph(g, node_labels, file_name)
    plt = gplot(g, nodelabel = node_labels)
    draw(PNG(file_name, 16cm, 16cm), plt)
    return plt
end

function GraphPlot.gplot(model::GraphPPL.Model; file_name = "tmp.png")
    nodes = Union{VariableNodeLabel, FactorNodeLabel}[collect(GraphPPL.get_variables(model)); collect(GraphPPL.get_factors(model))]
    return draw_graph(simple_graph(model, nodes)..., file_name)
end

# The nodes `around` and the nodes at a distance of at most `depth` from them
function GraphPlot.gplot(model::GraphPPL.Model, around::AbstractArray; depth = 1, file_name = "tmp.png")
    nodes = Union{VariableNodeLabel, FactorNodeLabel}[around...]
    while depth > 0
        depth -= 1
        nodes = unique!([nodes; collect(Iterators.flatten(map(node -> node_neighbors(model, node), nodes)))])
    end
    return draw_graph(simple_graph(model, nodes)..., file_name)
end

GraphPlot.gplot(model::GraphPPL.Model, around::Union{VariableNodeLabel, FactorNodeLabel}; kwargs...) = GraphPlot.gplot(model, [around]; kwargs...)

end
