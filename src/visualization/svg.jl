# The SVG renderer of a `ModelView`, without dependencies and without JavaScript, so that the picture shows in Pluto, Jupyter,
# VS Code, and static pages.

svg_escape(x) = replace(string(x), "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", "\"" => "&quot;")
svg_number(v) = string(round(v; digits = 1))

# The style of each kind of node: fill, stroke, and dash
const SVG_NODE_STYLE = (
    factor = ("#ddf4ff", "#0969da", ""),
    data = ("#d0d7de", "#1f2328", ""),
    random = ("#ffffff", "#1f2328", ""),
    anonymous = ("#ffffff", "#8d96a0", ""),
    earlier = ("#ffffff", "#8250df", "5 4")
)
# The style of each kind of text: size and color
const SVG_TEXT_STYLE = (title = (12.0, "#1f2328"), constants = (10.5, "#57606a"), range = (10.5, "#57606a"), loop = (10.0, "#8250df"))

function svg_node_size(node::ViewNode, boxed::Bool)
    node.kind === :anonymous && return (14.0, 14.0)
    lines = view_lines(node, boxed)
    width = maximum(textwidth(text) * SVG_TEXT_STYLE[role][1] * 0.61 for (text, role) in lines) + 24
    return (max(width, 44.0), 16.0 + 14.0 * length(lines))
end

function svg_text(io, x, y, text, size, color; anchor = "middle", halo = false)
    print(io, """<text x="$(svg_number(x))" y="$(svg_number(y))" text-anchor="$anchor" font-size="$size" fill="$color\"""")
    halo && print(io, """ stroke="#ffffff" stroke-width="4" paint-order="stroke\"""")
    print(io, ">", svg_escape(text), "</text>")
end

function svg_path(edge::LayoutEdge)
    n = svg_number
    (x0, y0) = first(edge.points)
    path = string("M", n(x0), ",", n(y0))
    if edge.shape === :arc
        (x1, y1) = last(edge.points)
        depth = max(y0, y1) + VIEW_ARC
        return string(path, "C", n(x0), ",", n(depth), " ", n(x1), ",", n(depth), " ", n(x1), ",", n(y1))
    end
    for (x1, y1) in edge.points[2:end]
        middle = (y0 + y1) / 2
        path *= edge.shape === :right ? string("L", n(x1), ",", n(y1)) :
            string("C", n(x0), ",", n(middle), " ", n(x1), ",", n(middle), " ", n(x1), ",", n(y1))
        x0, y0 = x1, y1
    end
    return path
end

function svg_edge_label(io, edge::LayoutEdge)
    (x0, y0), (x1, y1) = edge.points[end - 1], edge.points[end]
    x, y = edge.shape === :right ? ((x0 + x1) / 2 - 2, y1 - 5) : edge.shape === :arc || y1 < y0 ? (x1, y1 + 16) : (x1, y1 - 11)
    svg_text(io, x, y, edge.edge.interface, 10.0, "#57606a"; halo = true)
end

function svg_node(io, i, node::ViewNode, (width, height), x, y, boxed)
    fill, stroke, dash = SVG_NODE_STYLE[node.kind]
    n = svg_number
    radius = node.kind === :factor ? 4 : height / 2
    function shape(d, opacity)
        print(io, """<rect x="$(n(x - width / 2 + d))" y="$(n(y - height / 2 - d))" width="$(n(width))" height="$(n(height))" rx="$(n(radius))" fill="$fill" stroke="$stroke" opacity="$opacity\"""")
        print(io, isempty(dash) ? "/>" : """ stroke-dasharray="$dash"/>""")
    end
    tooltip = isempty(node.code) ? title(node) : node.code
    print(io, "<g data-node=\"", i, "\"><title>", svg_escape(isempty(node.submodel) ? tooltip : string(tooltip, " in ", node.submodel)), "</title>")
    node.count > 1 && !boxed && node.kind !== :anonymous && (shape(5, 0.45); shape(2.5, 0.7))
    shape(0, 1)
    if node.kind !== :anonymous
        lines = view_lines(node, boxed)
        for (r, (text, role)) in enumerate(lines)
            svg_text(io, x, y + 4 + 14 * (r - (length(lines) + 1) / 2), text, SVG_TEXT_STYLE[role]...)
        end
    end
    print(io, "</g>")
end

function Base.show(io::IO, ::MIME"image/svg+xml", view::ModelView)
    plan = layout(view, svg_node_size)
    (; sizes, x, y) = plan
    n = svg_number
    boxes = [(box_bounds(x, y, sizes, last(box), box_title(view, box)), box_title(view, box)) for box in plan.boxes]
    points = [p for e in plan.edges for p in e.points]
    left = minimum([x .- first.(sizes) ./ 2; [b[1][1] for b in boxes]; first.(points)]; init = 0.0) - 12
    right = maximum([x .+ first.(sizes) ./ 2; [b[1][3] for b in boxes]; first.(points)]; init = 0.0) + 14
    top = minimum([y .- last.(sizes) ./ 2; [b[1][2] for b in boxes]]; init = 0.0) - 12
    bottom = maximum([y .+ last.(sizes) ./ 2; [b[1][4] for b in boxes]; [last(e.points[1]) + VIEW_ARC for e in plan.edges if e.shape === :arc]]; init = 0.0) + 12
    width, height = n(right - left), n(bottom - top)
    print(io, """<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="$(n(left)) $(n(top)) $width $height" font-family="ui-monospace,SFMono-Regular,Menlo,monospace">""")
    print(io, """<rect x="$(n(left))" y="$(n(top))" width="$width" height="$height" fill="#ffffff"/>""")
    print(io, "<defs>")
    for (id, color) in (("gppl-arrow", "#6e7781"), ("gppl-earlier", "#8250df"))
        print(io, """<marker id="$id" viewBox="0 0 8 8" refX="7" refY="4" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0L8,4L0,8z" fill="$color"/></marker>""")
    end
    print(io, "</defs>")
    for ((l, t, r, b), _) in boxes
        print(io, """<rect x="$(n(l))" y="$(n(t))" width="$(n(r - l))" height="$(n(b - t))" rx="8" fill="#8250df" fill-opacity="0.05" stroke="#8250df" stroke-opacity="0.5"/>""")
    end
    for edge in plan.edges
        style = edge.edge.earlier ? """stroke="#8250df" stroke-dasharray="5 4" marker-end="url(#gppl-earlier)\"""" : """stroke="#6e7781" marker-end="url(#gppl-arrow)\""""
        print(io, """<path data-from="$(edge.edge.from)" data-to="$(edge.edge.to)" d="$(svg_path(edge))" fill="none" $style/>""")
    end
    for edge in plan.edges # the name of each input
        edge.edge.earlier || view.nodes[edge.edge.to].kind !== :factor || svg_edge_label(io, edge)
    end
    for ((l, t, _, _), label) in boxes
        svg_text(io, l + 8, t + 14, label, 10.0, "#8250df"; anchor = "start", halo = true)
    end
    boxed = Set(i for (_, box) in plan.boxes for i in box)
    foreach(((i, node),) -> svg_node(io, i, node, sizes[i], x[i], y[i], i in boxed), enumerate(view.nodes))
    print(io, "</svg>")
end
