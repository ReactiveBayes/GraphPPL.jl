
import MacroTools: postwalk, prewalk, @capture, walk
using Static

"""
    check_reserved_variable_names_model(expr::Expr)

Check if any of the variable names in the given expression are reserved in the model macro. Reserved variable names are:
- `__parent_options__`
- `__debug__`
- `__model__`
- `__context__`
- `__parent_context__`
- `__lhs_interface__`
- `__rhs_interfaces__`
- `__interfaces__`
- `__n_interfaces__`
- `__options__`
- `__returnval__`
- `__fform__`

# Arguments
- `expr::Expr`: The expression to check for reserved variable names.

# Examples
```jldoctest
julia> check_reserved_variable_names_model(:(__parent_options__ ~ Normal(μ, σ))
ERROR: Variable name in __parent_options__ ~ Normal(μ, σ) cannot be used as it is a reserved variable name in the model macro.
````
"""
function check_reserved_variable_names_model(e::Expr)
    if any(
            reserved_name -> MacroTools.inexpr(e, reserved_name),
            [
                :(__parent_options__),
                :(__debug__),
                :(__model__),
                :(__context__),
                :(__parent_context__),
                :(__lhs_interface__),
                :(__rhs_interfaces__),
                :(__interfaces__),
                :(__n_interfaces__),
                :(__options__),
                :(__returnval__),
                :(__fform__),
            ]
        )
        error("Variable name in $(prettify(e)) cannot be used as it is a reserved variable name in the model macro.")
    end
    return e
end

"""
    save_expression_in_tilde(expr::Expr)

Save the expression found in the tilde syntax in the `created_by` field of the expression. This function also ensures that the `where` clause is always present in the tilde syntax.
"""
function save_expression_in_tilde(e::Expr)
    if @capture(e, (local lhs_ ~ rhs_ where {options__}) | (local lhs_ ~ rhs_))
        options = options === nothing ? [] : options
        return :(local $lhs ~ $rhs where {$(options...), created_by = () -> $(Expr(:quote, prettify(without_statement_info(e))))})
    elseif @capture(e, (local lhs_ .~ rhs_ where {options__}) | (local lhs_ .~ rhs_))
        options = options === nothing ? [] : options
        return :(local $lhs .~ $rhs where {$(options...), created_by = () -> $(Expr(:quote, prettify(without_statement_info(e))))})
    elseif @capture(e, (local lhs_ := rhs_ where {options__}) | (local lhs_ := rhs_))
        options = options === nothing ? [] : options
        return :(local $lhs := $rhs where {$(options...), created_by = () -> $(Expr(:quote, prettify(without_statement_info(e))))})
    elseif @capture(e, (lhs_ ~ rhs_ where {options__}) | (lhs_ ~ rhs_))
        options = options === nothing ? [] : options
        return :($lhs ~ $rhs where {$(options...), created_by = () -> $(Expr(:quote, prettify(without_statement_info(e))))})
    elseif @capture(e, (lhs_ .~ rhs_ where {options__}) | (lhs_ .~ rhs_))
        options = options === nothing ? [] : options
        return :($lhs .~ $rhs where {$(options...), created_by = () -> $(Expr(:quote, prettify(without_statement_info(e))))})
    elseif @capture(e, (lhs_ := rhs_ where {options__}) | (lhs_ := rhs_))
        options = options === nothing ? [] : options
        return :($lhs := $rhs where {$(options...), created_by = () -> $(Expr(:quote, prettify(without_statement_info(e))))})
    else
        return e
    end
end

# For save_expression_in_tilde, we have to walk until we find the tilde syntax once, since we otherwise find tilde syntax twice in the following setting:
# local x ~ Normal(0, 1)
what_walk(::typeof(save_expression_in_tilde)) = walk_until_occurrence(
    (
        :(lhs_ ~ rhs_), :(local lhs_ ~ rhs_), :(lhs_ .~ rhs_), :(local lhs_ .~ rhs_), :(lhs_ := rhs_), :(local lhs_ := rhs_),
    )
)

"""
    get_created_by(options::AbstractArray)

Retrieve the `created_by` option from the given options. Expects the options to be retrieved using the `MacroTools.@capture` macro.
"""
function get_created_by(options::AbstractArray)
    for option in options
        if @capture(option, (name_ = expr_))
            if name == :created_by
                return expr
            end
        end
    end
    error("Contains no `created_by` option.")
end

# The options of an anonymous variable: the `created_by` and the `statement` (if there is one) of the statement around it.
function anonymous_options(created_by, statement)
    options = Any[:(anonymous = true), :(created_by = $created_by)]
    isnothing(statement) || push!(options, statement)
    return options
end

"""
    convert_deterministic_statement(expr::Expr)

Convert a deterministic statement to a tilde statement with the `is_deterministic` option set to `true`.
"""
function convert_deterministic_statement(e::Expr)
    if @capture(e, (lhs_ := rhs_ where {options__}))
        return :($lhs ~ $rhs where {$(options...), is_deterministic = true})
    else
        return e
    end
end

# Ensures that we don't change the `created_by` option as well. This could happen if we have a where clause in the original node definition and it therefore also occcurs in the `created_by` clause
what_walk(::typeof(convert_deterministic_statement)) = walk_until_occurrence(:(lhs_ := rhs_ where {options__}))

"""
    convert_local_statement(expr::Expr)

Converts a statement with the `local` keyword to the creation of an additional variable and the inclusion of this variable in the subsequent tilde expression.
A `local x .~ ...` statement gets the option `is_local = true`, because the number of its variables is known only in `convert_tilde_expression`.
The assignment is `local` too, so a variable of the same name outside of the loop stays the same.
"""
function convert_local_statement(e::Expr)
    if @capture(e, (local lhs_ ~ rhs_ where {options__}))
        return quote
            local $lhs = GraphPPL.add_local_variable_node!(__model__, __context__, $(QuoteNode(lhs)))
            $lhs ~ $rhs where {$(options...)}
        end
    elseif @capture(e, (local lhs_ .~ rhs_ where {options__}))
        lhs isa Symbol || error("Invalid left-hand side in `local $(lhs) .~ ...`. It must be a name without an index, such as `local x .~ ...`.")
        return :($lhs .~ $rhs where {$(options...), is_local = true})
    else
        return e
    end
end

"""
    is_kwargs_expression(e::Expr)

Returns `true` if the given expression `e` is a keyword argument expression, i.e., if its head is either `:kw` or `:parameters`.
"""
function is_kwargs_expression(e::Expr)
    return e.head == :kw || e.head == :parameters
end

"""
    is_kwargs_expression(e::Vector)

Return `true` if all elements in the given vector `e` are keyword argument expressions, i.e., if their heads are either `:kw` or `:parameters`.
"""
function is_kwargs_expression(e::Vector)
    if length(e) > 0
        return sum([is_kwargs_expression(elem) for elem in e]) == length(e)
    else
        return false
    end
end

is_kwargs_expression(e) = false

"""
    split_positional_and_keyword_args(args::Vector)

Split a call's argument list into its positional and keyword parts, returning them as a
`(positional, keywords)` tuple.

Julia writes an explicit `; ...` group into a single leading `:parameters` node, but keyword
arguments written in the comma form stay inline as `:kw` nodes among the positional arguments.
`f(a; b = c)` and `f(a, b = c)` are the same call, so both spellings are normalized here to the
same split. Everything downstream assumes the `:parameters` form, so the comma form has to be
rewritten into it before it reaches `combine_args`.
"""
function split_positional_and_keyword_args(args::Vector)
    positional = Any[]
    keywords = Any[]
    for arg in args
        if arg isa Expr && arg.head === :parameters
            append!(keywords, arg.args)
        elseif arg isa Expr && arg.head === :kw
            push!(keywords, arg)
        else
            push!(positional, arg)
        end
    end
    return positional, keywords
end

"""
    mixed_kwargs_rhs(f, args::Vector, options::Vector)

Rebuild the right-hand side `f(a, b = c) where { ... }` in the canonical form
`f(a; b = c) where { ... }`, or return `nothing` if `args` holds no such mix and the expression
should be left alone.

Returns only the right-hand side, because the three operators this serves do not share an
expression head: `~` and `.~` are `:call`s, while `:=` has its own head.
"""
function mixed_kwargs_rhs(f, args::Vector, options::Vector)
    positional, keywords = split_positional_and_keyword_args(args)
    if isempty(positional) || isempty(keywords)
        return nothing
    end
    return :($f($(positional...); $(keywords...)) where {$(options...)})
end

"""
    reconstruct_call(f, args::Vector)

Rebuild the call `f(args...)` with its keyword arguments in the canonical `:parameters` form.

`convert_anonymous_variables` runs *after* `convert_to_kwargs_expression` in the pipeline, so the
tilde expressions it generates for nested calls never pass through that normalization. Splicing
the captured arguments back verbatim would reintroduce the comma form there, so anything that
generates a new call expression builds it through this function instead.
"""
function reconstruct_call(f, args::Vector)
    positional, keywords = split_positional_and_keyword_args(args)
    return isempty(keywords) ? :($f($(positional...))) : :($f($(positional...); $(keywords...)))
end

"""
    convert_to_kwargs_expression(expr::Expr)

Convert an expression to a keyword argument expression. This function is used in the conversion of tilde and dot-tilde expressions to ensure that the arguments are passed as keyword arguments.
"""
function convert_to_kwargs_expression(e::Expr)
    # Logic for ~ operator
    if @capture(e, (lhs_ ~ f_(; kwargs__) where {options__}))
        return e
    elseif @capture(e, (lhs_ ~ f_(args__) where {options__}))
        if GraphPPL.is_kwargs_expression(args)
            return :($lhs ~ $f(; $(args...)) where {$(options...)})
        else
            # Mixed positional and keyword arguments, e.g. `f(a, b = c)`. Everything downstream
            # expects the keywords in a `:parameters` group, so normalize before giving up.
            rhs = GraphPPL.mixed_kwargs_rhs(f, args, options)
            return isnothing(rhs) ? e : :($lhs ~ $rhs)
        end
        # Logic for .~ operator
    elseif @capture(e, (lhs_ .~ f_(; kwargs__) where {options__}))
        return e
    elseif @capture(e, (lhs_ .~ f_(args__) where {options__}))
        if GraphPPL.is_kwargs_expression(args)
            return :($lhs .~ $f(; $(args...)) where {$(options...)})
        else
            # Mixed positional and keyword arguments, e.g. `f(a, b = c)`. Everything downstream
            # expects the keywords in a `:parameters` group, so normalize before giving up.
            rhs = GraphPPL.mixed_kwargs_rhs(f, args, options)
            return isnothing(rhs) ? e : :($lhs .~ $rhs)
        end
        # Logic for := operator
    elseif @capture(e, (lhs_ := f_(; kwargs__) where {options__}))
        return e
    elseif @capture(e, (lhs_ := f_(args__) where {options__}))
        if GraphPPL.is_kwargs_expression(args)
            return :($lhs := $f(; $(args...)) where {$(options...)})
        else
            # Mixed positional and keyword arguments, e.g. `f(a, b = c)`. Everything downstream
            # expects the keywords in a `:parameters` group, so normalize before giving up.
            rhs = GraphPPL.mixed_kwargs_rhs(f, args, options)
            return isnothing(rhs) ? e : :($lhs := $rhs)
        end
    else
        return e
    end
end

# This is necessary to ensure that we don't change the `created_by` option as well.
what_walk(::typeof(convert_to_kwargs_expression)) = not_created_by

"""
    convert_to_anonymous(e::Expr, created_by)

Convert an expression to an anonymous variable. This function is used to convert function calls in the arguments of node creations to anonymous variables in the graph.
"""
function convert_to_anonymous(e::Expr, created_by, statement = nothing)
    if @capture(e, f_(args__))
        if first(string(f)) == '.'
            sym = gensym(:anon)
            f = Symbol(string(f)[2:end])
            return quote
                let $sym = GraphPPL.create_anonymous_variable!(__model__, __context__)
                    $sym .~ $(reconstruct_call(f, args)) where {$(anonymous_options(created_by, statement)...)}
                end
            end
        end
        sym = gensym(:anon)
        return quote
            let $sym = GraphPPL.create_anonymous_variable!(__model__, __context__)
                $sym ~ $(reconstruct_call(f, args)) where {$(anonymous_options(created_by, statement)...)}
            end
        end
    elseif @capture(e, f_.(args__))
        sym = gensym(:anon)
        return quote
            let $sym = GraphPPL.create_anonymous_variable!(__model__, __context__)
                $sym .~ $(reconstruct_call(f, args)) where {$(anonymous_options(created_by, statement)...)}
            end
        end
    end
    return e
end

convert_to_anonymous(e, created_by, statement = nothing) = e

"""
    convert_anonymous_variables(e::Expr)

Convert a function argument in the right-hand side of an expression to an anonymous variable. This function is used to convert function calls in the arguments of node creations to anonymous variables in the graph.

# Example
    
    ```jldoctest
    julia> convert_anonymous_variables(:(x ~ Normal(μ, sqrt(σ2)) where {created_by=:(Normal(μ, sqrt(σ2)))}))
    :(x ~ (Normal(μ, anon_1 ~ (sqrt(σ2) where {anonymous = true, created_by = $(Expr(:quote, :(Normal(μ, sqrt(σ2)))))})) where (created_by = $(Expr(:quote, :(Normal(μ, sqrt(σ2))))))))
    ```
"""
function convert_anonymous_variables(e::Expr)
    if @capture(e, (lhs_ ~ fform_(nargs__) where {options__}) | (lhs_ .~ fform_(nargs__) where {options__}))
        created_by = get_created_by(options)
        at = findfirst(is_statement_option, options)
        statement = isnothing(at) ? nothing : options[at]
        for (i, narg) in enumerate(nargs)
            nargs[i] = GraphPPL.not_enter_indexed_walk(narg) do argument
                convert_to_anonymous(argument, created_by, statement)
            end
        end
        if @capture(e, (lhs_ ~ fform_(args__) where {options__}))
            return :($lhs ~ $fform($(nargs...)) where {$(options...)})
        elseif @capture(e, (lhs_ .~ fform_(args__) where {options__}))
            return :($lhs .~ $fform($(nargs...)) where {$(options...)})
        end
    end
    return e
end

# This is necessary to ensure that we don't change the `created_by` option as well.
what_walk(::typeof(convert_anonymous_variables)) = walk_until_occurrence(
    (
        :(lhs_ ~ rhs_ where {options__}), :(lhs_ .~ rhs_ where {options__}),
    )
)

"""
    add_get_or_create_expression(e::Expr)

Add code to get or create a variable in the graph. The code generated by this function ensures that the left-hand-side is always defined in the local scope and can be used in `make_node!` afterwards.

# Arguments
- `e::Expr`: The expression to modify.

# Returns
A `quote` block with the modified expression.
"""
function add_get_or_create_expression(e::Expr)
    if @capture(e, (lhs_ ~ rhs_ where {options__}))
        if lhs isa Expr && lhs.head == :tuple
            if is_named_tuple_lhs(lhs)
                # Named-output: (a = m_a, b = m_b) ~ sub(...) — get_or_create the outer (RHS) variables
                creates = map(lhs.args) do elem
                    outer_var_expr = elem.args[2]
                    @capture(outer_var_expr, (var_[index__]) | (var_)) ||
                        error("Invalid named LHS value in $(elem). Value must be in a `var` or `var[index]` form.")
                    generate_get_or_create(var, index, rhs)
                end
            else
                # Positional-output: (m_a, m_b) ~ sub(...)
                creates = map(lhs.args) do elem
                    @capture(elem, (var_[index__]) | (var_)) ||
                        error("Invalid tuple element on LHS: $(elem). Must be in a `var` or `var[index]` form.")
                    generate_get_or_create(var, index, rhs)
                end
            end
            return quote
                $(creates...)
                $e
            end
        else
            @capture(lhs, (var_[index__]) | (var_))
            return quote
                $(generate_get_or_create(var, index, rhs))
                $e
            end
        end
    end
    return e
end

is_named_tuple_lhs(lhs) = false
is_named_tuple_lhs(lhs::Expr) = lhs.head === :tuple && !isempty(lhs.args) && all(elem -> elem isa Expr && elem.head === :(=), lhs.args)

what_walk(::typeof(add_get_or_create_expression)) = not_created_by

"""
    generate_get_or_create(s::Symbol, index::Nothing, rhs)

Generates code to get or create a variable in the graph. This function is used to generate code for variables that are not indexed.

# Arguments
- `s::Symbol`: The symbol representing the variable.
- `index::Nothing`: The index of the variable. This argument is always `nothing`.
- `rhs`: The right-hand side of the statement. It tells the node type for `make_variable_ref`.

# Returns
A `quote` block with the code to get or create the variable in the graph.
"""
generate_get_or_create(s::Symbol, index::Nothing, rhs) = generate_get_or_create(s, :((nothing,)), rhs)

"""
    generate_get_or_create(s::Symbol, index::AbstractArray, rhs)

Generates code to get or create a variable in the graph. This function is used to generate code for variables that are indexed.

# Arguments
- `s::Symbol`: The symbol representing the variable.
- `index::AbstractArray`: The index of the variable.
- `rhs`: The right-hand side of the statement. It tells the node type for `make_variable_ref`.

# Returns
A `quote` block with the code to get or create the variable in the graph.
"""
generate_get_or_create(s::Symbol, index::AbstractArray, rhs) = generate_get_or_create(s, :(($(index...),)), rhs)

function generate_get_or_create(s::Symbol, index::Expr, rhs)
    type = @capture(rhs, (f_()) | (f_(args__) | (f_(; kwargs__)) | (f_(args__; kwargs__)))) ? f : :(GraphPPL.Composite())
    return quote
        $s = if !@isdefined($s)
            GraphPPL.make_variable_ref($type, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), $(QuoteNode(s)), $(index))
        else
            $s
        end
    end
end

function replace_begin_end(e::Symbol)
    if e == :begin
        return :(GraphPPL.FunctionalIndex{:begin}(firstindex))
    elseif e == :end
        return :(GraphPPL.FunctionalIndex{:end}(lastindex))
    end
    return e
end

__guard_f(f::typeof(replace_begin_end), x::Symbol) = f(x)
__guard_f(f::typeof(replace_begin_end), x::Expr) = x

"""
    keyword_expressions_to_named_tuple(keywords::Vector)

Converts a vector of keyword expressions to a named tuple.

# Arguments
- `keywords::Vector`: The vector of keyword expressions.

# Returns
- `NamedTuple`: The named tuple.

# Examples

```julia
julia> keyword_expressions_to_named_tuple([:($(Expr(:kw, :in1, :y))), :($(Expr(:kw, :in2, :z)))])
(in1 = y, in2 = z)
```
"""
function keyword_expressions_to_named_tuple(keywords::Vector)
    result = [Expr(:(=), arg.args[1], arg.args[2]) for arg in keywords]
    return Expr(:tuple, result...)
end

"""
Converts an expression into its proxied equivalent. Used to pass variables in sub-models and create a chain of proxied labels.

```jldoctest
julia> GraphPPL.proxy_args(:(y = x))
:(y = GraphPPL.proxy_label(:x, x, nothing, GraphPPL.False()))
```
"""
function proxy_args end

function proxy_args(arg)
    if @capture(arg, lhs_ = rhs_)
        return proxy_args_lhs_eq_rhs(lhs, rhs)
    elseif @capture(arg, [args__])
        return Expr(:vect, map(proxy_args, args)...)
    elseif @capture(arg, (args__,))
        return Expr(:tuple, map(proxy_args, args)...)
    elseif @capture(arg, GraphPPL.MixedArguments(first_, second_))
        return :(GraphPPL.MixedArguments($(proxy_args(first)), $(proxy_args(second))))
    end
    return proxy_args_rhs(arg)
end

function proxy_args_lhs_eq_rhs(lhs, rhs)
    if !(isa(lhs, Symbol))
        error(lazy"Cannot wrap a ProxyLabel of `$lhs = $rhs` expression. The LHS must be a Symbol.")
    end
    return :($lhs = $(proxy_args_rhs(rhs)))
end

function recursive_rhs_indexing(rhs)
    name = rhs
    while @capture(name, rlabel_[index__] | new(rlabel_[index__]))
        name = rlabel
    end
    if isa(rhs, Symbol)
        return rhs
    elseif @capture(rhs, rlabel_[index__])
        return :(GraphPPL.proxy_label($(QuoteNode(name)), $(recursive_rhs_indexing(rlabel)), $(Expr(:tuple, index...)), GraphPPL.False()))
    elseif @capture(rhs, new(rlabel_[index__]))
        return :(GraphPPL.proxy_label($(QuoteNode(name)), $(recursive_rhs_indexing(rlabel)), $(Expr(:tuple, index...)), GraphPPL.True()))
    elseif @capture(rhs, rlabel_...)
        return :(GraphPPL.proxy_label($(QuoteNode(rlabel)), GraphPPL.Splat($rlabel), nothing, GraphPPL.False())...)
    end
    return :(GraphPPL.proxy_label(:anonymous, $rhs, nothing, GraphPPL.False()))
end

function proxy_args_rhs(rhs)
    if isa(rhs, Symbol)
        return :(GraphPPL.proxy_label($(QuoteNode(rhs)), $rhs, nothing, GraphPPL.False()))
    end
    return recursive_rhs_indexing(rhs)
end

"""
    combine_args(args::Vector, kwargs::Nothing)

Combines a vector of arguments into a single expression.

# Arguments
- `args::Vector`: The vector of arguments.
- `kwargs::Nothing`: The keyword arguments. This argument is always `nothing`.

# Returns
An `Expr` with the combined arguments.
"""
combine_args(args::Vector, kwargs::Nothing) = Expr(:tuple, args...)

"""
    combine_args(args::Vector, kwargs::Vector)

Combines a vector of arguments and a vector of keyword arguments into a single expression.

# Arguments
- `args::Vector`: The vector of arguments.
- `kwargs::Vector`: The vector of keyword arguments.

# Returns
An `Expr` with the combined arguments and keyword arguments.
"""
combine_args(args::Vector, kwargs::Vector) =
if length(args) == 0
    keyword_expressions_to_named_tuple(kwargs)
else
    :(GraphPPL.MixedArguments($(Expr(:tuple, args...)), $(keyword_expressions_to_named_tuple(kwargs))))
end

"""
    combine_args(args::Nothing, kwargs::Nothing)

Returns `nothing`.

# Arguments
- `args::Nothing`: The arguments. This argument is always `nothing`.
- `kwargs::Nothing`: The keyword arguments. This argument is always `nothing`.
"""
combine_args(args::Nothing, kwargs::Nothing) = nothing

combine_broadcast_args(args::Vector, kwargs::Nothing) = quote
    args
end

# Inside the broadcasted expression `args` is the varargs tail of the broadcast closure, holding the
# per-element slice of every combinable argument: the positional ones first, then the keyword values, in
# declaration order. Both halves therefore have to be sliced out of that runtime tuple. Splicing the
# original positional expressions here instead would capture the outer, un-broadcast collections, and
# building the keyword `NamedTuple` out of the whole tuple mismatches its arity.
function combine_broadcast_args(args::Vector, kwargs::Vector)
    kwargs_keys = [arg.args[1] for arg in kwargs]
    if length(args) == 0
        return quote
            NamedTuple{$(Tuple(kwargs_keys))}(args)
        end
    else
        npositional = length(args)
        # A tuple literal and a named-tuple literal, mirroring the non-broadcast `combine_args`, so that
        # `proxy_args` wraps each element in its own `proxy_label` and the two halves stay a `Tuple` and a
        # `NamedTuple` as `MixedArguments{A <: Tuple, K <: NamedTuple}` requires
        positional_args = Expr(:tuple, [:(args[$i]) for i in 1:npositional]...)
        keyword_args = Expr(:tuple, [Expr(:(=), key, :(args[$(npositional + j)])) for (j, key) in enumerate(kwargs_keys)]...)
        return :(GraphPPL.MixedArguments($positional_args, $keyword_args))
    end
end

combine_broadcast_args(args::Nothing, kwargs::Nothing) = nothing

generate_lhs_proxy_label(var, index::Nothing) = quote
    GraphPPL.proxy_label($(QuoteNode(var)), $var, nothing, GraphPPL.True())
end
generate_lhs_proxy_label(var, index::AbstractArray) = quote
    GraphPPL.proxy_label($(QuoteNode(var)), $var, $(Expr(:tuple, index...)), GraphPPL.True())
end

__combine_axes() = Base.OneTo(1)
__combine_axes(any...) = Base.Broadcast.combine_axes(any...)

__check_vectorized_input(any) = last.(any)
__check_vectorized_input(::Tuple{T, <:VariableNodeLabel}) where {T} = error(
    "Cannot broadcast scalar inputs over an unspecified or one-dimensional return array. Did you accidentally make a statement like this: `x ~ Bernoulli(Beta.(1, 1))` without initializing `x`?"
)

"""
    convert_tilde_expression(e::Expr)

Converts a tilde expression to a `make_node!` call. Converts broadcasted tile expressions to `make_node!` calls with nothing as the lhs to indicate that a variable should be created on every broadcasted pass.

# Arguments
- `e::Expr`: The expression to convert.

# Returns
- `Expr`: The converted expression.

# Examples

`x ~ Normal(0, 1) where {created_by = ...}` becomes, without the names of the temporary variables:

```julia
GraphPPL.make_node!(
    __model__, __context__, GraphPPL.FactorNodeCreationOptions((created_by = ...,)), Normal,
    GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()), (0, 1)
)
```
"""
function convert_tilde_expression(e::Expr)
    if @capture(
            e,
            (lhs_ ~ fform_(args__; kwargs__) where {options__}) | (lhs_ ~ fform_(args__) where {options__}) | (lhs_ ~ fform_ where {options__})
        )
        args = GraphPPL.proxy_args(combine_args(args, kwargs))
        options = GraphPPL.options_vector_to_named_tuple(options)
        nodesym = gensym(:node)
        varsym = gensym(:var)
        if lhs isa Expr && lhs.head == :tuple
            if is_named_tuple_lhs(lhs)
                # Named-output: (a = m_a, b = m_b) ~ sub(...) — build a NamedTuple of proxy labels
                proxy_pairs = map(lhs.args) do elem
                    iface_name = elem.args[1]
                    outer_var_expr = elem.args[2]
                    @capture(outer_var_expr, (var_[index__]) | (var_)) ||
                        error("Invalid named LHS value in $(elem). Value must be in a `var` or `var[index]` form.")
                    Expr(:(=), iface_name, generate_lhs_proxy_label(var, index))
                end
                lhs_named = Expr(:tuple, proxy_pairs...)
                return quote
                    begin
                        $nodesym, $varsym = GraphPPL.make_node!(
                            __model__, __context__, GraphPPL.FactorNodeCreationOptions($(options)), $fform, $lhs_named, $args
                        )
                        $varsym
                    end
                end
            else
                # Positional-output: (m_a, m_b) ~ sub(...) — build a plain Tuple of proxy labels
                proxy_labels = map(lhs.args) do elem
                    @capture(elem, (var_[index__]) | (var_)) ||
                        error("Invalid tuple element on LHS: $(elem). Must be in a `var` or `var[index]` form.")
                    generate_lhs_proxy_label(var, index)
                end
                lhs_tuple = Expr(:tuple, proxy_labels...)
                return quote
                    begin
                        $nodesym, $varsym = GraphPPL.make_node!(
                            __model__, __context__, GraphPPL.FactorNodeCreationOptions($(options)), $fform, $lhs_tuple, $args
                        )
                        $varsym
                    end
                end
            end
        else
            @capture(lhs, (var_[index__]) | (var_)) || error("Invalid left-hand side $(lhs). Must be in a `var` or `var[index]` form.")
            return quote
                begin
                    $nodesym, $varsym = GraphPPL.make_node!(
                        __model__, __context__, GraphPPL.FactorNodeCreationOptions($(options)), $fform, $(generate_lhs_proxy_label(var, index)), $args
                    )
                    $varsym
                end
            end
        end
    elseif @capture(e, (lhs_ .~ fform_(args__; kwargs__) where {options__}) | (lhs_ .~ fform_(args__) where {options__}))
        parsed_args = GraphPPL.proxy_args(combine_broadcast_args(args, kwargs))
        is_local = any(option -> option == :(is_local = true), options)
        options = GraphPPL.options_vector_to_named_tuple(filter(option -> option != :(is_local = true), options))
        combinable_args = kwargs === nothing ? args : vcat(args, [kwarg.args[2] for kwarg in kwargs])
        @capture(lhs, (var_[index__]) | (var_)) || error("Invalid left-hand side $(lhs). Must be in a `var` or `var[index]` form.")
        combinablesym = gensym()
        getorcreate_lhs = if is_local
            :(local $var = GraphPPL.add_local_variable_nodes!(__model__, __context__, $(QuoteNode(var)), GraphPPL.__combine_axes($combinablesym...)))
        else
            generate_get_or_create(var, :(GraphPPL.__combine_axes($combinablesym...)), :(($fform)()))
        end
        returnvalsym = gensym()
        return quote
            $combinablesym = ($(combinable_args...),)
            $getorcreate_lhs
            $returnvalsym = broadcast($lhs, $combinablesym...) do ilhs, args...
                return GraphPPL.make_node!(__model__, __context__, GraphPPL.FactorNodeCreationOptions($(options)), $fform, ilhs, $parsed_args)
            end
            GraphPPL.__check_vectorized_input($returnvalsym)
        end
    else
        return e
    end
end

what_walk(::typeof(convert_tilde_expression)) = not_created_by

"""
    options_vector_to_named_tuple(options::AbstractArray)

Converts the array found by pattern matching on the where clause in a tilde expression into a named tuple.

# Arguments
- `options::AbstractArray`: An array of options.

# Returns
- `result`: A named tuple of options.
"""
function options_vector_to_named_tuple(options::AbstractArray)
    parameters = Expr(:parameters)
    parameters.args = map(options) do option
        @capture(option, lhs_ = rhs_) || error("Invalid option $(option). Must be in a `lhs = rhs` form.")
        return Expr(:kw, lhs, rhs)
    end
    return Expr(:tuple, parameters)
end

"""
    get_boilerplate_functions(strategy_type, ms_name, ms_args, num_interfaces)

Returns a quote block containing boilerplate functions for a model macro.

# Arguments
- `strategy_type`: The type of the strategy. The functions are methods for this strategy.
- `ms_name`: The name of the model macro.
- `ms_args`: The arguments of the model macro.
- `num_interfaces`: The number of interfaces of the model macro.

# Returns
- `quote`: A quote block containing the boilerplate functions for the model macro.
"""
function get_boilerplate_functions(strategy_type, ms_name, ms_args, num_interfaces)
    error_msg = "$(ms_name) Composite node cannot be invoked with"
    ms_args = map(arg -> preprocess_interface_expression(arg), ms_args)
    return quote
        Base.@__doc__ function $ms_name end
        GraphPPL.get_interfaces(::$strategy_type, ::typeof($ms_name), val) = error($error_msg * " $val keywords")
        GraphPPL.get_interfaces(::$strategy_type, ::typeof($ms_name), ::GraphPPL.StaticInt{$num_interfaces}) =
            GraphPPL.StaticInterfaces(Tuple($ms_args))
        GraphPPL.get_node_type(::$strategy_type, ::typeof($ms_name)) = GraphPPL.Composite()
        GraphPPL.get_node_behaviour(::$strategy_type, ::typeof($ms_name)) = GraphPPL.Stochastic()
        GraphPPL.get_aliases(::$strategy_type, f::typeof($ms_name)) = (f,)
        GraphPPL.default_strategy(::typeof($ms_name)) = $(GraphPPL.instantiate(strategy_type))
    end
end

preprocess_interface_expression(arg::Symbol; warn = true) = arg
function preprocess_interface_expression(arg::Expr; warn = true)
    if arg.head == :(::)
        if warn
            @warn "Type annotation found in interface $(prettify(arg)). While this will check that $(arg.args[1]) is an $(arg.args[2]), dynamic creation of submodels using multiple dispatch is not supported."
        end
        return arg.args[1]
    else
        error("Encountered expression in interface $(prettify(arg))")
    end
end

function get_make_node_function(model_specification, ms_body, ms_args, ms_name)
    ms_arg_names = map((arg) -> preprocess_interface_expression(arg; warn = false), ms_args)
    init_input_arguments = map(zip(ms_args, ms_arg_names)) do (arg, arg_name)
        return quote
            if !haskey(__interfaces__, $(QuoteNode(arg_name)))
                GraphPPL.throw_arguments_error($(QuoteNode(ms_name)), $(Tuple(ms_arg_names)), keys(__interfaces__))
            end
            $arg = __interfaces__[$(QuoteNode(arg_name))]
        end
    end
    unsupported_positional_arguments_errmsg = """
    The `$(ms_name)` model macro does not support positional arguments. Use keyword arguments `$(ms_name)($(join(map(a -> string(a, " = ..."), ms_arg_names), ", ")))` instead.
    """

    # ModelGenerator saves the source code of the function
    ms_string = string(MacroTools.prewalk(MacroTools.rmlines, model_specification))
    ms_string_symbol = gensym(string(ms_name, :source_code))

    # This function has the lines of the user, so that an error in the model points to the model
    body_function = with_lines_of(
        first_line(ms_body),
        :(
            function GraphPPL.add_terminated_submodel!(
                    __model__::GraphPPL.Model,
                    __context__::GraphPPL.Context,
                    __options__::GraphPPL.FactorNodeCreationOptions,
                    ::typeof($ms_name),
                    __interfaces__::NamedTuple,
                    ::GraphPPL.StaticInt{$(length(ms_args))}
                )
                $(init_input_arguments...)
                $ms_body
            end
        )
    )

    make_node_function = quote
        function GraphPPL.make_node!(
                ::GraphPPL.Composite,
                __model__::GraphPPL.Model,
                __parent_context__::GraphPPL.Context,
                __options__::GraphPPL.FactorNodeCreationOptions,
                ::typeof($ms_name),
                __lhs_interface__::Union{GraphPPL.VariableNodeLabel, GraphPPL.ProxyLabel, GraphPPL.VariableRef},
                __rhs_interfaces__::NamedTuple,
                __n_interfaces__::GraphPPL.StaticInt{$(length(ms_args))}
            )
            all(in($(Tuple(ms_arg_names))), keys(__rhs_interfaces__)) ||
                GraphPPL.throw_submodel_arguments_error($(QuoteNode(ms_name)), $(Tuple(ms_arg_names)), keys(__rhs_interfaces__))
            __interfaces__ = GraphPPL.prepare_interfaces(__model__, $ms_name, __lhs_interface__, __rhs_interfaces__)
            __context__ = GraphPPL.create_child_context(__parent_context__, $ms_name, __options__, __interfaces__)
            __returnval__ = GraphPPL.add_terminated_submodel!(
                __model__, __context__, __options__, $ms_name, __interfaces__, __n_interfaces__
            )
            GraphPPL.set_return_value!(__context__, __returnval__)
            return __context__, __lhs_interface__
        end

        # The number of arguments is wrong
        GraphPPL.make_node!(
            ::GraphPPL.Composite, ::GraphPPL.Model, ::GraphPPL.Context, ::GraphPPL.FactorNodeCreationOptions,
            ::typeof($ms_name), __lhs_interface__::Union{GraphPPL.VariableNodeLabel, GraphPPL.ProxyLabel, GraphPPL.VariableRef},
            __rhs_interfaces__::NamedTuple, ::GraphPPL.StaticInt
        ) = GraphPPL.throw_submodel_arguments_error($(QuoteNode(ms_name)), $(Tuple(ms_arg_names)), keys(__rhs_interfaces__))

        # Multi-output: Tuple LHS (positional)
        function GraphPPL.make_node!(
                ::GraphPPL.Composite,
                __model__::GraphPPL.Model,
                __parent_context__::GraphPPL.Context,
                __options__::GraphPPL.FactorNodeCreationOptions,
                ::typeof($ms_name),
                __lhs_interface__::Tuple,
                __rhs_interfaces__::NamedTuple,
                __n_interfaces__::GraphPPL.StaticInt{$(length(ms_args))}
            )
            __interfaces__ = GraphPPL.prepare_interfaces(__model__, $ms_name, __lhs_interface__, __rhs_interfaces__)
            __context__ = GraphPPL.create_child_context(__parent_context__, $ms_name, __options__, __interfaces__)
            __returnval__ = GraphPPL.add_terminated_submodel!(
                __model__, __context__, __options__, $ms_name, __interfaces__, __n_interfaces__
            )
            GraphPPL.set_return_value!(__context__, __returnval__)
            return __context__, __lhs_interface__
        end

        # Named-output: NamedTuple LHS (kwarg-style)
        function GraphPPL.make_node!(
                ::GraphPPL.Composite,
                __model__::GraphPPL.Model,
                __parent_context__::GraphPPL.Context,
                __options__::GraphPPL.FactorNodeCreationOptions,
                ::typeof($ms_name),
                __lhs_interface__::NamedTuple,
                __rhs_interfaces__::NamedTuple,
                __n_interfaces__::GraphPPL.StaticInt{$(length(ms_args))}
            )
            __interfaces__ = GraphPPL.prepare_interfaces(__model__, $ms_name, __lhs_interface__, __rhs_interfaces__)
            __context__ = GraphPPL.create_child_context(__parent_context__, $ms_name, __options__, __interfaces__)
            __returnval__ = GraphPPL.add_terminated_submodel!(
                __model__, __context__, __options__, $ms_name, __interfaces__, __n_interfaces__
            )
            GraphPPL.set_return_value!(__context__, __returnval__)
            return __context__, __lhs_interface__
        end

        $body_function

        function GraphPPL.add_terminated_submodel!(
                __model__::GraphPPL.Model,
                __context__::GraphPPL.Context,
                __options__::GraphPPL.FactorNodeCreationOptions,
                __fform__::typeof($ms_name),
                __interfaces__::NamedTuple,
                any::GraphPPL.StaticInt{N}
            ) where {N}
            GraphPPL.throw_arguments_error($(QuoteNode(ms_name)), $(Tuple(ms_arg_names)), keys(__interfaces__))
        end

        $(ms_string_symbol)::String = $(ms_string)

        function ($ms_name)(; kwargs...)
            generator = GraphPPL.ModelGenerator($ms_name, kwargs)
            generator = GraphPPL.with_source(generator, $(ms_string_symbol))
            return generator
        end

        function ($ms_name)(args...; kwargs...)
            error($unsupported_positional_arguments_errmsg)
        end
    end
    return make_node_function
end

"""
    default_strategy(model_function)

Returns the default strategy for the given model function. The `@model` macro defines it.
"""
function default_strategy end

"""
    model_macro_interior_pipelines(strategy)

Returns a collection of syntax transformation functions for the `apply_pipeline` function based on a specific strategy.
The functions are being applied to the model in the `model_macro_interior` macro body in the exact same order they are returned.
This function must be implemented by concrete strategy subtypes.
"""
function model_macro_interior_pipelines end

model_macro_interior_pipelines(strategy::AbstractStrategy) =
    throw(GraphPPLInterfaceNotImplemented(model_macro_interior_pipelines, typeof(strategy), AbstractStrategy))

first_line(e) = nothing
first_line(line::LineNumberNode) = line
function first_line(e::Expr)
    for arg in e.args
        line = first_line(arg)
        isnothing(line) || return line
    end
    return nothing
end

# Replaces the line numbers of this file
with_lines_of(line, e) = e
with_lines_of(line::LineNumberNode, e::LineNumberNode) = e.file === Symbol(@__FILE__) ? line : e
with_lines_of(line::LineNumberNode, e::Expr) = Expr(e.head, Any[with_lines_of(line, arg) for arg in e.args]...)

# The generated code has line numbers of the files that generate it. They get the line of the statement in the file of the user, so
# that an error in a statement has this line, also inside a loop. Julia 1.14 needs a line number in each block of the generated code.
source_files(e) = Set{Any}()
source_files(line::LineNumberNode) = Set{Any}((line.file,))
source_files(e::Expr) = mapreduce(source_files, union!, e.args; init = Set{Any}())

keep_lines_of(e, files, line = Ref{Any}(nothing)) = e
function keep_lines_of(e::LineNumberNode, files, line = Ref{Any}(nothing))
    e.file in files && (line[] = e)
    return something(line[], e)
end
function keep_lines_of(e::Expr, files, line = Ref{Any}(nothing))
    e.head in (:quote, :inert) && return e
    return Expr(e.head, Any[keep_lines_of(arg, files, line) for arg in e.args]...)
end

# The pipelines use `created_by = () -> :(...)`. A function for each statement has its own type, so Julia compiles the functions that
# create a node again for each statement, and the time to lower a model is quadratic. The expression itself has one type.
store_created_by(e) = e
function store_created_by(e::Expr)
    if e.head in (:(=), :kw) && e.args[1] === :created_by && e.args[2] isa Expr && e.args[2].head === :->
        body = e.args[2].args[2]
        quoted = body isa Expr && body.head === :block ? last(body.args) : body
        quoted isa Expr && quoted.head === :quote && return Expr(e.head, :created_by, QuoteNode(only(quoted.args)))
    end
    e.head in (:quote, :inert) && return e
    return Expr(e.head, Any[store_created_by(arg) for arg in e.args]...)
end

"""
    model_macro_interior(strategy_type, model_specification)

The function that translates the `model_specification` code into a Julia compatible code block given some strategy.
`strategy_type` is the type of the strategy, not an instance, for example `DefaultStrategy`. The function calls `instantiate(strategy_type)`.
This function must be used within the `@model` macro.
"""
function model_macro_interior(strategy_type, model_specification)
    @capture(
        model_specification, (
            function ms_name_(ms_args__; ms_kwargs__)
                ms_body_
            end
        ) | (
            function ms_name_(ms_args__)
                ms_body_
            end
        )
    ) || error("Model specification language requires full function definition")

    num_interfaces = Base.length(ms_args)
    if !isnothing(ms_kwargs) && length(ms_kwargs) > 0
        # Keyword arguments in a model signature were previously parsed and then silently dropped, with only
        # a warning. The body never saw them, so the only real signal was a later `UndefVarError`. Fail here
        # instead, consistent with how unsupported positional arguments are rejected at the call site.
        kwargs_names = map(kwarg -> (kwarg isa Expr && kwarg.head === :kw) ? kwarg.args[1] : kwarg, ms_kwargs)
        error(
            "The `$(ms_name)` model macro does not support keyword arguments in the model signature, but got $(length(ms_kwargs)): $(join(kwargs_names, ", ")). Declare all model interfaces as positional arguments, `$(ms_name)($(join(ms_args, ", ")))`, they are passed by name at the call site."
        )
    end

    boilerplate_functions = GraphPPL.get_boilerplate_functions(strategy_type, ms_name, ms_args, num_interfaces)
    pipeline_collection = GraphPPL.model_macro_interior_pipelines(instantiate(strategy_type))
    files = source_files(ms_body)
    ms_body = annotate_statements(ms_body, ms_name)
    ms_body = apply_pipeline_collection(ms_body, pipeline_collection)
    ms_body = store_created_by(keep_lines_of(ms_body, files))

    make_node_function = get_make_node_function(model_specification, ms_body, ms_args, ms_name)
    result = quote
        $boilerplate_functions
        $make_node_function
        nothing
    end
    return result
end
