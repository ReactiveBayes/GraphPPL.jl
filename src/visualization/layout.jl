# The layout of a `ModelView`: positions for the nodes, the edges, and the boxes. It does not know the output format.
#
# The layers go from the top to the bottom, in the direction of the generative model. Time goes from the left to the right:
# the nodes from `x[t - 1]` to `x[t]` are one row, in one layer, and the first step `x[1]` is at the left end of the row.

const VIEW_LAYER_GAP = 60.0
const VIEW_NODE_GAP = 26.0
const VIEW_ROW_GAP = 40.0
const VIEW_ARC = 34.0
const VIEW_BOX_PAD = 14.0
const VIEW_TAG_GAP = 20.0

struct LayoutEdge
    edge::ViewEdge
    shape::Symbol                           # :down, :right (two neighbors in a row), or :arc (under a row)
    points::Vector{Tuple{Float64, Float64}} # from `edge.from` to `edge.to`
end

"""
    ViewLayout

The positions and the sizes of the nodes of a [`ModelView`](@ref), the points of its edges, its loop boxes, and the place (x, y, width, height) of the tag of each node. A node without notes has a tag of width 0. Made by [`layout`](@ref).
"""
struct ViewLayout
    sizes::Vector{Tuple{Float64, Float64}}
    x::Vector{Float64}
    y::Vector{Float64}
    edges::Vector{LayoutEdge}
    boxes::Vector{Pair{Vector{String}, Vector{Int}}}
    tags::Vector{NTuple{4, Float64}}
end

# The distances from the center of a node to the left, top, right, and bottom end of the node with its tag
const NodeExtent = @NamedTuple{left::Float64, top::Float64, right::Float64, bottom::Float64}

# The tag is at the right of its node. In a row, the arrow to the next node is there, and the tag is above the arrow.
function node_extent((width, height), (w, h), raised)
    w == 0 && return NodeExtent((width / 2, height / 2, width / 2, height / 2))
    raised && return NodeExtent((width / 2, max(height / 2, VIEW_TAG_GAP + h), width / 2 + VIEW_TAG_GAP + w + 12 - VIEW_ROW_GAP, height / 2))
    return NodeExtent((width / 2, max(height, h) / 2, width / 2 + VIEW_TAG_GAP + w, max(height, h) / 2))
end
function tag_extent((width, height), x, y, (tx, ty, w, h))
    w == 0 && return NodeExtent((width / 2, height / 2, width / 2, height / 2))
    return NodeExtent((width / 2, max(height / 2, y - ty + h / 2), tx + w / 2 - x, max(height / 2, ty + h / 2 - y)))
end
tag_place(x, y, (width, _), (w, h), raised) = (x + width / 2 + VIEW_TAG_GAP + w / 2, raised ? y - VIEW_TAG_GAP - h / 2 : y, w, h)

# The rows of time: `[x[1], x[t - 1], ..., x[t]]`
function time_rows(view::ModelView)
    nodes, edges = view.nodes, view.edges
    rows = Vector{Int}[]
    used = Set{Int}()
    for e in edges
        e.earlier && nodes[e.from].loops == nodes[e.to].loops || continue
        at = findfirst(row -> e.from in row, rows)
        if !isnothing(at) # one more earlier step of the same variable
            e.to in used || (pushfirst!(rows[at], e.to); push!(used, e.to))
            continue
        end
        path = shortest_path(view, e.to, e.from, used)
        isnothing(path) || (push!(rows, path); union!(used, path))
    end
    for row in rows, e in reverse(edges)
        e.earlier && e.to in row && isempty(nodes[e.from].loops) && !(e.from in used) || continue
        pushfirst!(row, e.from)
        push!(used, e.from)
    end
    return rows
end

# The shortest path in the loop from `a` to `b`, not through the nodes in `used`
function shortest_path(view, a, b, used)
    (a in used || b in used) && return nothing
    previous = Dict(a => a)
    queue = [a]
    while !isempty(queue)
        v = popfirst!(queue)
        if v == b
            path = [b]
            while path[1] != a
                pushfirst!(path, previous[path[1]])
            end
            return path
        end
        for e in view.edges
            e.from == v && !e.earlier && !haskey(previous, e.to) && !(e.to in used) || continue
            view.nodes[e.to].loops == view.nodes[a].loops || continue
            previous[e.to] = v
            push!(queue, e.to)
        end
    end
    return nothing
end

# Reverses the links that close a cycle (depth-first search). `order` is the sequence of the start vertices.
function acyclic_links(n, links, order)
    out = [Int[] for _ in 1:n]
    foreach(((k, (a, _)),) -> push!(out[a], k), enumerate(links))
    state = zeros(Int, n)
    reversed = falses(length(links))
    function visit(v)
        state[v] = 1
        for k in out[v]
            w = links[k][2]
            state[w] == 1 ? (reversed[k] = true) : state[w] == 0 && visit(w)
        end
        return state[v] = 2
    end
    foreach(v -> state[v] == 0 && visit(v), order)
    return [reversed[k] ? (b, a) : (a, b) for (k, (a, b)) in enumerate(links)], reversed
end

# The bounds (left, top, right, bottom) of the box of a loop
function box_bounds(x, y, extents, box, label)
    left = minimum(x[i] - extents[i].left for i in box) - VIEW_BOX_PAD
    right = maximum(x[i] + extents[i].right for i in box) + VIEW_BOX_PAD
    top = minimum(y[i] - extents[i].top for i in box) - 42
    bottom = maximum(y[i] + extents[i].bottom for i in box) + 14
    return (left, top, max(right, left + 6.4 * length(label) + 16), bottom)
end

"""
    layout(view::ModelView, node_size, tag_size = node -> (0.0, 0.0))

The [`ViewLayout`](@ref) of the view. `node_size(node, boxed)` gives the width and the height of a node. A node is `boxed` if it is
in the box of a loop. `tag_size(node)` gives the size of the tag with the notes of a node, and the layout keeps this space free.
"""
function layout(view::ModelView, node_size, tag_size = node -> (0.0, 0.0))
    rows = time_rows(view)
    # A box is kept only if no other node is in it. Without its box, a node has more text, so make the layout again.
    boxes = loop_boxes(view)
    while true
        result = layout(view, node_size, tag_size, rows, boxes)
        length(result.boxes) == length(boxes) && return result
        boxes = result.boxes
    end
    return
end

# The width that the name of an input needs next to the names of the other inputs
input_width(view, e::ViewEdge) = !e.earlier && view.nodes[e.to].kind === :factor ? 6.1 * textwidth(string(e.interface)) + 8 : 8.0

function layout(view::ModelView, node_size, tag_size, rows, boxes)
    n = length(view.nodes)
    boxed = Set(i for (_, box) in boxes for i in box)
    sizes = Tuple{Float64, Float64}[node_size(node, i in boxed) for (i, node) in enumerate(view.nodes)]
    # A factor is wide enough for the names of its inputs
    for (i, node) in enumerate(view.nodes)
        node.kind === :factor || continue
        needed = sum(e -> input_width(view, e), Iterators.filter(e -> e.to == i, view.edges); init = 0.0)
        sizes[i] = (max(sizes[i][1], needed + 16), sizes[i][2])
    end

    tag_sizes = Tuple{Float64, Float64}[isempty(node.notes) ? (0.0, 0.0) : tag_size(node) for node in view.nodes]
    raised = falses(n)
    foreach(row -> raised[row[1:(end - 1)]] .= true, rows)
    extents = NodeExtent[node_extent(sizes[i], tag_sizes[i], raised[i]) for i in 1:n]

    # A unit is a row or a single node. `offset` is the position of a node in its unit.
    unit, offset = zeros(Int, n), zeros(n)
    units = Vector{Int}[]
    widths = Float64[]
    in_row = Set(v for row in rows for v in row)
    for members in [rows; [[v] for v in 1:n if !(v in in_row)]]
        push!(units, members)
        at = 0.0
        for (k, v) in enumerate(members)
            k > 1 && (at += (v in boxed) != (members[k - 1] in boxed) ? VIEW_ROW_GAP + VIEW_BOX_PAD : VIEW_ROW_GAP)
            offset[v] = at + extents[v].left
            at += extents[v].left + max(extents[v].right, sizes[v][1] / 2)
            unit[v] = length(units)
        end
        foreach(v -> offset[v] -= at / 2, members)
        push!(widths, at)
    end
    nunits = length(units)

    # The layers of the units. The steps between the layers are the edges between different units.
    crossing = [k for (k, e) in enumerate(view.edges) if unit[e.from] != unit[e.to]]
    links = [(unit[view.edges[k].from], unit[view.edges[k].to]) for k in crossing]
    has_input = Set(last.(links))
    to_row = Set(a for (a, b) in links if length(units[b]) > 1)
    links, reversed = acyclic_links(nunits, links, sort(1:nunits; by = u -> (u in has_input, u in to_row, first(units[u]))))
    layer = ones(Int, nunits)
    for _ in 1:nunits, (a, b) in links
        layer[b] = max(layer[b], layer[a] + 1)
    end
    for u in 1:nunits # a source is directly above its first user
        users = [layer[b] for (a, b) in links if a == u]
        any(l -> l[2] == u, links) || isempty(users) || (layer[u] = minimum(users) - 1)
    end

    # A long edge goes through a dummy unit in each layer. A chain has (unit, offset in the unit) from the top to the bottom.
    chains = Vector{Tuple{Int, Float64}}[]
    dummy_ends = Dict{Int, Tuple{Int, Int}}()
    for (k, (a, b)) in zip(crossing, links)
        e = view.edges[k]
        top, bottom = unit[e.from] == a ? (e.from, e.to) : (e.to, e.from)
        chain = [(a, offset[top])]
        for l in (layer[a] + 1):(layer[b] - 1)
            push!(widths, 8.0)
            push!(layer, l)
            push!(chain, (length(widths), 0.0))
            dummy_ends[length(widths)] = (top, bottom)
        end
        push!(chains, push!(chain, (b, offset[bottom])))
    end
    m = length(widths)
    X = zeros(m)
    up, down = [Tuple{Int, Float64}[] for _ in 1:m], [Tuple{Int, Float64}[] for _ in 1:m]
    for chain in chains, k in 2:length(chain)
        (a, oa), (b, ob) = chain[k - 1], chain[k]
        push!(down[a], (b, ob - oa))
        push!(up[b], (a, oa - ob))
    end
    wanted(u, sides...) = (all = reduce(vcat, (s[u] for s in sides)); isempty(all) ? X[u] : sum(X[w] + d for (w, d) in all) / length(all))
    layers = [findall(==(l), layer) for l in 1:maximum(layer; init = 0)]
    for l in layers
        at = 0.0
        for u in l
            X[u] = at + widths[u] / 2
            at += widths[u] + VIEW_NODE_GAP
        end
    end
    for sweep in 1:24, l in (isodd(sweep) ? layers : reverse(layers))
        target = Dict(u => wanted(u, isodd(sweep) ? up : down) for u in l)
        sweep <= 16 && sort!(l; by = u -> target[u], alg = MergeSort)
        # Place from the left without overlap, and then move the layer to the mean of the wanted positions
        at = -Inf
        for u in l
            X[u] = max(target[u], at + widths[u] / 2)
            at = X[u] + widths[u] / 2 + VIEW_NODE_GAP
        end
        shift = isempty(l) ? 0.0 : sum(target[u] - X[u] for u in l) / length(l)
        foreach(u -> X[u] += shift, l)
    end

    # The boxes: first move the boxes apart, and then move the other units out of each box.
    unit_box = zeros(Int, m)
    for (b, (_, box)) in enumerate(boxes), v in box
        unit_box[unit[v]] = b
    end
    for (d, (a, b)) in dummy_ends # an edge between two nodes of a box stays in the box
        box = findfirst(p -> a in last(p) && b in last(p), boxes)
        isnothing(box) || (unit_box[d] = box)
    end
    labels = [box_title(view, box) for box in boxes]
    function sides(b)
        box = last(boxes[b])
        left = minimum(X[unit[v]] + offset[v] - sizes[v][1] / 2 for v in box)
        right = maximum(X[unit[v]] + offset[v] + extents[v].right for v in box)
        for d in (nunits + 1):m
            unit_box[d] == b && ((left, right) = (min(left, X[d] - 4), max(right, X[d] + 4)))
        end
        left -= VIEW_BOX_PAD
        return left, max(right + VIEW_BOX_PAD, left + 6.4 * length(labels[b]) + 16)
    end
    span(b) = extrema(layer[unit[v]] for v in last(boxes[b]))
    meet(b, c) = max(first(span(b)), first(span(c))) <= min(last(span(b)), last(span(c)))
    order = sort(eachindex(boxes); by = b -> sum(sides(b)))
    for (k, c) in enumerate(order), b in order[1:(k - 1)]
        meet(b, c) || continue
        shift = last(sides(b)) + VIEW_NODE_GAP - first(sides(c))
        shift > 0 && foreach(u -> unit_box[u] == c && (X[u] += shift), 1:m)
    end
    for _ in 1:3, b in eachindex(boxes)
        left, right = sides(b)
        for v in 1:n # the first step of a row is at the left of the box
            unit_box[unit[v]] == b && !(v in last(boxes[b])) || continue
            limit = left - 12 - extents[v].right
            X[unit[v]] + offset[v] > limit && (offset[v] = limit - X[unit[v]])
        end
        near(u) = begin
            xs = Float64[]
            for (c, chain) in enumerate(chains), k in eachindex(chain)
                chain[k][1] == u || continue
                k > 1 && push!(xs, chain_x(X, offset, view.edges[crossing[c]], reversed[c], chain, k - 1))
                k < length(chain) && push!(xs, chain_x(X, offset, view.edges[crossing[c]], reversed[c], chain, k + 1))
            end
            # The node, and not the node with its tag, is near its neighbors
            isempty(xs) ? X[u] : sum(xs) / length(xs) - (u <= nunits && length(units[u]) == 1 ? offset[only(units[u])] : 0.0)
        end
        for l in first(span(b)):last(span(b))
            outside = sort!([(near(u), u) for u in layers[l] if unit_box[u] != b])
            inner = [X[unit[v]] + offset[v] - sizes[v][1] / 2 for v in 1:n if layer[unit[v]] == l && unit_box[unit[v]] == b]
            at = min(left, minimum(inner; init = left)) - 12
            for (x, u) in reverse(filter(p -> first(p) < (left + right) / 2, outside))
                X[u] = min(x, at - widths[u] / 2)
                at = X[u] - widths[u] / 2 - 14
            end
            at = right + 12
            for (x, u) in filter(p -> first(p) >= (left + right) / 2, outside)
                X[u] = max(x, at + widths[u] / 2)
                at = X[u] + widths[u] / 2 + 14
            end
        end
    end

    x = [X[unit[v]] + offset[v] for v in 1:n]
    y = zeros(n)
    Y = zeros(m)
    # The top and the bottom of the layer of a unit, if the layer has a tag: an arrow is straight there
    straight = Vector{Union{Nothing, Tuple{Float64, Float64}}}(nothing, m)
    at = 0.0
    arcs = Set(layer[unit[e.from]] for e in view.edges if is_arc(units, unit, e))
    for (l, us) in enumerate(layers)
        above = maximum((extents[v].top for u in us if u <= nunits for v in units[u]); init = 0.0)
        below = maximum((extents[v].bottom for u in us if u <= nunits for v in units[u]); init = 0.0)
        foreach(u -> Y[u] = at + above, us)
        any(tag_sizes[v][1] > 0 for u in us if u <= nunits for v in units[u]) && foreach(u -> straight[u] = (at, at + above + below), us)
        at += above + below + VIEW_LAYER_GAP + (isempty(view.clusters) ? 0 : 20) + (l in arcs ? 20 : 0) # the areas need space
    end
    foreach(v -> y[v] = Y[unit[v]], 1:n)

    kept = filter(eachindex(boxes)) do b
        l, t, r, d = box_bounds(x, y, extents, last(boxes[b]), labels[b])
        clear(i) = i in last(boxes[b]) || x[i] + extents[i].right < l || x[i] - extents[i].left > r || y[i] + extents[i].bottom < t || y[i] - extents[i].top > d
        all(clear, 1:n)
    end
    return ViewLayout(sizes, x, y, route(view, sizes, x, y, X, Y, straight, units, unit, crossing, chains, reversed), boxes[kept], [tag_place(x[i], y[i], sizes[i], tag_sizes[i], raised[i]) for i in 1:n])
end

# The x of element `k` of a chain. The first and the last element are nodes, which have the current offset in their row.
function chain_x(X, offset, edge, reversed, chain, k)
    1 < k < length(chain) && return X[chain[k][1]]
    v = (k == 1) != reversed ? edge.from : edge.to
    return X[chain[k][1]] + offset[v]
end

place_in_row(units, unit, v) = findfirst(==(v), units[unit[v]])
is_arc(units, unit, e) = unit[e.from] == unit[e.to] && place_in_row(units, unit, e.to) != place_in_row(units, unit, e.from) + 1

function route(view, sizes, x, y, X, Y, straight, units, unit, crossing, chains, reversed)
    # The ends of the edges at the top (1) and the bottom (2) of each node, in the sequence of the nodes that they go to
    ends = Dict{Tuple{Int, Int}, Vector{Tuple{Float64, Int, Int}}}()
    add!(v, side, toward, k, which) = push!(get!(() -> Tuple{Float64, Int, Int}[], ends, (v, side)), (toward, k, which))
    chain_of = Dict(k => c for (c, k) in enumerate(crossing))
    for (k, e) in enumerate(view.edges)
        if haskey(chain_of, k)
            c = chain_of[k]
            chain = chains[c]
            top, bottom = reversed[c] ? (e.to, e.from) : (e.from, e.to)
            add!(top, 2, length(chain) == 2 ? x[bottom] : X[chain[2][1]], k, 1)
            add!(bottom, 1, length(chain) == 2 ? x[top] : X[chain[end - 1][1]], k, 2)
        elseif is_arc(units, unit, e)
            add!(e.from, 2, x[e.to], k, 1)
            add!(e.to, 2, x[e.from], k, 2)
        end
    end
    port = Dict{Tuple{Int, Int}, Float64}()
    for ((v, _), list) in ends
        sort!(list)
        # Each edge has 28 units, or more for a long name. If the node is too small, the names keep their space.
        least = [which == 2 ? input_width(view, view.edges[k]) : 8.0 for (_, k, which) in list]
        extra = max.(28.0 .- least, 0.0)
        room = sizes[v][1] - 16 - sum(least)
        slots = room >= sum(extra) ? least .+ extra : least .+ extra .* (max(room, 0.0) / sum(extra))
        at = x[v] - sum(slots) / 2
        for ((_, k, which), slot) in zip(list, slots)
            port[(k, which)] = at + slot / 2
            at += slot
        end
    end
    return map(collect(enumerate(view.edges))) do (k, e)
        if haskey(chain_of, k)
            c = chain_of[k]
            top, bottom = reversed[c] ? (e.to, e.from) : (e.from, e.to)
            points = [(port[(k, 1)], y[top] + sizes[top][2] / 2)]
            leave, enter = straight[unit[top]], straight[unit[bottom]]
            isnothing(leave) || leave[2] <= points[1][2] || push!(points, (port[(k, 1)], leave[2]))
            for (u, _) in chains[c][2:(end - 1)]
                isnothing(straight[u]) ? push!(points, (X[u], Y[u])) : append!(points, ((X[u], at) for at in straight[u]))
            end
            finish = (port[(k, 2)], y[bottom] - sizes[bottom][2] / 2)
            isnothing(enter) || enter[1] >= finish[2] || push!(points, (port[(k, 2)], enter[1]))
            push!(points, finish)
            return LayoutEdge(e, :down, reversed[c] ? reverse(points) : points)
        elseif is_arc(units, unit, e)
            return LayoutEdge(e, :arc, [(port[(k, 1)], y[e.from] + sizes[e.from][2] / 2), (port[(k, 2)], y[e.to] + sizes[e.to][2] / 2)])
        end
        return LayoutEdge(e, :right, [(x[e.from] + sizes[e.from][1] / 2, y[e.from]), (x[e.to] - sizes[e.to][1] / 2, y[e.to])])
    end
end
