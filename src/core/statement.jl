"""
    StatementInfo

What the `@model` macro knows about one `~`, `.~`, or `:=` statement: the name of the model function, the number of the
statement in it, the source location, the code, and the headers of the loops around it, from the outside to the inside.
The macro makes one object for each statement, at macro expansion. All nodes that the statement creates share it.
"""
struct StatementInfo
    model::Symbol
    id::Int
    file::Symbol
    line::Int
    code::String
    loops::Vector{String}
end

# The name of a source file for a message. Pluto adds `#==#` and the id of the cell to the name, which says nothing to a reader.
source_name(file) = first(split(basename(string(file)), "#==#"))

Base.show(io::IO, s::StatementInfo) = print(io, "`", s.code, "` (", s.model, ", ", source_name(s.file), ":", s.line, ")")

is_statement(e) = false
is_statement(e::Expr) = (e.head === :call && length(e.args) == 3 && e.args[1] in (:~, :.~)) || e.head === :(:=)

# Adds the option `__statement__ = StatementInfo(...)` to each statement of a model body.
function annotate_statements(body, model::Symbol)
    id = Ref(0)
    location = Ref(LineNumberNode(0, :none))
    return annotate_statements(body, model, id, location, String[])
end

annotate_statements(e, model, id, location, loops) = e
annotate_statements(e::LineNumberNode, model, id, location, loops) = (location[] = e)
function annotate_statements(e::Expr, model, id, location, loops)
    if is_statement(e)
        code = string(MacroTools.prettify(e))
        info = StatementInfo(model, id[] += 1, something(location[].file, :none), location[].line, code, copy(loops))
        rhs = e.args[end]
        option = :(__statement__ = $info)
        rhs = rhs isa Expr && rhs.head === :where ? Expr(:where, rhs.args..., option) : Expr(:where, rhs, option)
        return Expr(e.head, e.args[1:(end - 1)]..., rhs)
    elseif e.head === :macrocall && e.args[1] in TRANSPARENT_MACROS
        return Expr(:macrocall, e.args[1:(end - 1)]..., annotate_statements(e.args[end], model, id, location, loops))
    elseif e.head in (:quote, :->, :function, :macrocall)
        return e
    elseif e.head in (:for, :while)
        return Expr(e.head, e.args[1], annotate_statements(e.args[2], model, id, location, [loops; loop_header(e)]))
    end
    args = Any[annotate_statements(arg, model, id, location, loops) for arg in e.args]
    # The pipeline replaces a block that has only one statement, and then the line of the statement is lost. The `nothing` prevents this.
    if e.head === :block && count(arg -> !(arg isa LineNumberNode), args) == 1 && any(arg -> arg isa Expr && is_statement(arg), args)
        pushfirst!(args, nothing)
    end
    return Expr(e.head, args...)
end

# Macros that do not change the meaning of the statements in them
const TRANSPARENT_MACROS = (Symbol("@inbounds"), Symbol("@simd"), Symbol("@views"), Symbol("@fastmath"))

# `i in 1:3, j in 1:4`, or `while t < 3`
function loop_header(e::Expr)
    e.head === :while && return string("while ", MacroTools.prettify(e.args[1]))
    iterators = e.args[1].head === :block ? filter(arg -> arg isa Expr, e.args[1].args) : [e.args[1]]
    return join((string(MacroTools.prettify(i.args[1]), " in ", MacroTools.prettify(i.args[2])) for i in iterators), ", ")
end

is_statement_option(option) = option isa Expr && option.head in (:(=), :kw) && option.args[1] === :__statement__

# The statement as the user wrote it, without the option that `annotate_statements` added.
without_statement_info(e) = e
function without_statement_info(e::Expr)
    if e.head === :block # `@capture` also matches a block with one statement, for example the body of a loop
        statements = filter(arg -> !(arg isa LineNumberNode), e.args)
        return length(statements) == 1 ? without_statement_info(only(statements)) : e
    end
    e.head === :local && return Expr(:local, map(without_statement_info, e.args)...)
    (is_statement(e) && e.args[end] isa Expr && e.args[end].head === :where) || return e
    options = filter(!is_statement_option, e.args[end].args[2:end])
    rhs = isempty(options) ? e.args[end].args[1] : Expr(:where, e.args[end].args[1], options...)
    return Expr(e.head, e.args[1:(end - 1)]..., rhs)
end
