# The clusters of the constraints in a `ModelView`. Each factor of the model stores its clusters
# (`VariationalConstraintsFactorizationIndicesKey`). One node of the view stands for many factors, so it has clusters only if
# all these factors have the same clusters. Otherwise it keeps each case with its count, and the picture shows no areas there.

is_mixed(c::FactorClusters) = !isempty(c.cases)
is_cut(c::FactorClusters) = is_mixed(c) || sum(k -> k.count, c.clusters; init = 0) > 1
in_cluster(k::ViewCluster, node, interface) = any(((m, _),) -> m.interface === interface && node in m.nodes, k.members)
cluster_nodes(k::ViewCluster) = Int[v for (m, _) in k.members for v in m.nodes]
cluster_size(k::ViewCluster) = sum(last, k.members; init = 0)

const MIXED_CLUSTERS_TEXT = "The constraints split this statement in some steps and not in others. The picture does not support this yet, so it shows no areas here. The text of the picture lists all cases."

# One pattern of clusters: for each cluster, its `(node, interface)` pairs
const ClusterPattern = Vector{Vector{Tuple{Int, Symbol}}}

# The `FactorClusters` of one factor node of the view. `patterns` has the distinct patterns of its factors, each with the count and
# the indices of these factors.
function factor_clusters(patterns::Vector{Tuple{ClusterPattern, Int, Vector{Any}}})
    # An interface has alternative nodes if no factor has two variables on it
    nodes = Dict{Symbol, Vector{Int}}()
    several = Set{Symbol}()
    for (pattern, _, _) in patterns
        seen = Set{Symbol}()
        for cluster in pattern, (node, interface) in cluster
            interface in seen && push!(several, interface)
            push!(seen, interface)
            list = get!(() -> Int[], nodes, interface)
            node in list || push!(list, node)
        end
    end
    found = find_clusters(((node, interface),) -> ClusterMember(interface in several ? [node] : nodes[interface], interface), patterns)
    is_mixed(found) || return found
    # The alternatives can have different clusters, for example `q(x0, x) = q(x0)q(x)` with `x0` in place of `x[t - 1]` in the first
    # step. They are different nodes of the view, so the clusters can be the same in each step for each node.
    apart = find_clusters(((node, interface),) -> ClusterMember([node], interface), patterns)
    return is_mixed(apart) ? found : apart
end

function find_clusters(member, patterns)
    cases = ClusterCase[]
    for (pattern, count, indices) in patterns
        clusters = view_clusters([map(member, cluster) for cluster in pattern])
        at = findfirst(c -> c.clusters == clusters, cases)
        isnothing(at) ? push!(cases, ClusterCase(clusters, count, copy(indices))) :
            (cases[at] = ClusterCase(clusters, cases[at].count + count, append!(cases[at].indices, indices)))
    end
    length(cases) == 1 && return FactorClusters(only(cases).clusters, ClusterCase[])
    merged = merge_cases(cases)
    return isnothing(merged) ? FactorClusters(ViewCluster[], cases) : FactorClusters(merged, ClusterCase[])
end

Base.:(==)(a::ViewCluster, b::ViewCluster) = a.count == b.count && a.members == b.members

function view_clusters(clusters::Vector{Vector{ClusterMember}})
    result = ViewCluster[]
    for cluster in clusters
        members = Pair{ClusterMember, Int}[]
        for m in cluster
            at = findfirst(p -> first(p) == m, members)
            isnothing(at) ? push!(members, m => 1) : (members[at] = m => last(members[at]) + 1)
        end
        at = findfirst(k -> k.members == members, result)
        isnothing(at) ? push!(result, ViewCluster(members, 1)) : (result[at] = ViewCluster(members, result[at].count + 1))
    end
    return result
end

# A step can have fewer variables than another one, for example if its input is data. The cases are the same constraint if no pair
# of variables is together in one case and apart in another. Gives the clusters of all the variables, or `nothing`.
function merge_cases(cases::Vector{ClusterCase})
    members = unique(m for case in cases for k in case.clusters for (m, _) in k.members)
    joint, apart = falses(length(members), length(members)), falses(length(members), length(members))
    for case in cases
        where_is = Dict{Int, Vector{Int}}()
        for (c, k) in enumerate(case.clusters)
            for (m, n) in k.members
                i = findfirst(==(m), members)
                push!(get!(() -> Int[], where_is, i), c)
                n > 1 && (joint[i, i] = true)
                k.count > 1 && (apart[i, i] = true)
            end
        end
        for (i, a) in where_is, (j, b) in where_is
            i == j && length(a) == 1 && continue
            isempty(intersect(a, b)) || i == j || (joint[i, j] = true)
            (a == b && length(a) == 1) || (apart[i, j] = true)
        end
    end
    any(joint .& apart) && return nothing
    clusters = Vector{Int}[]
    for i in eachindex(members)
        linked = findall(c -> any(j -> joint[i, j], c), clusters)
        merged = reduce(vcat, clusters[linked]; init = Int[])
        deleteat!(clusters, linked)
        push!(clusters, push!(merged, i))
    end
    any(c -> any(apart[i, j] for i in c, j in c if i != j), clusters) && return nothing
    count_of(f, m) = maximum(f(k, n) for case in cases for k in case.clusters for (x, n) in k.members if x == m)
    return map(sort!(map(sort!, clusters); by = first)) do c
        copies = length(c) == 1 ? count_of((k, _) -> k.count, members[only(c)]) : 1
        ViewCluster([members[i] => count_of((_, n) -> n, members[i]) for i in c], copies)
    end
end

# The areas of the picture: sets of variables that stay joint. `area[i]` is the area of node `i` of the view, and 0 stands for
# no area: data, factors, and variables with clusters that are not the same in each step.
function view_areas(view::ModelView)
    n = length(view.nodes)
    area = zeros(Int, n)
    isempty(view.clusters) && return area, String[]
    parent = collect(1:n)
    root(i) = parent[i] == i ? i : (parent[i] = root(parent[i]))
    unite!(i, j) = (parent[root(i)] = root(j))
    for c in values(view.clusters), k in c.clusters
        members = cluster_nodes(k)
        # The alternatives of one interface are one variable of the step, so they are together only with a companion
        length(k.members) > 1 && foreach(v -> unite!(v, first(members)), members)
    end
    # `x[t - 1]` is `x[t]` of the step before. They are one area if the step keeps them together.
    for e in view.edges
        e.earlier && any(o -> o.earlier && o.to == e.to && root(o.from) == root(e.to), view.edges) && unite!(e.from, e.to)
    end
    hidden = Set{Int}()
    for c in values(view.clusters)
        is_mixed(c) || continue
        # A variable that is alone in each case, such as a parameter, keeps its area
        alone(m) = all(case -> all(k -> length(k.members) == 1 && last(only(k.members)) == 1 || all(p -> first(p) != m, k.members), case.clusters), c.cases)
        for case in c.cases, k in case.clusters, (m, _) in k.members
            alone(m) || foreach(v -> push!(hidden, root(v)), m.nodes)
        end
    end
    # An earlier step has no area if its variable has none
    for e in view.edges
        e.earlier && (root(e.from) in hidden || root(e.to) in hidden) && push!(hidden, root(e.from), root(e.to))
    end
    # The areas of the same variables have the same color, for example of `x[1]` and `x[t]` that are apart
    function name(i)
        source = findlast(e -> e.earlier && e.to == i, view.edges)
        node = view.nodes[isnothing(source) ? i : view.edges[source].from]
        return (node.submodel, first(split(title(node), '[')))
    end
    colors = String[]
    names = Dict{Any, Int}()
    areas = Dict{Int, Int}()
    for i in 1:n
        view.nodes[i].kind in (:random, :anonymous, :earlier) && !(root(i) in hidden) || continue
        area[i] = get!(areas, root(i)) do
            named = [j for j in 1:n if root(j) == root(i) && view.nodes[j].kind in (:random, :earlier)]
            key = isempty(named) ? (:anonymous, root(i)) : name(first(named))
            push!(colors, AREA_COLORS[mod1(get!(names, key, length(names) + 1), length(AREA_COLORS))])
            length(colors)
        end
    end
    return area, colors
end

# The text of a cluster: `{x[t], x[t - 1]}`, and `{m[k]} × 2` for two clusters
function cluster_text(view::ModelView, k::ViewCluster)
    inside = join((string(join((variable_text(view, v) for v in m.nodes), " or "), n > 1 ? " × $n" : "") for (m, n) in k.members), ", ")
    return string("{", inside, "}", k.count > 1 ? " × $(k.count)" : "")
end
cluster_text(view::ModelView, clusters::Vector{ViewCluster}) = join((cluster_text(view, k) for k in clusters), " ")

# The result of a nested call has no name, so its text is the call: `*(…)`
function variable_text(view::ModelView, i)
    node = view.nodes[i]
    node.kind === :anonymous || return has_loop_label(node) || node.kind === :earlier ? node.label : title(node)
    maker = findfirst(e -> e.to == i && !e.earlier, view.edges)
    return isnothing(maker) ? "…" : string(title(view.nodes[view.edges[maker].from]), "(…)")
end

# The lines of a factor for the list in the terminal
function cluster_lines(view::ModelView, factor::Int)
    haskey(view.clusters, factor) || return String[]
    c = view.clusters[factor]
    is_mixed(c) || return sum(k -> k.count * cluster_size(k), c.clusters; init = 0) > 1 ? [cluster_text(view, c.clusters)] : String[]
    return [string("× ", case.count, isempty(case.indices) ? "" : string(" ", index_text(case.indices)), "   ", cluster_text(view, case.clusters)) for case in c.cases]
end
