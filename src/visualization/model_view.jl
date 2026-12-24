# The model view: what to draw, without how to draw it (decision 0019). Plain data, made from the public reads.
#
# Nodes that the same statement creates (in the same place of the tree of submodels) are one group. A loop is drawn as one
# step: a variable group is the variables that one statement makes, so `x[1]` and `x[t]` are different nodes. If a step uses a
# variable of an earlier step, the view has a node for it, `x[t - 1]`, with a dashed edge from `x[t]`. Thus the view has no
# hidden recursion.

# A short text about how a node is used, for example its algorithm or its form constraint
mutable struct ViewNote
    const name::String          # what the text is, for example "algorithm", or empty
    const text::String
    const detail::String        # the complete text
    count::Int                  # the number of nodes of the group that have the note
end

mutable struct ViewNode
    const kind::Symbol          # :random, :data, :anonymous, :factor, or :earlier (a variable of an earlier step of the loop)
    label::String
    const submodel::String      # names of the submodels, from the outside to the inside
    loops::Vector{String}
    code::String
    count::Int
    const indices::Vector{Any}
    const constants::Vector{Pair{Symbol, Any}}
    const notes::Vector{ViewNote}
end
ViewNode(kind, label, submodel, loops, code, count, indices, constants) = ViewNode(kind, label, submodel, loops, code, count, indices, constants, ViewNote[])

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

# A variable in a cluster: the nodes of the view that it can be, and its interface. It is more than one node if the first step
# of a loop has another input, for example `x0` in place of `x[t - 1]`.
struct ClusterMember
    nodes::Vector{Int}
    interface::Symbol
end
Base.:(==)(a::ClusterMember, b::ClusterMember) = a.nodes == b.nodes && a.interface === b.interface
Base.hash(m::ClusterMember, h::UInt) = hash(m.nodes, hash(m.interface, h))

# The members with their counts, and the number of equal clusters: `m[1]` and `m[2]` can be one cluster with the count 2,
# or two clusters with the count 1
struct ViewCluster
    members::Vector{Pair{ClusterMember, Int}}
    count::Int
end

# One case of a statement with different clusters: the number of factors and the indices of their variables on the left side
struct ClusterCase
    clusters::Vector{ViewCluster}
    count::Int
    indices::Vector{Any}
end

struct FactorClusters
    clusters::Vector{ViewCluster}   # empty if the clusters are not the same in each step
    cases::Vector{ClusterCase}      # empty if the clusters are the same in each step
end

# Finds the distinct clusters while `model_view` reads the factors. A large model has many factors and few distinct clusters, so
# each variable (its group, its interface, its name, and its step) gets a number, and the clusters of a factor are a short vector
# of numbers: the group of the factor, and then the number and the cluster of each variable.
mutable struct RecordedPattern
    count::Int
    const indices::Vector{Any}
end
struct ClusterRecorder
    numbers::Dict{Tuple{Int, Symbol, Symbol, Any}, Int}
    variables::Vector{Tuple{Int, Symbol, Symbol, Any}}
    members::Vector{Tuple{Int, Int}}            # the position in the factor and the number, for the current factor
    code::Vector{Int}
    patterns::Dict{Vector{Int}, RecordedPattern}
end
ClusterRecorder() = ClusterRecorder(Dict(), [], [], [], Dict())

function add_member!(r::ClusterRecorder, position::Int, variable)
    number = get!(r.numbers, variable) do
        push!(r.variables, variable)
        length(r.variables)
    end
    push!(r.members, (position, number))
    return nothing
end

function record!(r::ClusterRecorder, group::Int, clusters::Tuple, index)
    push!(empty!(r.code), group)
    for (position, number) in r.members
        push!(r.code, number, something(findfirst(cluster -> position in cluster, clusters), 0))
    end
    found = get(r.patterns, r.code, nothing)
    isnothing(found) && (found = r.patterns[copy(r.code)] = RecordedPattern(0, []))
    found.count += 1
    isnothing(index) || push!(found.indices, index)
    return nothing
end

# The clusters of a code, in the sequence of their first variable
function decode(r::ClusterRecorder, code::Vector{Int})
    members = [(r.variables[code[i]], code[i + 1]) for i in 2:2:length(code)]
    return [[v for (v, c) in members if c == cluster] for cluster in unique(last.(members))]
end

"""
    ModelView

A summary of a model for drawing. Repeated nodes are one node with a count, and constants are part of the factor that uses them.
Make it with [`model_view`](@ref). An inference package can add its own information with [`add_link!`](@ref), [`add_mark!`](@ref), and [`add_note!`](@ref).
"""
struct ModelView
    nodes::Vector{ViewNode}
    edges::Vector{ViewEdge}
    links::Vector{ViewLink}
    marks::Vector{Pair{Int, ViewMark}}
    variables::Vector{Int}      # the view node of each variable of the model, 0 for a constant
    factors::Vector{Int}        # the view node of each factor of the model
    clusters::Dict{Int, FactorClusters} # the `FactorClusters` of each factor node, empty if the constraints split nothing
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

"""
    add_note!(view::ModelView, node, text; name = "", detail = text)

Puts a tag with a short text next to a node, for example the algorithm of a factor. The tag has its own place in the picture. `node` is a label of the model, the name of a variable, or a number from [`view_node`](@ref). `name` is the heading of the tag, for example `"algorithm"`, and `detail` is the complete text for the tooltip.

One node of the picture stands for all steps of a loop. With a label, the note is for this node of the model only. If not all steps have the note, the picture says how many have it. Returns `view`.
"""
function add_note!(view::ModelView, node, text; name = "", detail = text)
    shown = view.nodes[node_index(view, node)]
    added = node isa Union{VariableNodeLabel, FactorNodeLabel} ? 1 : shown.count
    at = findfirst(note -> note.name == name && note.text == text && note.detail == detail, shown.notes)
    isnothing(at) && (push!(shown.notes, ViewNote(name, text, detail, 0)); at = length(shown.notes))
    shown.notes[at].count = min(shown.notes[at].count + added, shown.count)
    return view
end

"""
    note_text(x)

The short text for an algorithm or a form constraint in a picture, or `nothing` if the picture does not show it. The default is the text of `x` without type parameters and module names, and only the name of its type if that is too long. An inference package can add a method for its types.
"""
function note_text(x)
    text = note_detail(x)
    textwidth(text) <= MAX_NOTE_WIDTH && return text
    return x isa Union{Type, Function} ? shorten(text, MAX_NOTE_WIDTH) : string(nameof(typeof(x)), "(…)")
end
note_text(forms::Tuple) = join(Iterators.filter(!isnothing, map(note_text, forms)), " :: ") # `q(x) :: A() :: B()`
const MAX_NOTE_WIDTH = 44

note_detail(forms::Tuple) = join(map(note_detail, forms), " :: ")
function note_detail(x)
    text = replace(repr(x; context = (:compact => true, :limit => true)), r"\s+" => " ")
    while occursin(r"\{[^{}]*\}", text)
        text = replace(text, r"\{[^{}]*\}" => "")
    end
    text = replace(text, r"(?:var\"#[^\"]*\"|#\d+(?:#\d+)*)(?:\(\))?" => "f", r"\b(?:[A-Za-z_]\w*\.)+(?=[A-Z])" => "")
    return shorten(text, 400)
end

# The form constraints of the variables, `q(x) :: …` and `μ(x) :: …`
function add_form_constraints!(view::ModelView, model::Model)
    texts = IdDict{Any, Any}() # the same object is often the constraint of many variables
    for variable in get_variables(model)
        data = get_variable_data(model, variable)
        for (symbol, key) in (("q", VariationalConstraintsMarginalFormConstraintKey), ("μ", VariationalConstraintsMessagesFormConstraintKey))
            has_extra(data, key) || continue
            form = get_extra(data, key)
            text, detail = get!(() -> (note_text(form), note_detail(form)), texts, form)
            isnothing(text) || isnothing(view_node(view, variable)) || add_note!(view, variable, string(symbol, "(", get_name(data), ") :: ", text); name = "form constraint", detail = string(symbol, "(", get_name(data), ") :: ", detail))
        end
    end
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

# The place of each submodel: a number for its functional form, its statement, and the place of the model around it. All executions of
# one statement have the same place. The place of the top model is 0.
struct Places
    ids::Dict{Tuple{Int, Any, Int}, Int}
    names::Vector{String}
    contexts::IdDict{Context, Int}
end
Places() = Places(Dict{Tuple{Int, Any, Int}, Int}(), String[], IdDict{Context, Int}())

function place!(places::Places, context::Context)
    parent = get_parent(context)
    isnothing(parent) && return 0
    return get!(places.contexts, context) do
        around = place!(places, parent)
        options = get_options(context)
        statement = isnothing(options) ? nothing : get(options, :__statement__, nothing)
        form = get_functional_form(context)
        get!(places.ids, (around, form, isnothing(statement) ? 0 : statement.id)) do
            push!(places.names, around == 0 ? string(form) : string(places.names[around], " › ", form))
            length(places.names)
        end
    end
end

# The statements of the submodels around a node, from the outside to the inside
function context_statements(context::Context)
    parent = get_parent(context)
    isnothing(parent) && return StatementInfo[]
    options = get_options(context)
    statement = isnothing(options) ? nothing : get(options, :__statement__, nothing)
    return isnothing(statement) ? context_statements(parent) : push!(context_statements(parent), statement)
end

# The references `name[...]` in an expression
collect_references!(found, e, name) = found
function collect_references!(found, e::Expr, name)
    e.head === :ref && e.args[1] === name && !(e in found) && push!(found, e)
    foreach(arg -> collect_references!(found, arg, name), e.args)
    return found
end

# The left and the right side of the code of a statement
function statement_sides(statement::StatementInfo)
    e = Meta.parse(statement.code; raise = false)
    return e isa Expr && is_statement(e) ? (e.args[end - 1], e.args[end]) : (nothing, nothing)
end

# An index as a variable and a constant: `t - 1` is `(:t, -1)`, and `nothing` stands for any other code
linear_index(e) = nothing
linear_index(e::Integer) = (nothing, Int(e))
linear_index(e::Symbol) = (e, 0)
function linear_index(e::Expr)
    e.head === :call && length(e.args) == 3 && e.args[1] in (:+, :-) || return nothing
    a, b, sign = linear_index(e.args[2]), linear_index(e.args[3]), e.args[1] === :+ ? 1 : -1
    (isnothing(a) || isnothing(b)) && return nothing
    isnothing(first(b)) && return (first(a), last(a) + sign * last(b))
    return isnothing(first(a)) && sign == 1 ? (first(b), last(a) + last(b)) : nothing
end

# The distance between the indices of two references: `(-1,)` for `x[t - 1]` and `y[t]`
function code_offset(reference::Expr, left)
    left isa Expr && left.head === :ref && length(left.args) == length(reference.args) || return nothing
    a, b = map(linear_index, reference.args[2:end]), map(linear_index, left.args[2:end])
    all(((i, j),) -> !isnothing(i) && !isnothing(j) && first(i) === first(j), zip(a, b)) || return nothing
    return Tuple(last(i) - last(j) for (i, j) in zip(a, b))
end

# The references to the variable `name` in the innermost statement that has one, each with its distance to the left side
function input_references(statements, name)
    for statement in reverse(statements)
        left, right = statement_sides(statement)
        found = collect_references!(Expr[], right, name)
        isempty(found) || return Pair{Any, String}[code_offset(e, left) => string(e) for e in found]
    end
    return Pair{Any, String}[]
end

# The same distance between two variables of the model. `nothing` if their indices are not comparable.
model_offset(input, output) = nothing
model_offset(input::Integer, output::Integer) = (Int(input) - Int(output),)
model_offset(input::NTuple{N, Integer}, output::NTuple{N, Integer}) where {N} = map((i, o) -> Int(i) - Int(o), input, output)

# The other step of the loop that an input comes from. `nothing` is the same step. A `String` is the reference in the code, and
# another value is a distance that is not in the code. `ordinal` is the number of executions between the variable and the statement.
function input_step(references, offset, ordinal)
    if isnothing(offset)
        code = length(references) == 1 ? first(only(references)) : nothing
        isnothing(code) || return all(iszero, code) ? nothing : last(only(references))
        return ordinal in (nothing, 0) ? nothing : ordinal
    end
    all(iszero, offset) && return nothing
    at = findfirst(reference -> first(reference) == offset, references)
    return isnothing(at) ? offset : last(references[at])
end

# The name of an input of another step that the code does not state, for example of `previous` after `previous = x[t]`
function step_label(name, steps, references, statements)
    length(references) == 1 && isnothing(first(only(references))) && return last(only(references))
    if isempty(references) && length(steps) == 1 && only(steps) isa Tuple
        for statement in reverse(statements)
            left = first(statement_sides(statement))
            left isa Expr && left.head === :ref || continue
            indices = map(linear_index, left.args[2:end])
            length(indices) == length(only(steps)) && !any(isnothing, indices) || break
            return string(name, "[", join(map(index_code, indices, only(steps)), ", "), "]")
        end
    end
    return string(name, "[…]")
end
function index_code((variable, constant), step)
    k = constant + step
    isnothing(variable) && return string(k)
    return k == 0 ? string(variable) : string(variable, k < 0 ? " - " : " + ", abs(k))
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
        return if low[v] == index[v]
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
    places = Places()
    place(context) = place!(places, context)
    submodel_name(place) = place == 0 ? "" : places.names[place]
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

    # The variable on the left side of the statement. The factor of a nested call has an anonymous output.
    function statement_output(factor)
        local result = output(factor)
        local data = get_variable_data(model, result)
        is_anonymous(data) || return data
        for user in factor_neighbors(model, result)
            user == factor || return statement_output(user)
        end
        return data
    end

    # The edges between the groups. An input also has its step, see `input_step`.
    outputs = Set{Tuple{Int, Int, Symbol}}()
    inputs = Dict{Tuple{Int, Symbol, Symbol}, Set{Tuple{Int, Any}}}()
    sequence = Tuple{Int, Symbol, Symbol}[]
    # The distinct clusters of the factors of each group
    recorder = ClusterRecorder()
    reference_cache = Dict{Tuple{Int, Symbol}, Vector{Pair{Any, String}}}()
    references_of(g, name) = get!(() -> input_references(statements[g], name), reference_cache, (g, name))
    for factor in get_factors(model)
        isempty(variable_neighbors(model, factor)) && continue
        g, ordinal = factor_group[node_number(factor)], factor_step[node_number(factor)]
        looped = !isempty(nodes[g].loops)
        left = looped ? get_index(statement_output(factor)) : nothing
        factor_data = get_factor_data(model, factor)
        constrained = has_extra(factor_data, VariationalConstraintsFactorizationIndicesKey)
        empty!(recorder.members)
        for (k, variable) in enumerate(variable_neighbors(model, factor))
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
                constrained && is_random(data) && add_member!(recorder, k, (v, interface, get_name(data), nothing))
            else
                maker, made = producer[node_number(variable)]
                input = (g, interface, get_name(data))
                sources = get!(() -> (push!(sequence, input); Set{Tuple{Int, Any}}()), inputs, input)
                references = looped && !is_anonymous(data) ? references_of(g, get_name(data)) : Pair{Any, String}[]
                step = input_step(references, model_offset(get_index(data), left), maker == 0 ? nothing : ordinal - made)
                push!(sources, (v, step))
                constrained && is_random(data) && add_member!(recorder, k, (v, interface, get_name(data), step))
            end
        end
        isempty(recorder.members) || record!(recorder, g, get_extra(factor_data, VariationalConstraintsFactorizationIndicesKey), left)
    end

    # An input is of another step of the loop if the code states it (`x[t - 1]`), or if it closes a cycle of the groups.
    links = [Int[] for _ in nodes]
    foreach(((g, v, _),) -> push!(links[g], v), outputs)
    foreach(((input, sources),) -> foreach(s -> push!(links[first(s)], first(input)), sources), inputs)
    component = components(links)
    edges = append!([ViewEdge(e..., false) for e in sort!(collect(outputs))], calls)
    add_edge(edge) = edge in edges || push!(edges, edge)
    drawn = Dict{Any, Int}() # the node of the view for each input and its step
    for input in sequence
        g, interface, name = input
        sources = sort!(collect(inputs[input]); by = s -> (first(s), string(last(s))))
        unstated = unique(last(s) for s in sources if !(last(s) isa Union{Nothing, String}) && component[first(s)] == component[g])
        original = nodes[first(first(sources))]
        for (v, step) in sources
            label = step isa Union{Nothing, String} ? step : step in unstated ? step_label(name, unstated, references_of(g, name), statements[g]) : nothing
            if isnothing(label)
                drawn[(input, v, step)] = v
                add_edge(ViewEdge(v, g, interface, false))
                continue
            end
            earlier = get!(groups, (:earlier, original.submodel, name, label, nodes[g].loops)) do
                push!(nodes, ViewNode(:earlier, label, original.submodel, nodes[g].loops, "", nodes[g].count, [], []))
                length(nodes)
            end
            drawn[(input, v, step)] = earlier
            add_edge(ViewEdge(earlier, g, interface, false))
            add_edge(ViewEdge(v, earlier, :earlier, true))
        end
    end

    # The name of a variable that a loop makes, as the statement has it: `x[t]`
    for ((kind, _, name, maker), g) in (p for p in groups if first(first(p)) === :variable)
        (maker == 0 || nodes[g].kind === :anonymous || isempty(nodes[g].loops) || nodes[g].count == 1) && continue
        for statement in reverse(statements[maker])
            found = collect_references!(Expr[], first(statement_sides(statement)), name)
            length(found) == 1 && (nodes[g].label = string(only(found)); break)
        end
    end

    # The clusters of each factor group. If the constraints split nothing, the view has no clusters.
    # Many recorded patterns can have the same nodes: the distance of a parameter to the step is different in each step.
    patterns = Dict{Int, Dict{ClusterPattern, RecordedPattern}}()
    for (code, found) in recorder.patterns
        g = first(code)
        place_of((v, interface, name, step)) = (get(drawn, ((g, interface, name), v, step), v)::Int, interface)
        pattern = ClusterPattern([map(place_of, cluster) for cluster in decode(recorder, code)])
        merged = get!(() -> RecordedPattern(0, []), get!(() -> Dict{ClusterPattern, RecordedPattern}(), patterns, g), pattern)
        merged.count += found.count
        append!(merged.indices, found.indices)
    end
    clusters = Dict{Int, FactorClusters}()
    for (g, found) in patterns
        list = Tuple{ClusterPattern, Int, Vector{Any}}[(pattern, p.count, p.indices) for (pattern, p) in found]
        clusters[g] = factor_clusters(sort!(list; by = p -> (-p[2], string(p[1]))))
    end
    any(is_cut, values(clusters)) || empty!(clusters)
    marks = Pair{Int, ViewMark}[g => ViewMark(:info, MIXED_CLUSTERS_TEXT) for g in sort!(collect(keys(clusters))) if is_mixed(clusters[g])]
    return add_form_constraints!(ModelView(nodes, edges, ViewLink[], marks, variable_group, factor_group, clusters), model)
end

is_data_call(data) = is_anonymous(data) && is_data(data) && get_value(data) isa Tuple{Any, Any}

each_label(f, label::VariableNodeLabel) = f(label)
each_label(f, labels::Union{Tuple, NamedTuple, AbstractArray{<:VariableNodeLabel}}) = foreach(label -> each_label(f, label), labels)
each_label(f, x) = nothing

call_text(model, call::KeywordCall, arguments) = call_text(model, call.fform, arguments)
function call_text(model, fform, arguments)
    text(x) = value_text(x)
    text(x::VariableNodeLabel) = (data = get_variable_data(model, x); is_anonymous(data) ? "…" : is_constant(data) ? value_text(get_value(data)) : string(get_name(data)))
    name, texts = value_text(fform), [text(argument) for argument in values(arguments)]
    return Base.isoperator(Symbol(name)) && length(texts) > 1 ? join(texts, " $name ") : string(name, "(", join(texts, ", "), ")")
end

# The values of an index: `1:10`, `1:3:10`, or `1, 4, …, 9` for values without a regular step
function range_text(xs)
    values = sort!(unique(xs))
    length(values) == 1 && return string(only(values))
    steps = unique!(diff(values))
    length(steps) == 1 && (only(steps) == 1 || length(values) > 2) && return only(steps) == 1 ? string(first(values), ":", last(values)) : string(first(values), ":", only(steps), ":", last(values))
    return length(values) <= 4 ? join(values, ", ") : string(values[1], ", ", values[2], ", …, ", last(values))
end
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

has_loop_label(node::ViewNode) = node.kind in (:random, :data) && occursin(r"^[^\s\[]+\[.*\]$", node.label)
title(node::ViewNode) = node.kind in (:factor, :earlier) || has_loop_label(node) ? node.label : string(node.label, index_text(node.indices))
function subtitle(node::ViewNode)
    has_loop_label(node) && return string(first(split(node.label, '[')), index_text(node.indices))
    node.kind === :factor || return ""
    return join((string(name, " = ", value_text(value)) for (name, value) in node.constants), ", ")
end
function caption(node::ViewNode)
    node.kind === :factor && node.count > 1 || return ""
    return isempty(node.loops) ? string("× ", node.count) : string("× ", node.count, "  ", loop_text(node.loops))
end

# The lines of text of a node, for each renderer: the text and its role (`:title`, `:constants`, `:range`, or `:loop`)
function view_lines(node::ViewNode, boxed::Bool)
    lines = Tuple{String, Symbol}[(title(node), :title)]
    isempty(subtitle(node)) || push!(lines, (subtitle(node), node.kind === :factor ? :constants : :range))
    boxed || isempty(caption(node)) || push!(lines, (shorten(caption(node), 40), :loop)) # the box of a loop has the caption
    return lines
end
# The notes of a node. A note that not all steps have says how many have it.
# The heading and the short text of each note. Notes with different details can have the same text, and the picture shows it one time.
function short_notes(node::ViewNode)
    return map(unique((note.name, note.text) for note in node.notes)) do (name, text)
        count = sum(note.count for note in node.notes if note.name == name && note.text == text)
        return (name, count >= node.count ? text : string(text, " (", count, " of ", node.count, ")"))
    end
end
function note_lines(node::ViewNode)
    lines = String[line for (_, line) in short_notes(node)]
    return length(lines) <= 3 ? lines : push!(lines[1:2], string("… ", length(lines) - 2, " more"))
end
note_heading(node::ViewNode) = join(unique(note.name for note in node.notes if !isempty(note.name)), ", ")
note_tooltip(node::ViewNode) = join((isempty(note.name) ? note.detail : string(note.name, ": ", note.detail) for note in Iterators.take(node.notes, 10)), "\n")
shorten(s, n) = length(s) > n ? string(first(s, n - 1), "…") : s

# The nodes of each loop, for the renderers that draw a box around a loop
function loop_boxes(view::ModelView)
    boxes = Dict{Vector{String}, Vector{Int}}()
    foreach(((i, node),) -> isempty(node.loops) || push!(get!(boxes, node.loops, Int[]), i), enumerate(view.nodes))
    return sort!(filter!(b -> length(last(b)) > 1, collect(boxes)); by = b -> first(last(b)))
end
loop_text(loops) = shorten(string(startswith(first(loops), "while ") ? "" : "for ", join(loops, ", ")), 60)
box_title(view::ModelView, (loops, box)) = string(loop_text(loops), "  × ", maximum(view.nodes[i].count for i in box))
