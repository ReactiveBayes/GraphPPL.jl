# The text renderer of a `ModelView`, for the terminal.

function Base.show(io::IO, ::MIME"text/plain", view::ModelView)
    for node in view.nodes
        node.kind in (:random, :data) || continue
        println(io, "  ", rpad(has_loop_label(node) ? subtitle(node) : title(node), 18), node.kind === :data ? "observed" : "random", isempty(node.submodel) ? "" : string("   in ", node.submodel), (string("   ", line) for (_, line) in short_notes(node))...)
    end
    shown = Set{Tuple{String, String, Vector{String}}}()
    for (i, node) in enumerate(view.nodes)
        node.kind === :factor || continue
        # A statement with nested calls has more than one factor. Show it once.
        (isempty(node.code) || !((node.submodel, node.code, node.loops) in shown)) || continue
        push!(shown, (node.submodel, node.code, node.loops))
        println(io, "  ", isempty(node.code) ? title(node) : node.code, "", isempty(caption(node)) ? "" : string("   ", caption(node)), isempty(node.submodel) ? "" : string("   in ", node.submodel))
        # The clusters of the constraints, for each factor of the statement
        same = isempty(node.code) ? [i] : [j for (j, other) in enumerate(view.nodes) if other.kind === :factor && (other.submodel, other.code, other.loops) == (node.submodel, node.code, node.loops)]
        lines = [(j, line) for j in same for line in cluster_lines(view, j)]
        several = length(unique(first.(lines))) > 1
        for j in same, (name, line) in short_notes(view.nodes[j])
            println(io, "      ", length(same) > 1 ? string(title(view.nodes[j]), ": ") : "", isempty(name) ? "" : string(name, ": "), line)
        end
        foreach(((j, line),) -> println(io, "      ", several ? string(title(view.nodes[j]), ": ") : "", line), lines)
    end
    for link in view.links
        println(io, "  ", title(view.nodes[link.from]), " ⇢ ", title(view.nodes[link.to]), "   ", link.label)
    end
    for (i, mark) in view.marks
        println(io, "  ", mark.severity, ": ", title(view.nodes[i]), "   ", mark.text)
    end
    return
end
