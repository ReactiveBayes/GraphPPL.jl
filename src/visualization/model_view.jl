# The model view: what to draw, without how to draw it (decision 0019). Plain data, made from the public reads.
#
# Nodes that the same statement creates (in the same place of the tree of submodels) are one group. A loop is drawn as one
# step: a variable group is the variables that one statement makes, so `x[1]` and `x[t]` are different nodes. If a step uses a
# variable of an earlier step, the view has a node for it, `x[t - 1]`, with a dashed edge from `x[t]`. Thus the view has no
# hidden recursion.

mutable struct ViewNode
    const kind::Symbol          # :random, :data, :anonymous, :factor, or :earlier (a variable of an earlier step of the loop)
    label::String
    const submodel::String      # names of the submodels, from the outside to the inside
    loops::Vector{String}
    code::String
    count::Int
    const indices::Vector{Any}
    const constants::Vector{Pair{Symbol, Any}}
end

struct ViewEdge
    from::Int
    to::Int
    interface::Symbol
    earlier::Bool               # from a variable to its `:earlier` node
end

# An arrow that is not an edge of the graph, for example an update between two inference steps
struct ViewLink
    from::Int
    to::Int
    label::String
end

struct ViewMark
    severity::Symbol            # :error, :warning, or :info
    text::String
end

"""
    ModelView

A summary of a model for drawing. Repeated nodes are one node with a count, and constants are part of the factor that uses them.
Make it with [`model_view`](@ref). An inference package can add its own information with [`add_link!`](@ref) and [`add_mark!`](@ref).
"""
struct ModelView
    nodes::Vector{ViewNode}
    edges::Vector{ViewEdge}
    links::Vector{ViewLink}
    marks::Vector{Pair{Int, ViewMark}}
    variables::Vector{Int}      # the view node of each variable of the model, 0 for a constant
    factors::Vector{Int}        # the view node of each factor of the model
end

"""
    view_node(view::ModelView, label)

The number of the node in `view.nodes` that shows the variable or the factor `label` of the model, or `nothing` for a constant.
"""
view_node(view::ModelView, label::VariableNodeLabel) = positive(view.variables[node_number(label)])
view_node(view::ModelView, label::FactorNodeLabel) = positive(view.factors[node_number(label)])
positive(i) = i == 0 ? nothing : i

"""
    add_link!(view::ModelView, from, to, label)

Adds an arrow from the node `from` to the node `to` with a text. It is not an edge of the graph and does not change the layout.
`from` and `to` are labels of the model, names of variables such as `:θ`, or numbers from [`view_node`](@ref). Returns `view`.
"""
function add_link!(view::ModelView, from, to, label)
    link = ViewLink(node_index(view, from), node_index(view, to), string(label))
    link in view.links || push!(view.links, link)
    return view
end

"""
    add_mark!(view::ModelView, node, text; severity = :error)

Marks a node of the picture and gives it a text. `node` is a label of the model, the name of a variable, or a number from [`view_node`](@ref). `severity` is `:error`, `:warning`, or `:info`. Returns `view`.
"""
function add_mark!(view::ModelView, node, text; severity::Symbol = :error)
    severity in (:error, :warning, :info) || throw(ArgumentError("the severity of a mark is `:error`, `:warning`, or `:info`, not `:$severity`"))
    mark = node_index(view, node) => ViewMark(severity, string(text))
    mark in view.marks || push!(view.marks, mark)
    return view
end

function node_index(view::ModelView, i::Integer)
    checkbounds(view.nodes, i)
    return Int(i)
end
function node_index(view::ModelView, name::Symbol)
    found = findall(node -> node.kind !== :factor && isempty(node.submodel) && title(node) == string(name), view.nodes)
    isempty(found) && throw(ArgumentError("the picture has no variable `$name`"))
    length(found) == 1 || throw(ArgumentError("the picture has more than one node for `$name`, use the label of a variable"))
    return only(found)
end
function node_index(view::ModelView, label)
    i = view_node(view, label)
    isnothing(i) && throw(ArgumentError("the picture has no node for `$label`, because it is a constant"))
    return i
end

struct DifferentValues end

context_key(::Nothing) = ()
function context_key(context::Context)
    parent = get_parent(context)
    isnothing(parent) && return ()
    options = get_options(context)
    statement = isnothing(options) ? nothing : get(options, :statement, nothing)
    return (context_key(parent)..., (get_functional_form(context), isnothing(statement) ? 0 : statement.id))
end

# The statements of the submodels around a node, from the outside to the inside
function context_statements(context::Context)
    parent = get_parent(context)
    isnothing(parent) && return StatementInfo[]
    options = get_options(context)
    statement = isnothing(options) ? nothing : get(options, :statement, nothing)
    return isnothing(statement) ? context_statements(parent) : push!(context_statements(parent), statement)
end

# The references `name[...]` on one side of a statement
function references(code::String, name::Symbol, side::Symbol)
    e = Meta.parse(code; raise = false)
    e isa Expr && is_statement(e) || return String[]
    found = String[]
    collect_references!(found, side === :left ? e.args[end - 1] : e.args[end], name)
    return unique!(found)
end
collect_references!(found, e, name) = nothing
function collect_references!(found, e::Expr, name)
    e.head === :ref && e.args[1] === name && push!(found, string(e))
    foreach(arg -> collect_references!(found, arg, name), e.args)
end

# The strongly connected component of each vertex (Tarjan)
function components(out::Vector{Vector{Int}})
    n = length(out)
    index, low, component = zeros(Int, n), zeros(Int, n), zeros(Int, n)
    stack = Int[]
    counter = 0
    function visit(v)
        index[v] = low[v] = (counter += 1)
        push!(stack, v)
        for w in out[v]
            index[w] == 0 && visit(w)
            component[w] == 0 && (low[v] = min(low[v], low[w]))
        end
        if low[v] == index[v]
            while true
                w = pop!(stack)
                component[w] = v
                w == v && break
            end
        end
    end
    foreach(v -> index[v] == 0 && visit(v), 1:n)
    return component
end

"""
    model_view(model::Model)

The [`ModelView`](@ref) of `model`.
"""
function model_view(model::Model)
    nodes = ViewNode[]
    groups = Dict{Any, Int}()
    context_keys = IdDict{Context, Any}()
    place(context) = get!(() -> context_key(context), context_keys, context)
    submodel_name(key) = join((string(first(k)) for k in key), " › ")
    statements = Dict{Int, Vector{StatementInfo}}() # of each factor group, the submodels first

    # The groups of the factors. `producer[v]` is the factor group and the step in it that makes the variable `v`.
    nfactors, nvariables = num_factors(model), num_variables(model)
    factor_group, factor_step = zeros(Int, nfactors), zeros(Int, nfactors)
    producer = fill((0, 0), nvariables)
    # The first interface is the output of the factor
    output(factor) = first(variable_neighbors(model, factor))
    function key_of(factor)
        local data = get_factor_data(model, factor)
        local fform = factor_key(get_functional_form(data)) # `x[i] ~ priors[i]` is one group, also if each prior is a different object
        local result = output(factor) # `local`: the function calls itself
        # A nested call: its place in the call around it is a part of the key
        if is_anonymous(get_variable_data(model, result))
            for user in factor_neighbors(model, result)
                user == factor && continue
                return (key_of(user), findfirst(==(result), variable_neighbors(model, user)), fform)
            end
        end
        # Without the statement, the names of the neighbors are the best sign of the same statement.
        local id = has_extra(data, :statement) ? get_extra(data, :statement).id : Tuple(get_name(get_variable_data(model, v)) for v in variable_neighbors(model, factor))
        return (place(get_context(data)), id, fform)
    end
    for factor in get_factors(model)
        isempty(variable_neighbors(model, factor)) && continue
        g = get!(groups, key_of(factor)) do
            data = get_factor_data(model, factor)
            context = get_context(data)
            around = context_statements(context)
            has_extra(data, :statement) && push!(around, get_extra(data, :statement))
            form = get_functional_form(data)
            # An object, such as a prior in `x ~ prior`, has the name of its type, because its text can be long
            name = form isa Union{Function, Type} ? last(split(first(split(get_pretty_name(model, form), '{')), '.')) : string(nameof(typeof(form)))
            loops = String[loop for statement in around for loop in statement.loops]
            code = has_extra(data, :statement) ? last(around).code : ""
            push!(nodes, ViewNode(:factor, name, submodel_name(place(context)), loops, code, 0, [], []))
            statements[length(nodes)] = around
            length(nodes)
        end
        nodes[g].count += 1
        factor_group[node_number(factor)], factor_step[node_number(factor)] = g, nodes[g].count
        out = node_number(output(factor))
        first(producer[out]) == 0 && (producer[out] = (g, nodes[g].count))
    end

    # The groups of the variables
    variable_group = zeros(Int, nvariables)
    for variable in get_variables(model)
        data = get_variable_data(model, variable)
        is_constant(data) && continue
        maker = first(producer[node_number(variable)])
        key = place(get_context(data))
        # A function of data has no factor. It is a data node with the call as its name.
        call = is_data_call(data) ? call_text(model, get_value(data)...) : nothing
        g = get!(groups, (:variable, key, isnothing(call) ? get_name(data) : Symbol(call), maker)) do
            kind = is_anonymous(data) ? :anonymous : is_data(data) ? :data : :random
            loops = maker == 0 ? String[] : nodes[maker].loops
            label = kind === :anonymous ? "" : string(get_name(data))
            isnothing(call) || ((kind, label) = (:data, call))
            push!(nodes, ViewNode(kind, label, submodel_name(key), loops, "", 0, [], []))
            length(nodes)
        end
        nodes[g].count += 1
        variable_group[node_number(variable)] = g
        isnothing(get_index(data)) || push!(nodes[g].indices, get_index(data))
    end

    calls = ViewEdge[] # from the data to the functions of the data
    for variable in get_variables(model)
        data = get_variable_data(model, variable)
        is_data_call(data) || continue
        each_label(last(get_value(data))) do argument
            from = variable_group[node_number(argument)]
            edge = ViewEdge(from, variable_group[node_number(variable)], :in, false)
            from == 0 || edge in calls || push!(calls, edge)
        end
    end

    # The edges between the groups. An input also has the number of steps between the variable and the factor.
    outputs = Set{Tuple{Int, Int, Symbol}}()
    inputs = Dict{Tuple{Int, Symbol, Symbol}, Set{Tuple{Int, Union{Int, Nothing}}}}()
    sequence = Tuple{Int, Symbol, Symbol}[]
    for factor in get_factors(model), (k, variable) in enumerate(variable_neighbors(model, factor))
        g, step = factor_group[node_number(factor)], factor_step[node_number(factor)]
        interface = get_name(get_edge_data(model, variable, factor))
        data = get_variable_data(model, variable)
        v = variable_group[node_number(variable)]
        if is_constant(data)
            constants = nodes[g].constants
            at = findfirst(c -> first(c) === interface, constants)
            if isnothing(at)
                push!(constants, interface => get_value(data))
            elseif !isequal(last(constants[at]), get_value(data))
                constants[at] = interface => DifferentValues()
            end
        elseif k == 1
            push!(outputs, (g, v, interface))
        else
            maker, made = producer[node_number(variable)]
            input = (g, interface, get_name(data))
            sources = get!(() -> (push!(sequence, input); Set{Tuple{Int, Union{Int, Nothing}}}()), inputs, input)
            push!(sources, (v, maker == 0 ? nothing : step - made))
        end
    end

    # An input is of an earlier step if it closes a cycle of the groups and the steps are different.
    links = [Int[] for _ in nodes]
    foreach(((g, v, _),) -> push!(links[g], v), outputs)
    foreach(((input, sources),) -> foreach(s -> push!(links[first(s)], first(input)), sources), inputs)
    component = components(links)
    edges = append!([ViewEdge(e..., false) for e in sort!(collect(outputs))], calls)
    add_edge(edge) = edge in edges || push!(edges, edge)
    for input in sequence
        g, interface, name = input
        sources = sort!(collect(inputs[input]); by = s -> (first(s), something(last(s), 0)))
        steps = unique(last(s) for s in sources if component[first(s)] == component[g] && !(last(s) in (nothing, 0)))
        if isempty(steps)
            foreach(s -> add_edge(ViewEdge(first(s), g, interface, false)), sources)
            continue
        end
        step = length(steps) == 1 ? only(steps) : nothing
        original = nodes[first(first(sources))]
        earlier = get!(groups, (:earlier, original.submodel, name, step, nodes[g].loops)) do
            label = earlier_label(name, step, statements[g], nodes[g].loops)
            push!(nodes, ViewNode(:earlier, label, original.submodel, nodes[g].loops, "", nodes[g].count, [], []))
            length(nodes)
        end
        add_edge(ViewEdge(earlier, g, interface, false))
        foreach(s -> add_edge(ViewEdge(first(s), earlier, :earlier, true)), sources)
    end

    # The name of a variable that a loop makes, as the statement has it: `x[t]`
    for ((kind, _, name, maker), g) in (p for p in groups if first(first(p)) === :variable)
        (maker == 0 || nodes[g].kind === :anonymous || isempty(nodes[g].loops) || nodes[g].count == 1) && continue
        for statement in reverse(statements[maker])
            found = references(statement.code, name, :left)
            length(found) == 1 && (nodes[g].label = only(found); break)
        end
    end
    return ModelView(nodes, edges, ViewLink[], Pair{Int, ViewMark}[], variable_group, factor_group)
end

function earlier_label(name, step, statements, loops)
    for statement in reverse(statements)
        found = references(statement.code, name, :right)
        length(found) == 1 && return only(found)
        at = findfirst(endswith(" - $step]"), found)
        isnothing(at) || return found[at]
    end
    header = isempty(loops) ? nothing : match(r"^(\w+) in ", last(loops))
    return isnothing(header) || isnothing(step) ? string(name, "[…]") : string(name, "[", header[1], " - ", step, "]")
end

is_data_call(data) = is_anonymous(data) && is_data(data) && get_value(data) isa Tuple{Any, Any}

each_label(f, label::VariableNodeLabel) = f(label)
each_label(f, labels::Union{Tuple, NamedTuple, AbstractArray{<:VariableNodeLabel}}) = foreach(label -> each_label(f, label), labels)
each_label(f, x) = nothing

function call_text(model, fform, arguments)
    text(x) = value_text(x)
    text(x::VariableNodeLabel) = (data = get_variable_data(model, x); is_anonymous(data) ? "…" : is_constant(data) ? value_text(get_value(data)) : string(get_name(data)))
    name, texts = value_text(fform), [text(argument) for argument in values(arguments)]
    return Base.isoperator(Symbol(name)) && length(texts) > 1 ? join(texts, " $name ") : string(name, "(", join(texts, ", "), ")")
end

range_text(xs) = isempty(xs) ? "" : minimum(xs) == maximum(xs) ? string(first(xs)) : string(minimum(xs), ":", maximum(xs))
function index_text(indices)
    isempty(indices) && return ""
    n = length(first(indices))
    all(i -> length(i) == n && all(x -> x isa Integer, i), indices) || return "[…]"
    return string("[", join((range_text([i[d] for i in indices]) for d in 1:n), ", "), "]")
end

value_text(::DifferentValues) = "…"
value_text(x::Union{Number, Symbol, AbstractString}) = shorten(sprint(print, x; context = :compact => true), 16)
value_text(x::AbstractArray) = something(short_array_text(x), string(join(size(x), "×"), " ", ndims(x) == 1 ? "vector" : ndims(x) == 2 ? "matrix" : "array"))

# A text that says more than the size: the numbers of a short vector, zeros, or an identity matrix.
# Only for an `Array` of ordinary numbers, because reading the elements of other arrays can be slow or not possible.
short_array_text(x::AbstractArray) = nameof(typeof(x)) === :Diagonal ? string(join(size(x), "×"), " diagonal matrix") : nothing
function short_array_text(x::Array{<:Union{Base.IEEEFloat, Base.BitInteger}})
    ndims(x) == 1 && length(x) <= 3 && return string("[", join(map(value_text, x), ", "), "]")
    all(iszero, x) && return string("zeros(", join(size(x), ", "), ")")
    ndims(x) == 2 && size(x, 1) == size(x, 2) && all(x[i] == (i[1] == i[2]) for i in CartesianIndices(x)) && return string(size(x, 1), "×", size(x, 2), " identity matrix")
    return nothing
end
value_text(x::Function) = string(nameof(x))
function value_text(x)
    name = nameof(typeof(x))
    # `I` and `2.0 * I` of LinearAlgebra, which is not a dependency
    name === :UniformScaling && return isone(x.λ) ? "I" : string(value_text(x.λ), " * I")
    return string(name)
end

has_loop_label(node::ViewNode) = node.kind in (:random, :data) && endswith(node.label, "]")
title(node::ViewNode) = node.kind in (:factor, :earlier) || has_loop_label(node) ? node.label : string(node.label, index_text(node.indices))
function subtitle(node::ViewNode)
    has_loop_label(node) && return string(first(split(node.label, '[')), index_text(node.indices))
    node.kind === :factor || return ""
    return join((string(name, " = ", value_text(value)) for (name, value) in node.constants), ", ")
end
function caption(node::ViewNode)
    node.kind === :factor && node.count > 1 || return ""
    return isempty(node.loops) ? string("× ", node.count) : string("× ", node.count, "  for ", join(node.loops, ", "))
end

# The lines of text of a node, for each renderer: the text and its role (`:title`, `:constants`, `:range`, or `:loop`)
function view_lines(node::ViewNode, boxed::Bool)
    lines = Tuple{String, Symbol}[(title(node), :title)]
    isempty(subtitle(node)) || push!(lines, (subtitle(node), node.kind === :factor ? :constants : :range))
    boxed || isempty(caption(node)) || push!(lines, (shorten(caption(node), 40), :loop)) # the box of a loop has the caption
    return lines
end
shorten(s, n) = length(s) > n ? string(first(s, n - 1), "…") : s

# The nodes of each loop, for the renderers that draw a box around a loop
function loop_boxes(view::ModelView)
    boxes = Dict{Vector{String}, Vector{Int}}()
    foreach(((i, node),) -> isempty(node.loops) || push!(get!(boxes, node.loops, Int[]), i), enumerate(view.nodes))
    return sort!(filter!(b -> length(last(b)) > 1, collect(boxes)); by = b -> first(last(b)))
end
box_title(view::ModelView, (loops, box)) = string("for ", join(loops, ", "), "  × ", maximum(view.nodes[i].count for i in box))
