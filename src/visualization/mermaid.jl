# The Mermaid renderer of a `ModelView`, for Markdown pages. Mermaid makes its own layout.

mermaid_escape(s) = replace(s, "#" => "#35;", "&" => "#amp;", "\"" => "#quot;", "<" => "#lt;", ">" => "#gt;")

"""
    mermaid(model::Model)
    mermaid(view::ModelView)

The view of the model as the text of a Mermaid flowchart, for example for a page on GitHub.
"""
mermaid(model::Model) = mermaid(model_view(model))
function mermaid(view::ModelView)
    io = IOBuffer()
    println(io, "flowchart TD")
    boxes = loop_boxes(view)
    boxed = Set(i for (_, box) in boxes for i in box)
    function write_node(i)
        node = view.nodes[i]
        left, right = node.kind === :factor ? ("[\"", "\"]") : ("([\"", "\"])")
        text = join((mermaid_escape(first(line)) for line in view_lines(node, i in boxed)), "<br/>")
        println(io, "  n", i, left, isempty(text) ? "·" : text, right, ":::", node.kind)
        isempty(node.notes) && return nothing
        println(io, "  t", i, "[\"", join(map(mermaid_escape, filter(!isempty, [note_heading(node); note_lines(node)])), "<br/>"), "\"]:::", node.kind === :factor ? "factortag" : "variabletag")
        return println(io, "  n", i, " -.- t", i)
    end
    foreach(i -> i in boxed || write_node(i), eachindex(view.nodes))
    for (k, box) in enumerate(boxes)
        println(io, "  subgraph loop", k, "[\"", mermaid_escape(box_title(view, box)), "\"]")
        foreach(write_node, last(box))
        println(io, "  end")
    end
    for e in view.edges
        println(io, "  n", e.from, e.earlier ? " -.-> n" : string(" -->|\"", mermaid_escape(string(e.interface)), "\"| n"), e.to)
    end
    foreach(link -> println(io, "  n", link.from, " -.->|\"", mermaid_escape(link.label), "\"| n", link.to), view.links)
    println(io, "  classDef factor fill:#ddf4ff,stroke:#0969da")
    println(io, "  classDef data fill:#d0d7de,stroke:#1f2328")
    println(io, "  classDef random fill:#ffffff,stroke:#1f2328")
    println(io, "  classDef anonymous fill:#ffffff,stroke:#8d96a0")
    println(io, "  classDef earlier fill:#ffffff,stroke:#8250df,stroke-dasharray:4 3")
    if any(node -> !isempty(node.notes), view.nodes)
        println(io, "  classDef factortag fill:#fff1e5,stroke:#bc4c00,color:#bc4c00")
        println(io, "  classDef variabletag fill:#ffeff7,stroke:#bf3989,color:#bf3989")
    end
    for i in unique(first.(view.marks))
        severity = first(s for s in (:error, :warning, :info) if any(mark -> first(mark) == i && last(mark).severity === s, view.marks))
        println(io, "  style n", i, " stroke:", SVG_MARK_COLOR[severity], ",stroke-width:3px")
    end
    return String(take!(io))
end
