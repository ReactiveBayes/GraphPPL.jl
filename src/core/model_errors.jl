# Explains the errors of a model specification: which statement, what is wrong, and what to try. Specification: decision 0017.
#
# `create_model` calls `explain_model_error` only after an error, so a correct model has no cost.

"""
    ModelError

An error in the specification of a model, with an explanation. Fields:

- `kind`: `:random_variable` (ordinary Julia code uses a random variable), `:index`, `:name`, `:arguments`,
  or `:statement` (the message of the original error is sufficient, and only the location is new);
- `model`: the name of the model;
- `message`: what is wrong;
- `advice`: what to try;
- `location`: the file and the line, or `nothing`;
- `cause`: the original error, and `backtrace`: its backtrace.
"""
struct ModelError <: Exception
    kind::Symbol
    model::String
    message::String
    advice::Vector{String}
    location::Union{Nothing, Tuple{String, Int}}
    cause::Any
    backtrace::Any
end

# Logs and shared sessions can keep this text, so it does not have the path of the file or the backtrace
Base.show(io::IO, error::ModelError) = print(io, "ModelError(", repr(error.kind), ", ", repr(error.model), ", ", repr(error.message), ")")

function Base.showerror(io::IO, error::ModelError)
    print(io, "ModelError: ", error.message)
    if !isnothing(error.location)
        file, line = error.location
        print(io, "\n\n  in `", error.model, "`, ", source_name(file), ":", line)
        code = source_line(file, line)
        isnothing(code) || print(io, "\n    ", code)
    end
    calls = isnothing(error.backtrace) ? [] : helper_calls(error.backtrace)
    isempty(calls) || print(io, "\n\n  The model calls:")
    foreach(((name, file, line),) -> print(io, "\n    ", name, " (", source_name(file), ":", line, ")"), calls)
    if !isempty(error.advice)
        print(io, "\n\n  What to try:")
        foreach(advice -> print(io, "\n    • ", advice), error.advice)
    end
    isnothing(error.cause) || print(io, "\n\n  The original error is in the field `cause` of this error.")
    return nothing
end

# The text of a line, if the model is in a file. Notebooks and the REPL have no file.
function source_line(file, line)
    isfile(file) || return nothing
    for (i, text) in enumerate(eachline(file))
        i == line && return strip(text)
    end
    return nothing
end

# A `ModelError` if the error is a known mistake in the specification of the model, or else `error` itself
function explain_model_error(error, backtrace, model)
    return try
        # `throw_arguments_error` explains itself, and only the location of a submodel is new
        error isa ModelError && return with_location(error, error_location(backtrace, model)...)
        explained = is_explainable(error, backtrace) ? explain_cause(error, model) : nothing
        isnothing(explained) && return error
        kind, message, advice = explained
        name, location = error_location(backtrace, model)
        kind === :statement && isnothing(location) && return error
        ModelError(kind, name, message, advice, location, error, backtrace)
    catch failure # a failure of the explanation must not hide the error
        failure isa InterruptException && rethrow()
        error
    end
end

is_package_file(file) = startswith(String(file), dirname(@__DIR__))
is_body_frame(frame) = !is_package_file(frame.file) && frame.func in (:add_terminated_submodel!, Symbol("macro expansion"))
# The files of Base have a relative path, the files of the standard libraries an absolute path
is_julia_frame(frame) = !isabspath(String(frame.file)) || startswith(String(frame.file), Sys.STDLIB) || occursin(r"[/\\]stdlib[/\\]v\d", String(frame.file)) || frame.func === :error

# A plain error or an unknown name in a function that the model calls is a problem of that function, not of the model
is_explainable(_, backtrace) = true
is_explainable(::ErrorException, backtrace) = (frame = thrower(backtrace); !isnothing(frame) && is_package_file(frame.file))
is_explainable(::StackOverflowError, backtrace) = any(is_dot_with_variable, first(stacktrace(backtrace), 10))
is_explainable(::UndefVarError, backtrace) = (frame = thrower(backtrace); !isnothing(frame) && is_body_frame(frame))

# The function that threw the error, without the functions of Julia
function thrower(backtrace)
    frames = stacktrace(backtrace)
    at = findfirst(!is_julia_frame, frames)
    return isnothing(at) ? nothing : frames[at]
end

# The functions of the user between the model and the error, from the model to the error
function helper_calls(backtrace)
    calls = Tuple{String, String, Int}[]
    for frame in stacktrace(backtrace)
        is_body_frame(frame) && break
        (is_julia_frame(frame) || is_package_file(frame.file)) && continue
        call = (string(frame.func), String(frame.file), Int(frame.line))
        # A function that calls itself is in the list one time
        call in calls || pushfirst!(calls, call)
    end
    return calls
end

with_location(error::ModelError, name, location) = isnothing(location) || !isnothing(error.location) ? error :
    ModelError(error.kind, name, error.message, error.advice, location, error.cause, error.backtrace)

explain_cause(_, model) = nothing
explain_cause(error::ErrorException, model) = (:statement, error.msg, String[])

# The body of a model runs in `add_terminated_submodel!`, and its statements are frames with the name "macro expansion" in the file of
# the user. The last of these before the first `add_terminated_submodel!` is the statement of the innermost model.
function error_location(backtrace, model)
    source = dirname(@__DIR__)
    location = nothing
    for frame in stacktrace(backtrace)
        file, body = String(frame.file), frame.func === :add_terminated_submodel!
        # From Julia 1.14, the frame of the body has the line of the model, and a "macro expansion" before it has the statement
        if (body ? VERSION < v"1.14-" || isnothing(location) : frame.func === Symbol("macro expansion")) && !startswith(file, source)
            location = (file, Int(frame.line))
        end
        body && return string(get_functional_form(unfinished_context(get_context(model)))), location
    end
    # The error did not come from the body of a model, but for example from a plugin or a constraint
    return string(get_functional_form(get_context(model))), nothing
end

# The context of the innermost submodel that did not return
function unfinished_context(context::Context)
    for child in values(context.children)
        isassigned(child.returnval) || return unfinished_context(child)
    end
    return context
end

## Ordinary Julia code with a random variable

# `dot(x, θ)` with a random `θ` has a generic method in LinearAlgebra, so it is not a `MethodError`.
# Julia 1.10 calls this method without end. The trace of the error is then too short to have the statement.
is_dot_with_variable(frame) = frame.func === :dot && occursin("VariableNodeLabel", string(frame))

explain_cause(error::ArgumentError, model) = startswith(error.msg, "cannot evaluate dot recursively") ? explain_dot() : nothing
explain_cause(::StackOverflowError, model) = explain_dot()

function explain_dot()
    return :random_variable,
        "`dot` is ordinary Julia code here, but one of its arguments is a variable of the model and has no value yet.",
        ["make the result a part of the model with `:=`, for example `z := dot(x, θ)`", "use the expression directly in a statement with `~`"]
end

is_model_variable(x) = x isa Union{VariableRef, VariableNodeLabel, ProxyLabel} || x isa AbstractArray{<:VariableNodeLabel}

function explain_cause(error::MethodError, model)
    arguments = error.args isa Tuple ? collect(Any, error.args) : Any[]
    any(is_model_variable, arguments) || return nothing
    # An error inside of this package is not a mistake of the user
    error.f isa Union{Function, Type} && parentmodule(error.f) === @__MODULE__() && return nothing
    f, texts = error.f, [argument_text(model, a) for a in arguments]
    names = unique(argument_text(model, a) for a in arguments if is_model_variable(a))
    if f === Core.kwcall && length(arguments) >= 2 # `f(x; k = 1)` is `kwcall((k = 1,), f, x)`
        keywords = arguments[1] isa NamedTuple ? [string(k, " = ", argument_text(model, v)) for (k, v) in pairs(arguments[1])] : String[]
        f, texts = arguments[2], isempty(keywords) ? texts[3:end] : [texts[3:end]; keywords]
    end
    special = explain_syntax(f, texts, names)
    isnothing(special) || return special
    call = call_text(f, texts)
    subject = length(names) == 1 ? string("`", only(names), "` is a variable") : string("`", join(names, "`, `"), "` are variables")
    message = string(
        "`", call, "` is ordinary Julia code, but ", subject, " of the model and ", length(names) == 1 ? "has" : "have", " no value yet."
    )
    return :random_variable,
        message,
        [
            string("make the result a part of the model with `:=`, for example `z := ", call, "`"),
            "use the expression directly in a statement with `~`",
        ]
end

# Syntax of Julia that calls a function which the code does not show
explain_syntax(_, texts, names) = nothing
explain_syntax(::Union{Colon, Type{Colon}}, texts, names) = :random_variable,
    "`$(join(texts, ":"))` is a range, but `$(first(names))` is a variable of the model and has no value yet.",
    ["the size of a model cannot be random: use a number, or the size of the data, for example `1:length(y)`"]
explain_syntax(::typeof(convert), texts, names) = :random_variable,
    "`$(first(names))` is a variable of the model, and an array of numbers cannot store it.",
    ["collect the variables in a new array, for example `[$(first(names)), …]`", "or make the elements variables of the model with `~` or `:=`"]
explain_syntax(::typeof(getindex), texts, names) = :random_variable,
    "`$(first(texts))[$(join(texts[2:end], ", "))]` does not exist, because `$(first(texts))` is a single variable.",
    ["remove the index, or create the variable with an index, for example `$(first(texts))[1] ~ …`"]

function explain_cause(error::TypeError, model)
    error.expected === Bool && is_model_variable(error.got) || return nothing
    name = argument_text(model, error.got)
    return :random_variable, "`$name` is used as a condition, but it is a variable of the model and has no value yet.",
        ["use a constant or an argument of the model in the condition"]
end

function call_text(f, arguments)
    name = f isa Union{Function, Type} ? string(nameof(f)) : string(f)
    Base.isbinaryoperator(Symbol(name)) && length(arguments) > 1 && return join(arguments, string(" ", name, " "))
    return string(name, "(", join(arguments, ", "), ")")
end

function argument_text(model, x)
    x isa VariableRef && return sprint(show, x)
    if x isa ProxyLabel # an argument of a submodel: use the name in the submodel
        for (name, proxy) in pairs(unfinished_context(get_context(model)).proxies)
            proxy === x && return string(name)
        end
        return string(x.name)
    end
    if x isa VariableNodeLabel
        data = get_variable_data(model, x)
        return isnothing(get_index(data)) ? string(get_name(data)) : string(get_name(data), "[", join(get_index(data), ", "), "]")
    end
    x isa AbstractArray{<:VariableNodeLabel} && return something(collection_name(get_context(model), x), "…")
    text = repr(x; context = (:compact => true, :limit => true))
    return length(text) > 30 ? "…" : text
end

## An element that does not exist

function explain_cause(error::BoundsError, model)
    isdefined(error, :a) && error.a isa AbstractArray{<:VariableNodeLabel} && isdefined(error, :i) || return nothing
    name = collection_name(get_context(model), error.a)
    isnothing(name) && return nothing
    index = error.i isa Tuple ? error.i : (error.i,)
    element = string(name, "[", join(index, ", "), "]")
    n = length(error.a)
    if any(i -> i isa Integer && i < 1, index)
        message = "`$element` does not exist, because the first index is 1."
        # The statement with the error creates its own left side first, so an element without a factor does not count
        has_first = n > 0 && !isempty(factor_neighbors(model, first(error.a)))
        has_first && return :index, message, ["start the loop later, so that each index is 1 or more", "write separate statements for the elements before that"]
        return :index,
            message,
            [
                "write the statement for the first element before the loop, for example `$name[1] ~ …`",
                "start the loop at the second element, for example `for t in 2:n`",
            ]
    end
    message = string("`", element, "` does not exist yet. At this statement, `", name, "` has ", n == 1 ? "1 element" : "$n elements", ".")
    return :index, message, ["a statement that creates `$element`, for example `$element ~ …`, must come before this statement"]
end

# The name of a collection of variables, in the context or one of its children
function collection_name(context::Context, collection)
    for variables in (context.vector_variables, context.tensor_variables), (name, value) in pairs(variables)
        (value === collection || value.data === collection) && return string(name)
    end
    for child in values(context.children)
        name = collection_name(child, collection)
        isnothing(name) || return name
    end
    return nothing
end

## A name that does not exist

function explain_cause(error::UndefVarError, model)
    names = collect_names!(Set{Symbol}(), get_context(model))
    # The body of a loop is a scope of Julia, so a variable that it creates does not exist after the loop
    if error.var in collect_names!(Set{Symbol}(), unfinished_context(get_context(model)); children = false)
        return :name, "`$(error.var)` is created inside a loop or another block, and it does not exist outside of that block.", ["write `local $(error.var)` before the block"]
    end
    # A submodel does not see the variables of the model around it
    parent = get_parent(unfinished_context(get_context(model)))
    while !isnothing(parent)
        error.var in collect_names!(Set{Symbol}(), parent; children = false) &&
            return :name, "`$(error.var)` is a variable of the model `$(get_functional_form(parent))`, and a submodel does not see it.", ["add an argument to the submodel, and give it the value `$(error.var)`"]
        parent = get_parent(parent)
    end
    near = nearest_name(error.var, names)
    isnothing(near) || return :name, "`$(error.var)` does not exist.", ["did you mean the variable `$near`?"]
    scope = undefined_name_scope(error, model)
    isnothing(scope) && return nothing
    near = nearest_name(error.var, visible_names(scope))
    isnothing(near) && return :name, "`$(error.var)` does not exist.", ["check the name, or define it before this statement"]
    return :name, "`$(error.var)` does not exist.", ["did you mean `$near`?"]
end

function collect_names!(names, context::Context; children = true)
    for variables in (context.individual_variables, context.vector_variables, context.tensor_variables, context.proxies)
        union!(names, keys(variables))
    end
    children && foreach(child -> collect_names!(names, child), values(context.children))
    return filter!(is_name_in_code, names)
end

# The context also has keys that are not in the code of the model: `anonymous_...`, `constvar_1`, and `x#1` for `local x`
is_name_in_code(name) = !occursin(r"^anonymous|^constvar_\d+$|#", string(name))

# The module in which Julia did not find the name. Julia 1.10 does not record it, so there it is the module of the model.
function undefined_name_scope(error::UndefVarError, model)
    hasfield(UndefVarError, :scope) && return isdefined(error, :scope) && error.scope isa Module ? error.scope : nothing
    form = get_functional_form(unfinished_context(get_context(model)))
    return form isa Function ? parentmodule(form) : nothing
end

@static if VERSION >= v"1.12"
    visible_names(scope::Module) = names(scope; all = true, imported = true, usings = true)
else
    # `names` has no `usings` argument before Julia 1.12
    function visible_names(scope::Module)
        modules = ccall(:jl_module_usings, Any, (Any,), scope)::Vector{Any}
        return union(names(scope; all = true, imported = true), (names(m) for m in modules if m isa Module)...)
    end
end

# The candidate that is most similar to `name`, or `nothing` if none is similar: at most one change for each three characters
function nearest_name(name, candidates)
    text = string(name)
    best, distance = nothing, max(1, length(text) ÷ 3) + 1
    for candidate in sort!(collect(Symbol, candidates))
        other = string(candidate)
        (other == text || startswith(other, '#') || abs(length(other) - length(text)) >= distance) && continue
        d = edit_distance(text, other)
        # A short name has few letters, so all but one must agree
        d < distance && d < max(length(text), length(other)) && ((best, distance) = (candidate, d))
    end
    return best
end

function edit_distance(a::AbstractString, b::AbstractString)
    x, y = collect(a), collect(b)
    row = collect(0:length(y))
    for i in eachindex(x)
        diagonal, row[1] = row[1], i
        for j in eachindex(y)
            diagonal, row[j + 1] = row[j + 1], min(row[j + 1] + 1, row[j] + 1, diagonal + (x[i] != y[j]))
        end
    end
    return row[end]
end

## Arguments that do not agree with the model

function throw_arguments_error(model_name, arguments, given)
    missing_names = filter(name -> !(name in given), collect(Symbol, arguments))
    unknown = filter(name -> !(name in arguments), collect(Symbol, given))
    quoted(names) = join(("`$name`" for name in names), ", ", " and ")
    parts = String[]
    isempty(missing_names) || push!(parts, string(quoted(missing_names), length(missing_names) == 1 ? " has no value" : " have no value"))
    isempty(unknown) || push!(parts, string("there is no argument ", quoted(unknown)))
    message = string("the arguments do not agree with the model `", model_name, "`: ", join(parts, ", and "), ".")
    advice, renamed = String[], Symbol[]
    for name in unknown
        near = nearest_name(name, missing_names)
        isnothing(near) && length(missing_names) == 1 && length(unknown) == 1 && (near = only(missing_names))
        if isnothing(near)
            push!(advice, "remove `$name`")
        else
            push!(advice, "use the name `$near` in place of `$name`")
            push!(renamed, near)
        end
    end
    foreach(name -> name in renamed || push!(advice, "give a value for `$name`, as data or in the call of the model"), missing_names)
    push!(advice, string("the arguments of `", model_name, "` are ", quoted(arguments)))
    throw(ModelError(:arguments, string(model_name), message, advice, nothing, nothing, nothing))
end

# The wrong arguments of a submodel in `y ~ submodel(...)`. One argument has no value: the variable on the left side.
function throw_submodel_arguments_error(model_name, arguments, given)
    quoted(names) = join(("`$name`" for name in names), ", ", " and ")
    free = filter(name -> !(name in given), collect(Symbol, arguments))
    unknown = filter(name -> !(name in arguments), collect(Symbol, given))
    message = string("the arguments do not agree with the submodel `", model_name, "`: ")
    advice = String[]
    if !isempty(unknown)
        message = string(message, "there is no argument ", quoted(unknown), ".")
        for name in unknown
            near = nearest_name(name, free)
            push!(advice, isnothing(near) ? "remove `$name`, or use one of the names $(quoted(free))" : "use the name `$near` in place of `$name`")
        end
    elseif isempty(free)
        message = string(message, "each argument has a value, so no argument is left for the variable on the left side of `~`.")
        push!(advice, "remove the argument that the submodel creates")
    else
        message = string(message, quoted(free), " have no value, but only one argument can be the variable on the left side of `~`.")
        push!(advice, "give a value for all arguments except one")
    end
    push!(advice, string("the arguments of `", model_name, "` are ", quoted(arguments)))
    throw(ModelError(:arguments, string(model_name), message, advice, nothing, nothing, nothing))
end

## A constraint with a name that does not exist

function absent_names_text(context::Context, variables)
    absent = unique(get_name(v) for v in variables if !has_variable(context, get_name(v)))
    known = collect_names!(Set{Symbol}(), context)
    near = [
        string("Did you mean `", nearest_name(name, known), "` in place of `", name, "`?") for
            name in absent if !isnothing(nearest_name(name, known))
    ]
    return string(join(("`$name`" for name in absent), ", "), ". ", join(near, " "))
end
