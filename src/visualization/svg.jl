# The SVG renderer of a `ModelView`, without dependencies and without JavaScript, so that the picture shows in Pluto, Jupyter,
# VS Code, and static pages.

# XML does not allow most control characters, also not escaped
is_xml_character(c::Char) = isvalid(c) && (c >= ' ' || c in ('\t', '\n', '\r')) && !(c in ('\ufffe', '\uffff'))
svg_escape(x) = replace(map(c -> is_xml_character(c) ? c : '\ufffd', string(x)), "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", "\"" => "&quot;")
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

const SVG_LINK_COLOR = "#1a7f37"
const SVG_MARK_COLOR = (error = "#cf222e", warning = "#bf8700", info = "#0969da")

# The path of each link. It leaves the picture on the side with fewer nodes in the way. Links between the same rows share a
# side, so their turns have different positions. `svg_link_texts` gives each text its own line.
# Links with the same start and the same text share the text.
# The height of each text: next to the middle of its link, and at least one line from the other texts of its side
function svg_link_texts(links)
    heights = Float64[link.middle for link in links]
    for side in (-1, 1)
        previous = -Inf
        for k in sort([k for k in eachindex(links) if links[k].side == side && !isempty(links[k].text)]; by = k -> heights[k])
            previous = heights[k] = max(heights[k], previous + 15)
        end
    end
    return heights
end

function svg_links(view::ModelView, plan::ViewLayout, left, right)
    x, y, sizes = plan.x, plan.y, plan.sizes
    blocked(i, side) = count(j -> j != i && side * (x[j] - x[i]) > 0 && abs(y[j] - y[i]) < (sizes[i][2] + sizes[j][2]) / 2, eachindex(x))
    side_of(link) = (cost(side) = blocked(link.from, side) + blocked(link.to, side); cost(-1) < cost(1) ? -1 : 1)
    sides = map(side_of, view.links)
    # The nearest target first, so that the links of one side do not cross
    order = sortperm(collect(eachindex(view.links)); by = k -> (sides[k], -sides[k] * x[view.links[k].to]))
    used = Dict(-1 => 0, 1 => 0)
    texts = Set{Tuple{Int, String}}()
    return map(order) do k
        link, side = view.links[k], sides[k]
        a, b = link.from, link.to
        used[side] += 1
        text = (a, link.label) in texts ? "" : link.label
        push!(texts, (a, link.label))
        # The link enters from above if another node is between the target and the side
        above = blocked(b, side) > 0
        xa, ya = x[a] + side * sizes[a][1] / 2, y[a]
        xb, yb = above ? (x[b], y[b] - sizes[b][2] / 2 - 2) : (x[b] + side * (sizes[b][1] / 2 + 2), y[b])
        turn = (side == 1 ? right : left) + side * 16.0 * used[side]
        top = above ? yb - 10 - 8 * used[side] : yb
        r = 8.0
        n = svg_number
        path = string("M", n(xa), ",", n(ya), "H", n(turn - side * r), "Q", n(turn), ",", n(ya), " ", n(turn), ",", n(ya - sign(ya - top) * r),
            "V", n(top + sign(ya - top) * r), "Q", n(turn), ",", n(top), " ", n(turn - side * r), ",", n(top), "H", n(above ? xb + side * r : xb),
            above ? string("Q", n(xb), ",", n(top), " ", n(xb), ",", n(top + r), "V", n(yb)) : "")
        (; link, side, text, turn, top, middle = (ya + top) / 2, path)
    end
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

# Points on the path of an edge, as `svg_path` draws it
function edge_samples(edge::LayoutEdge)
    curve(a, b, c, d, s) = @. (1 - s)^3 * a + 3 * (1 - s)^2 * s * b + 3 * (1 - s) * s^2 * c + s^3 * d
    steps = range(0, 1, 25)
    samples = Tuple{Float64, Float64}[]
    for (p, q) in zip(edge.points, Iterators.drop(edge.points, 1))
        middle = edge.shape === :arc ? max(p[2], q[2]) + VIEW_ARC : (p[2] + q[2]) / 2
        b, c = edge.shape === :right ? (p, q) : ((p[1], middle), (q[1], middle))
        append!(samples, (curve(p, b, c, q, s) for s in steps))
    end
    return samples
end

# The place of the title of a loop: the corner of its box that the smallest number of edges cross, the top left corner first.
# A title at the bottom makes the box higher.
function svg_box_title((l, t, r, b), label, edges)
    width = 6.1 * textwidth(label)
    corners = [(l + 8, t + 14, b), (r - 8 - width, t + 14, b), (l + 8, b + 8, b + 14), (r - 8 - width, b + 8, b + 14)]
    crossed((x, y, _)) = count(samples -> any(p -> x - 3 < p[1] < x + width + 3 && y - 11 < p[2] < y + 4, samples), edges)
    x, y, bottom = argmin(crossed, corners)
    return (; bounds = (l, t, r, bottom), label, x, y)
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
    samples = map(edge_samples, plan.edges)
    boxes = [svg_box_title(box_bounds(x, y, sizes, last(box), box_title(view, box)), box_title(view, box), samples) for box in plan.boxes]
    points = [p for e in plan.edges for p in e.points]
    # The picture starts at its content. An empty view has a small empty picture.
    lefts, rights = [x .- first.(sizes) ./ 2; [b.bounds[1] for b in boxes]; first.(points)], [x .+ first.(sizes) ./ 2; [b.bounds[3] for b in boxes]; first.(points)]
    tops = [y .- last.(sizes) ./ 2; [b.bounds[2] for b in boxes]]
    bottoms = [y .+ last.(sizes) ./ 2; [b.bounds[4] for b in boxes]; [last(e.points[1]) + VIEW_ARC for e in plan.edges if e.shape === :arc]]
    left, right = isempty(lefts) ? (0.0, 0.0) : (minimum(lefts) - 12, maximum(rights) + 14)
    top, bottom = isempty(tops) ? (0.0, 0.0) : (minimum(tops) - 12, maximum(bottoms) + 12)
    links = svg_links(view, plan, left, right)
    heights = svg_link_texts(links)
    # The texts are outside all the links of their side
    outside = Dict(side => side * maximum((side * link.turn for link in links if link.side == side); init = -Inf) for side in (-1, 1))
    for link in links
        reach = outside[link.side] + link.side * (8 + 6.5 * textwidth(link.text))
        left, right = min(left, reach), max(right, reach)
        top = min(top, link.top - 12)
    end
    bottom = max(bottom, maximum(heights; init = -Inf) + 12)
    width, height = n(right - left), n(bottom - top)
    print(io, """<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="$(n(left)) $(n(top)) $width $height" font-family="ui-monospace,SFMono-Regular,Menlo,monospace">""")
    print(io, """<rect x="$(n(left))" y="$(n(top))" width="$width" height="$height" fill="#ffffff"/>""")
    print(io, "<defs>")
    for (id, color) in (("gppl-arrow", "#6e7781"), ("gppl-earlier", "#8250df"), ("gppl-link", SVG_LINK_COLOR))
        print(io, """<marker id="$id" viewBox="0 0 8 8" refX="7" refY="4" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0L8,4L0,8z" fill="$color"/></marker>""")
    end
    print(io, "</defs>")
    for (l, t, r, b) in (box.bounds for box in boxes)
        print(io, """<rect x="$(n(l))" y="$(n(t))" width="$(n(r - l))" height="$(n(b - t))" rx="8" fill="#8250df" fill-opacity="0.05" stroke="#8250df" stroke-opacity="0.5"/>""")
    end
    for edge in plan.edges
        style = edge.edge.earlier ? """stroke="#8250df" stroke-dasharray="5 4" marker-end="url(#gppl-earlier)\"""" : """stroke="#6e7781" marker-end="url(#gppl-arrow)\""""
        print(io, """<path data-from="$(edge.edge.from)" data-to="$(edge.edge.to)" d="$(svg_path(edge))" fill="none" $style/>""")
    end
    for edge in plan.edges # the name of each input
        edge.edge.earlier || view.nodes[edge.edge.to].kind !== :factor || svg_edge_label(io, edge)
    end
    for box in boxes
        svg_text(io, box.x, box.y, box.label, 10.0, "#8250df"; anchor = "start", halo = true)
    end
    boxed = Set(i for (_, box) in plan.boxes for i in box)
    foreach(((i, node),) -> svg_node(io, i, node, sizes[i], x[i], y[i], i in boxed), enumerate(view.nodes))
    for (link, height) in zip(links, heights)
        print(io, """<path data-from="$(link.link.from)" data-to="$(link.link.to)" d="$(link.path)" fill="none" stroke="$SVG_LINK_COLOR" stroke-width="1.4" stroke-dasharray="7 3" marker-end="url(#gppl-link)"/>""")
        isempty(link.text) || svg_text(io, outside[link.side] + 6 * link.side, height + 3, link.text, 10.5, SVG_LINK_COLOR; anchor = link.side == 1 ? "start" : "end", halo = true)
    end
    for i in unique(first.(view.marks))
        marks = [last(mark) for mark in view.marks if first(mark) == i]
        severity = first(s for s in (:error, :warning, :info) if any(mark -> mark.severity === s, marks))
        svg_mark(io, SVG_MARK_COLOR[severity], join((mark.text for mark in marks), "\n"), sizes[i], x[i], y[i], view.nodes[i].kind === :factor)
    end
    print(io, "</svg>")
end

# A frame around a marked node, with a badge. The text shows when the mouse is on the badge.
function svg_mark(io, color, text, (width, height), x, y, square)
    n = svg_number
    w, h = width + 8, height + 8
    print(io, """<rect x="$(n(x - w / 2))" y="$(n(y - h / 2))" width="$(n(w))" height="$(n(h))" rx="$(square ? "7" : n(h / 2))" fill="none" stroke="$color" stroke-width="2" pointer-events="none"/>""")
    print(io, "<g data-mark=\"\"><title>", svg_escape(text), """</title><circle cx="$(n(x + w / 2 - 3))" cy="$(n(y - h / 2 + 3))" r="7.5" fill="$color"/>""")
    svg_text(io, x + w / 2 - 3, y - h / 2 + 7, "!", 11.0, "#ffffff")
    print(io, "</g>")
end
