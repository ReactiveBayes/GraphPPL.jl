@testitem "__guard_f" begin
    import GraphPPL.__guard_f

    f(e::Expr) = 10
    @test __guard_f(f, 1) == 1
    @test __guard_f(f, :(1 + 1)) == 10
end

@testitem "apply_pipeline" setup = [TestUtils] begin
    import GraphPPL: apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    @testset "Default `what_walk`" begin
        # `Pipeline` that finds all `Expr` nodes in the AST in the form of `:(x + 1)`
        # And replaces them with `:(x + 2)`
        function pipeline1(e::Expr)
            if e.head == :call && e.args[1] == :+ && e.args[3] === 1
                return Expr(:call, e.args[1], e.args[2], e.args[3] + 1)
            else
                return e
            end
        end

        input = :(x + 1)
        output = :(x + 2)
        @test_expression_generating apply_pipeline(input, pipeline1) output

        input = :(x + y)
        output = :(x + y)
        @test_expression_generating apply_pipeline(input, pipeline1) output

        input = :(x * 1)
        output = :(x * 1)
        @test_expression_generating apply_pipeline(input, pipeline1) output

        input = :(y ~ Normal(x + 1, z))
        output = :(y ~ Normal(x + 2, z))
        @test_expression_generating apply_pipeline(input, pipeline1) output
    end

    @testset "Guarded `what_walk`" begin

        # `Pipeline` that finds all `Expr` nodes in the AST in the form of `:(x + 1)`
        # And replaces them with `:(x + 2)` but guarded not to go inside `~` expression
        function pipeline2(e::Expr)
            if e.head == :call && e.args[1] == :+ && e.args[3] === 1
                return Expr(:call, e.args[1], e.args[2], e.args[3] + 1)
            else
                return e
            end
        end

        GraphPPL.what_walk(::typeof(pipeline2)) = GraphPPL.walk_until_occurrence(:(lhs_ ~ rhs_))

        input = :(x + 1)
        output = :(x + 2)
        @test_expression_generating apply_pipeline(input, pipeline2) output

        input = :(x + y)
        output = :(x + y)
        @test_expression_generating apply_pipeline(input, pipeline2) output

        input = :(x * 1)
        output = :(x * 1)
        @test_expression_generating apply_pipeline(input, pipeline2) output

        # Should not modift this one, since its guarded walk
        input = :(y ~ Normal(x + 1, z))
        output = :(y ~ Normal(x + 1, z))
        @test_expression_generating apply_pipeline(input, pipeline2) output
    end
end

@testitem "check_reserved_variable_names_model" setup = [TestUtils] begin
    import GraphPPL: apply_pipeline, check_reserved_variable_names_model

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: test that reserved variable name __parent_options__ throws an error
    input = quote
        __parent_options__ = 1
        x ~ Normal(0, 1)
    end
    @test_throws ErrorException apply_pipeline(input, check_reserved_variable_names_model)

    # Test 2: test that reserved variable name __debug__ throws an error
    input = quote
        __debug__ = 1
        x ~ Normal(0, 1)
    end
    @test_throws ErrorException apply_pipeline(input, check_reserved_variable_names_model)

    # Each name that the generated code uses is reserved
    for name in (
            :__model__,
            :__context__,
            :__parent_context__,
            :__lhs_interface__,
            :__rhs_interfaces__,
            :__interfaces__,
            :__n_interfaces__,
            :__options__,
            :__returnval__,
            :__fform__,
        )
        input = Expr(:block, :($name = 1), :(x ~ Normal(0, 1)))
        @test_throws ErrorException apply_pipeline(input, check_reserved_variable_names_model)
    end

    # Test 3: test that other variable names do not throw an error
    input = quote
        x = 1
        x ~ Normal(0, 1)
    end
    @test apply_pipeline(input, check_reserved_variable_names_model) == input
end

@testitem "guarded_walk" setup = [TestUtils] begin
    import MacroTools: @capture
    import GraphPPL: guarded_walk

    using GraphPPL, MacroTools, Static, Distributions

    #Test 1: walk with indexing operation as guard
    g_walk = guarded_walk((x) -> x isa Expr && x.head == :ref)

    input = quote
        x[i + 1] + 1
    end

    output = quote
        sum(x[i + 1], 1)
    end

    result = g_walk(input) do x
        if @capture(x, (a_ + b_))
            return :(sum($a, $b))
        else
            return x
        end
    end

    @test_expression_generating result output

    #Test 2: walk with complexer guard function
    custom_guard(x) = x isa Expr && (x.head == :ref || x.head == :call)

    g_walk = guarded_walk(custom_guard)

    input = quote
        x[i + 1] * y[j - 1] + z[k + 2]()
    end

    output = quote
        sum(x[i + 1] * y[j - 1], z[k + 2]())
    end

    result = g_walk(input) do x
        if @capture(x, (a_ + b_))
            return :(sum($a, $b))
        else
            return x
        end
    end

    @test_expression_generating result output

    #Test 3: walk with guard function that always returns true
    g_walk = guarded_walk((x) -> true)

    input = quote
        x[i + 1] + 1
    end

    result = g_walk(input) do x
        if @capture(x, (a_ + b_))
            return :(sum($a, $b))
        else
            return x
        end
    end

    @test_expression_generating result input

    #Test 4: walk with guard function that should not go into body if created_by is key
    g_walk = guarded_walk((x) -> x isa Expr && :created_by ∈ x.args)
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        y ~ Normal(0, 1) where {created_by = (y ~ Normal(0, 1))}
    end
    output = quote
        sum(x, Normal(0, 1) where {created_by = (x ~ Normal(0, 1))})
        sum(y, Normal(0, 1) where {created_by = (y ~ Normal(0, 1))})
    end
    result = g_walk(input) do x
        if @capture(x, (a_ ~ b_))
            return :(sum($a, $b))
        else
            return x
        end
    end
    @test_expression_generating result output
end

@testitem "save_expression_in_tilde" setup = [TestUtils] begin
    import GraphPPL: save_expression_in_tilde, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: save expression in tilde
    input = :(x ~ Normal(0, 1))
    output = :(x ~ Normal(0, 1) where {created_by = () -> :(x ~ Normal(0, 1))})
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 2: save expression in tilde with multiple expressions
    input = quote
        x ~ Normal(0, 1)
        y ~ Normal(0, 1)
    end
    output = quote
        x ~ Normal(0, 1) where {created_by = () -> :(x ~ Normal(0, 1))}
        y ~ Normal(0, 1) where {created_by = () -> :(y ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, save_expression_in_tilde) output

    # Test 3: save expression in tilde with broadcasted operation
    input = :(x .~ Normal(0, 1))
    output = :(x .~ Normal(0, 1) where {created_by = () -> :(x .~ Normal(0, 1))})
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 4: save expression in tilde with multiple broadcast expressions
    input = quote
        x .~ Normal(0, 1)
        y .~ Normal(0, 1)
    end

    output = quote
        x .~ Normal(0, 1) where {created_by = () -> :(x .~ Normal(0, 1))}
        y .~ Normal(0, 1) where {created_by = () -> :(y .~ Normal(0, 1))}
    end

    @test_expression_generating apply_pipeline(input, save_expression_in_tilde) output

    # Test 5: save expression in tilde with deterministic operation
    input = :(x := Normal(0, 1))
    output = :(x := Normal(0, 1) where {created_by = () -> :(x := Normal(0, 1))})
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 6: save expression in tilde with multiple deterministic expressions
    input = quote
        x := Normal(0, 1)
        y := Normal(0, 1)
    end

    output = quote
        x := Normal(0, 1) where {created_by = () -> :(x := Normal(0, 1))}
        y := Normal(0, 1) where {created_by = () -> :(y := Normal(0, 1))}
    end

    @test_expression_generating apply_pipeline(input, save_expression_in_tilde) output

    # Test 7: save expression in tilde with additional options
    input = quote
        x ~ Normal(0, 1) where {q = MeanField()}
        y ~ Normal(0, 1) where {q = MeanField()}
    end
    output = quote
        x ~ Normal(0, 1) where {q = MeanField(), created_by = () -> :(x ~ Normal(0, 1) where {q = MeanField()})}
        y ~ Normal(0, 1) where {q = MeanField(), created_by = () -> :(y ~ Normal(0, 1) where {q = MeanField()})}
    end
    @test_expression_generating apply_pipeline(input, save_expression_in_tilde) output

    # Test 8: with different variable names
    input = :(y ~ Normal(0, 1))
    output = :(y ~ Normal(0, 1) where {created_by = () -> :(y ~ Normal(0, 1))})
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 9: with different parameter options
    input = :(x ~ Normal(0, 1) where {mu = 2.0, sigma = 0.5})
    output = :(x ~ Normal(0, 1) where {mu = 2.0, sigma = 0.5, created_by = () -> :(x ~ Normal(0, 1) where {mu = 2.0, sigma = 0.5})})
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 10: with different parameter options
    input = :(y ~ Normal(0, 1) where {mu = 1.0})
    output = :(y ~ Normal(0, 1) where {mu = 1.0, created_by = () -> :(y ~ Normal(0, 1) where {mu = 1.0})})
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 11: with no parameter options
    input = :(x ~ Normal(0, 1) where {})
    output = :(x ~ Normal(0, 1) where {created_by = () -> :(x ~ Normal(0, 1) where {})})

    # Test 12: check unmatching pattern
    input = quote
        for i in 1:10
            println(i)
            call_some_weird_function()
            x = i
        end
    end
    @test_expression_generating save_expression_in_tilde(input) input

    # Test 13: check matching pattern in loop
    input = quote
        for i in 1:10
            x[i] ~ Normal(0, 1)
        end
    end
    output = quote
        for i in 1:10
            x[i] ~ Normal(0, 1) where {created_by = () -> :(x[i] ~ Normal(0, 1))}
        end
    end
    @test_expression_generating save_expression_in_tilde(input) input

    # Test 14: check local statements
    input = quote
        local x ~ Normal(0, 1)
        local y ~ Normal(0, 1)
    end

    output = quote
        local x ~ (Normal(0, 1)) where {created_by = () -> :(local x ~ Normal(0, 1))}
        local y ~ (Normal(0, 1)) where {created_by = () -> :(local y ~ Normal(0, 1))}
    end

    @test_expression_generating save_expression_in_tilde(input) input

    # Test 15: check arithmetic operations
    input = quote
        x := a + b
    end
    output = quote
        x := (a + b) where {created_by = () -> :(x := a + b)}
    end
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 16: test local for deterministic statement
    input = quote
        local x := a + b
    end
    output = quote
        local x := (a + b) where {created_by = () -> :(local x := a + b)}
    end
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 17: test local for deterministic statement
    input = quote
        local x := (a + b) where {q = q(x)q(a)q(b)}
    end
    output = quote
        local x := (a + b) where {q = q(x)q(a)q(b), created_by = () -> :(local x := (a + b) where {q = q(x)q(a)q(b)})}
    end
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 18: test local for broadcasting statement
    input = quote
        local x .~ Normal(μ, σ)
    end
    output = quote
        local x .~ Normal(μ, σ) where {created_by = () -> :(local x .~ Normal(μ, σ))}
    end
    @test_expression_generating save_expression_in_tilde(input) output

    # Test 19: test local for broadcasting statement
    input = quote
        local x .~ Normal(μ, σ) where {q = q(x)q(μ)q(σ)}
    end
    output = quote
        local x .~ Normal(μ, σ) where {q = q(x)q(μ)q(σ), created_by = () -> :(local x .~ Normal(μ, σ) where {q = q(x)q(μ)q(σ)})}
    end
    @test_expression_generating save_expression_in_tilde(input) output
end

@testitem "get_created_by" setup = [TestUtils] begin
    import GraphPPL.get_created_by

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: only created by
    input = [:(created_by = (x ~ Normal(0, 1)))]
    @test get_created_by(input) == :(x ~ Normal(0, 1))

    # Test 2: created by and other parameters
    input = [:(created_by = (x ~ Normal(0, 1))), :(q = MeanField())]
    @test get_created_by(input) == :(x ~ Normal(0, 1))

    # Test 3: created by and other parameters
    input = [:(created_by = (x ~ Normal(0, 1) where {q} = MeanField())), :(q = MeanField())]
    @test_expression_generating get_created_by(input) :(x ~ Normal(0, 1) where {q} = MeanField())

    @test_throws ErrorException get_created_by([:(q = MeanField())])
end

@testitem "convert_deterministic_statement" setup = [TestUtils] begin
    import GraphPPL: convert_deterministic_statement, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: no deterministic statement
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        y ~ Normal(0, 1) where {created_by = (y ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_deterministic_statement) input

    # Test 2: deterministic statement
    input = quote
        x := Normal(0, 1) where {created_by = (x := Normal(0, 1))}
        y := Normal(0, 1) where {created_by = (y := Normal(0, 1))}
    end
    output = quote
        x ~ Normal(0, 1) where {created_by = (x := Normal(0, 1)), is_deterministic = true}
        y ~ Normal(0, 1) where {created_by = (y := Normal(0, 1)), is_deterministic = true}
    end
    @test_expression_generating apply_pipeline(input, convert_deterministic_statement) output

    # Test case 3: Input expression with multiple matching patterns
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        y := Normal(0, 1) where {created_by = (y := Normal(0, 1))}
        z ~ Bernoulli(0.5) where {created_by = (z := Bernoulli(0.5))}
    end
    output = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        y ~ Normal(0, 1) where {created_by = (y := Normal(0, 1)), is_deterministic = true}
        z ~ Bernoulli(0.5) where {created_by = (z := Bernoulli(0.5))}
    end
    @test_expression_generating apply_pipeline(input, convert_deterministic_statement) output

    # Test case 5: Input expression with multiple matching patterns
    input = quote
        x := (a + b) where {q = q(x)q(a)q(b), created_by = (x := a + b where {q = q(x)q(a)q(b)})}
    end
    output = quote
        x ~ (a + b) where {q = q(x)q(a)q(b), created_by = (x := a + b where {q = q(x)q(a)q(b)}), is_deterministic = true}
    end
    @test_expression_generating apply_pipeline(input, convert_deterministic_statement) output
end

@testitem "convert_local_statement" setup = [TestUtils] begin
    import GraphPPL: convert_local_statement, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: one local statement
    input = quote
        local x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
    end
    output = quote
        local x = GraphPPL.add_local_variable_node!(__model__, __context__, :x)
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_local_statement) output

    # Test 2: two local statements
    input = quote
        local x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        local y ~ Normal(0, 1) where {created_by = (y ~ Normal(0, 1))}
    end
    output = quote
        local x = GraphPPL.add_local_variable_node!(__model__, __context__, :x)
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        local y = GraphPPL.add_local_variable_node!(__model__, __context__, :y)
        y ~ Normal(0, 1) where {created_by = (y ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_local_statement) output

    # Test 3: mixed local and non-local statements
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        local y ~ Normal(0, 1) where {created_by = (y ~ Normal(0, 1))}
    end
    output = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
        local y = GraphPPL.add_local_variable_node!(__model__, __context__, :y)
        y ~ Normal(0, 1) where {created_by = (y ~ Normal(0, 1))}
    end

    @test_expression_generating apply_pipeline(input, convert_local_statement) output
    #Test 4: local statement with multiple matching patterns
    input = quote
        local x ~ Normal(a, b) where {q = q(x)q(a)q(b), created_by = (x ~ Normal(a, b) where {q = q(x)q(a)q(b)})}
    end
    output = quote
        local x = GraphPPL.add_local_variable_node!(__model__, __context__, :x)
        x ~ Normal(a, b) where {q = q(x)q(a)q(b), created_by = (x ~ Normal(a, b) where {q = q(x)q(a)q(b)})}
    end
    @test_expression_generating apply_pipeline(input, convert_local_statement) output

    # Test 5: local statement with broadcasting statement
    input = quote
        local x .~ Normal(μ, σ) where {created_by = (x .~ Normal(μ, σ))}
    end
    output = quote
        x .~ Normal(μ, σ) where {created_by = (x .~ Normal(μ, σ)), is_local = true}
    end
    @test_expression_generating apply_pipeline(input, convert_local_statement) output

    # Test 6: a local broadcasting statement needs a name without an index
    input = quote
        local x[1:2] .~ Normal(μ, σ) where {created_by = (x[1:2] .~ Normal(μ, σ))}
    end
    @test_throws "It must be a name without an index" apply_pipeline(input, convert_local_statement)
end

@testitem "is_kwargs_expression(::AbstractArray)" setup = [TestUtils] begin
    import MacroTools: @capture
    import GraphPPL: is_kwargs_expression

    using GraphPPL, MacroTools, Static, Distributions

    func_def = :(foo(a, b))
    @capture(func_def, (f_(args__)))
    @test !is_kwargs_expression(args)

    func_def = :(foo(a = a, b = b))
    @capture(func_def, (f_(args__)))
    @test is_kwargs_expression(args)

    empty_args = Expr(:tuple)
    @test !is_kwargs_expression(empty_args)

    empty_args = :(foo())
    @capture(empty_args, (f_(args__)))
    @test !is_kwargs_expression(args)

    mixed_args = :(foo(a, b, c = c))
    @capture(mixed_args, (f_(args__)))
    @test !is_kwargs_expression(args)

    nested_args = :(foo(a = a, b = b, c = (d = d)))
    @capture(nested_args, (f_(args__)))
    @test is_kwargs_expression(args)

    kwargs = :(foo(; a = a, b = b))
    @capture(kwargs, (f_(args__)))
    @test is_kwargs_expression(args)

    mixed_args = :(foo(a, b; c = c))
    @capture(mixed_args, (f_(args__)))
    @test !is_kwargs_expression(args)
end

@testitem "convert_to_kwargs_expression" setup = [TestUtils] begin
    import GraphPPL: convert_to_kwargs_expression, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: Input expression with ~ expression and args and kwargs expressions
    input = quote
        x ~ Normal(0, 1; a = 1, b = 2) where {created_by = (x ~ Normal(0, 1; a = 1, b = 2))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 2: Input expression with ~ expression and args and kwargs expressions with symbols
    input = quote
        x ~ Normal(μ, σ; a = τ, b = θ) where {created_by = (x ~ Normal(μ, σ; a = τ, b = θ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 3: Input expression with ~ expression and only kwargs expression
    input = quote
        x ~ Normal(; a = 1, b = 2) where {created_by = (x ~ Normal(; a = 1, b = 2))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 4: Input expression with ~ expression and only kwargs expression with symbols
    input = quote
        x ~ Normal(; a = τ, b = θ) where {created_by = (x ~ Normal(; a = τ, b = θ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 5: Input expression with ~ expression and only args expression
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 6: Input expression with ~ expression and only args expression with symbols
    input = quote
        x ~ Normal(μ, σ) where {created_by = (x ~ Normal(μ, σ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 7: Input expression with ~ expression and named args expression
    input = quote
        x ~ Normal(μ = 0, σ = 1) where {created_by = (x ~ Normal(μ = 0, σ = 1))}
    end
    output = quote
        x ~ Normal(; μ = 0, σ = 1) where {created_by = (x ~ Normal(μ = 0, σ = 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 8: Input expression with ~ expression and named args expression with symbols
    input = quote
        x ~ Normal(μ = μ, σ = σ) where {created_by = (x ~ Normal(μ = μ, σ = σ))}
    end
    output = quote
        x ~ Normal(; μ = μ, σ = σ) where {created_by = (x ~ Normal(μ = μ, σ = σ))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 9: Input expression with .~ expression and args and kwargs expressions
    input = quote
        x .~ Normal(0, 1; a = 1, b = 2) where {created_by = (x .~ Normal(0, 1; a = 1, b = 2))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 10: Input expression with .~ expression and args and kwargs expressions with symbols
    input = quote
        x .~ Normal(μ, σ; a = τ, b = θ) where {created_by = (x .~ Normal(μ, σ; a = τ, b = θ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 11: Input expression with .~ expression and only kwargs expression
    input = quote
        x .~ Normal(; a = 1, b = 2) where {created_by = (x .~ Normal(; a = 1, b = 2))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 12: Input expression with .~ expression and only kwargs expression with symbols
    input = quote
        x .~ Normal(; a = τ, b = θ) where {created_by = (x .~ Normal(; a = τ, b = θ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 13: Input expression with .~ expression and only args expression
    input = quote
        x .~ Normal(0, 1) where {created_by = (x .~ Normal(0, 1))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 14: Input expression with .~ expression and only args expression with symbols
    input = quote
        x .~ Normal(μ, σ) where {created_by = (x .~ Normal(μ, σ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 15: Input expression with .~ expression and named args expression
    input = quote
        x .~ Normal(μ = 0, σ = 1) where {created_by = (x .~ Normal(μ = 0, σ = 1))}
    end
    output = quote
        x .~ Normal(; μ = 0, σ = 1) where {created_by = (x .~ Normal(μ = 0, σ = 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 16: Input expression with .~ expression and named args expression with symbols
    input = quote
        x .~ Normal(μ = μ, σ = σ) where {created_by = (x .~ Normal(μ = μ, σ = σ))}
    end
    output = quote
        x .~ Normal(; μ = μ, σ = σ) where {created_by = (x .~ Normal(μ = μ, σ = σ))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 17: Input expression with := expression and args and kwargs expressions
    input = quote
        x := Normal(0, 1; a = 1, b = 2) where {created_by = (x := Normal(0, 1; a = 1, b = 2))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 18: Input expression with := expression and args and kwargs expressions with symbols
    input = quote
        x := Normal(μ, σ; a = τ, b = θ) where {created_by = (x := Normal(μ, σ; a = τ, b = θ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 19: Input expression with := expression and only kwargs expression
    input = quote
        x := Normal(; a = 1, b = 2) where {created_by = (x := Normal(; a = 1, b = 2))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 20: Input expression with := expression and only kwargs expression with symbols
    input = quote
        x := Normal(; a = τ, b = θ) where {created_by = (x := Normal(; a = τ, b = θ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 21: Input expression with := expression and only args expression
    input = quote
        x := Normal(0, 1) where {created_by = (x := Normal(0, 1))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 22: Input expression with := expression and only args expression with symbols
    input = quote
        x := Normal(μ, σ) where {created_by = (x := Normal(μ, σ))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 23: Input expression with := expression and named args as args expression
    input = quote
        x := Normal(μ = 0, σ = 1) where {created_by = (x := Normal(μ = 0, σ = 1))}
    end
    output = quote
        x := Normal(; μ = 0, σ = 1) where {created_by = (x := Normal(μ = 0, σ = 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 24: Input expression with := expression and named args as args expression with symbols
    input = quote
        x := Normal(μ = μ, σ = σ) where {created_by = (x := Normal(μ = μ, σ = σ))}
    end
    output = quote
        x := Normal(; μ = μ, σ = σ) where {created_by = (x := Normal(μ = μ, σ = σ))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 25: Input expression with ~ expression and additional arguments in where clause
    input = quote
        x ~ Normal(0, 1) where {q = MeanField(), created_by = (x ~ Normal(0, 1)) where {q} = MeanField()}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 26: Input expression with nested call in rhs
    input = quote
        x ~ Normal(Normal(0, 1)) where {created_by = (x ~ Normal(Normal(0, 1)))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 27: Input expression with additional where clause on rhs
    input = quote
        x ~ Normal(μ = μ, σ = σ) where {created_by = (x ~ Normal(μ = μ, σ = σ) where {q = MeanField()}), q = MeanField()}
    end
    output = quote
        x ~ Normal(; μ = μ, σ = σ) where {created_by = (x ~ Normal(μ = μ, σ = σ) where {q = MeanField()}), q = MeanField()}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 28: mixed positional and keyword arguments written in the comma form are split into
    # the keyword form, exactly as if they had been written with an explicit `;`. Previously the
    # `var = v` stayed among the positional arguments and `combine_args` emitted a tuple literal
    # containing a `:kw` node, which is not valid syntax.
    input = quote
        x ~ Normal(m, var = v) where {created_by = (x ~ Normal(m, var = v))}
    end
    output = quote
        x ~ Normal(m; var = v) where {created_by = (x ~ Normal(m, var = v))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 29: the same for `.~`
    input = quote
        x .~ Normal(m, var = v) where {created_by = (x .~ Normal(m, var = v))}
    end
    output = quote
        x .~ Normal(m; var = v) where {created_by = (x .~ Normal(m, var = v))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 30: ... and for `:=`
    input = quote
        x := f(m, s = v) where {created_by = (x := f(m, s = v))}
    end
    output = quote
        x := f(m; s = v) where {created_by = (x := f(m, s = v))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 31: both spellings at once collapse into a single keyword group. Julia puts the explicit
    # `;` group first in the argument list, so the keywords from it lead
    input = quote
        x ~ Normal(m, var = v; mean = q) where {created_by = (x ~ Normal(m, var = v; mean = q))}
    end
    output = quote
        x ~ Normal(m; mean = q, var = v) where {created_by = (x ~ Normal(m, var = v; mean = q))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output

    # Test 32: a call with several positional arguments and several comma-form keywords
    input = quote
        x ~ Normal(μ, σ, a = τ, b = θ) where {created_by = (x ~ Normal(μ, σ, a = τ, b = θ))}
    end
    output = quote
        x ~ Normal(μ, σ; a = τ, b = θ) where {created_by = (x ~ Normal(μ, σ, a = τ, b = θ))}
    end
    @test_expression_generating apply_pipeline(input, convert_to_kwargs_expression) output
end

@testitem "split_positional_and_keyword_args" setup = [TestUtils] begin
    import GraphPPL: split_positional_and_keyword_args
    import MacroTools: @capture

    using GraphPPL, MacroTools, Static, Distributions

    split_of(s) = (@capture(s, f_(args__)); split_positional_and_keyword_args(args))

    # Comma form: the keyword sits inline among the positional arguments as a `:kw` node
    @test split_of(:(foo(a, b = c))) == (Any[:a], Any[Expr(:kw, :b, :c)])

    # Semicolon form: Julia collects it into a leading `:parameters` node instead. Both spellings
    # mean the same call, so both must produce the same split
    @test split_of(:(foo(a; b = c))) == (Any[:a], Any[Expr(:kw, :b, :c)])

    # Both at once -- the `:parameters` group comes first in the argument list
    @test split_of(:(foo(a, b = c; d = e))) == (Any[:a], Any[Expr(:kw, :d, :e), Expr(:kw, :b, :c)])

    # Degenerate cases: nothing to split
    @test split_of(:(foo(a, b))) == (Any[:a, :b], Any[])
    @test split_of(:(foo(a = 1, b = 2))) == (Any[], Any[Expr(:kw, :a, 1), Expr(:kw, :b, 2)])
    @test split_of(:(foo())) == (Any[], Any[])
end

@testitem "convert_to_anonymous" setup = [TestUtils] begin
    import GraphPPL: convert_to_anonymous, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: convert function to anonymous function
    input = quote
        Normal(0, 1)
    end
    created_by = :(x ~ Normal(0, 1))
    output = quote
        let var"#anon" = GraphPPL.create_anonymous_variable!(__model__, __context__)
            var"#anon" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(0, 1)}
        end
    end
    @test_expression_generating convert_to_anonymous(input, created_by) output

    # Test 2: leave number expression
    input = quote
        1
    end
    created_by = :(x ~ Normal(0, 1))
    output = input
    @test_expression_generating convert_to_anonymous(input, created_by) output

    # Test 3: leave symbol expression
    input = quote
        :x
    end
    created_by = :(x ~ Normal(0, 1))
    output = input
    @test_expression_generating convert_to_anonymous(input, created_by) output

    # Test 4: handle broadcasted expression
    input = quote
        Normal.(fill(0, 10), fill(1, 10))
    end
    created_by = :(x ~ Normal(0, 1))
    output = quote
        let var"#anon" = GraphPPL.create_anonymous_variable!(__model__, __context__)
            var"#anon" .~ Normal(fill(0, 10), fill(1, 10)) where {anonymous = true, created_by = x ~ Normal(0, 1)}
        end
    end
    @test_expression_generating convert_to_anonymous(input, created_by) output

    # Test 5: handle broadcasted expression with special cases
    input = quote
        a .+ b
    end
    created_by = :(x ~ Normal(0, 1))
    output = quote
        let var"#anon" = GraphPPL.create_anonymous_variable!(__model__, __context__)
            var"#anon" .~ ((a + b) where {anonymous = true, created_by = x ~ Normal(0, 1)})
        end
    end
    @test_expression_generating convert_to_anonymous(input, created_by) output
end

@testitem "not_enter_indexed_walk" setup = [TestUtils] begin
    import GraphPPL: not_enter_indexed_walk

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: not enter indexed walk
    input = quote
        x[1] ~ y[10 + 1]
    end
    result = not_enter_indexed_walk(input) do x
        @test x != 1
        return x
    end

    # Test 2: not enter indexed walk with begin or end
    input = quote
        x[begin] + x[end]
    end
    result = not_enter_indexed_walk(input) do x
        @test x != :begin && x != :end
        return x
    end
end

@testitem "convert_anonymous_variables" setup = [TestUtils] begin
    import GraphPPL: convert_anonymous_variables, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    #Test 1: Input expression with a function call in rhs arguments
    input = quote
        x ~ Normal(Normal(0, 1), 1) where {created_by = (x ~ Normal(Normal(0, 1), 1))}
    end
    output = quote
        x ~ Normal(
            let var"#anon" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(Normal(0, 1), 1)}
            end,
            1
        ) where {created_by = (x ~ Normal(Normal(0, 1), 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 2: Input expression without pattern matching
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
    end
    output = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 3: Input expression with a function call as kwargs
    input = quote
        x ~ Normal(; μ = Normal(0, 1), σ = 1) where {created_by = (x ~ Normal(; μ = Normal(0, 1), σ = 1))}
    end
    output = quote
        x ~ Normal(;
            μ = let var"#anon" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(; μ = Normal(0, 1), σ = 1)}
            end, σ = 1
        ) where {created_by = (x ~ Normal(; μ = Normal(0, 1), σ = 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 4: Input expression without pattern matching and kwargs
    input = quote
        x ~ Normal(; μ = 0, σ = 1) where {created_by = (x ~ Normal(μ = 0, σ = 1))}
    end
    output = quote
        x ~ Normal(; μ = 0, σ = 1) where {created_by = (x ~ Normal(μ = 0, σ = 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 5: Input expression with multiple function calls in rhs arguments
    input = quote
        x ~ Normal(Normal(0, 1), Normal(0, 1)) where {created_by = (x ~ Normal(Normal(0, 1), Normal(0, 1)))}
    end
    output = quote
        x ~ Normal(
            let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(Normal(0, 1), Normal(0, 1))}
            end,
            let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon2" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(Normal(0, 1), Normal(0, 1))}
            end
        ) where {created_by = (x ~ Normal(Normal(0, 1), Normal(0, 1)))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 6: Input expression with multiple function calls in rhs arguments and kwargs
    input = quote
        x ~ Normal(; μ = Normal(0, 1), σ = Normal(0, 1)) where {created_by = (x ~ Normal(; μ = Normal(0, 1), σ = Normal(0, 1)))}
    end
    output = quote
        x ~ Normal(;
            μ = let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(; μ = Normal(0, 1), σ = Normal(0, 1))}
            end,
            σ = let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon2" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(; μ = Normal(0, 1), σ = Normal(0, 1))}
            end
        ) where {created_by = (x ~ Normal(; μ = Normal(0, 1), σ = Normal(0, 1)))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 7: Input expression with nested function call in rhs arguments
    input = quote
        x ~ Normal(Normal(Normal(0, 1), 1), 1) where {created_by = (x ~ Normal(Normal(Normal(0, 1), 1), 1))}
    end
    output = quote
        x ~ Normal(
            let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" ~ Normal(
                    let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                        var"#anon2" ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(Normal(Normal(0, 1), 1), 1)}
                    end,
                    1
                ) where {anonymous = true, created_by = x ~ Normal(Normal(Normal(0, 1), 1), 1)}
            end,
            1
        ) where {created_by = (x ~ Normal(Normal(Normal(0, 1), 1), 1))}
    end

    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    #Test 8: Input expression with nested function call in rhs arguments and kwargs and additional where clause
    input = quote
        x ~ Normal(
            Normal(Normal(0, 1), 1), 1
        ) where {q = MeanField(), created_by = (x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()})}
    end
    output = quote
        x ~ Normal(
            let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" ~ Normal(
                    let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                        var"#anon2" ~ Normal(
                            0, 1
                        ) where {anonymous = true, created_by = x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()}}
                    end,
                    1
                ) where {anonymous = true, created_by = x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()}}
            end,
            1
        ) where {q = MeanField(), created_by = (x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()})}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    # Test 9: Input expression with arithmetic indexed call on rhs
    input = quote
        x ~ Normal(x[i - 1], 1) where {created_by = (x ~ Normal(y[i - 1], 1))}
    end
    output = input
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    # Test 10: Input expression with broadcasted call
    input = quote
        x .~ Normal(
            Normal(Normal(0, 1), 1), 1
        ) where {q = MeanField(), created_by = (x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()})}
    end
    output = quote
        x .~ Normal(
            let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" ~ Normal(
                    let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                        var"#anon2" ~ Normal(
                            0, 1
                        ) where {anonymous = true, created_by = x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()}}
                    end,
                    1
                ) where {anonymous = true, created_by = x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()}}
            end,
            1
        ) where {q = MeanField(), created_by = (x ~ Normal(Normal(Normal(0, 1), 1), 1) where {q = MeanField()})}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    # Test 11: Input expression with broadcasted call as anonymous variable
    input = quote
        x .~ Normal(f.(y), 1) where {created_by = (x ~ Normal(f.(y), 1))}
    end
    output = quote
        x .~ Normal(
            let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" .~ f(y) where {anonymous = true, created_by = x ~ Normal(f.(y), 1)}
            end,
            1
        ) where {created_by = (x ~ Normal(f.(y), 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    # Test 12: Input expression with nested broadcasted call as anonymous variable
    input = quote
        x .~ Normal(f.(g.(y)), 1) where {created_by = (x ~ Normal(f.(g.(y)), 1))}
    end
    output = quote
        x .~ Normal(
            let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                var"#anon1" .~ f(
                    let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                        var"#anon2" .~ g(y) where {anonymous = true, created_by = x ~ Normal(f.(g.(y)), 1)}
                    end
                ) where {anonymous = true, created_by = x ~ Normal(f.(g.(y)), 1)}
            end,
            1
        ) where {created_by = (x ~ Normal(f.(g.(y)), 1))}
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    input = quote
        y .~ Normal(a .* y .+ b, 1) where {created_by = y .~ Normal(a .* y .+ b, 1)}
    end
    output = quote
        y .~ (
            Normal(
                let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                    var"#anon1" .~ (
                        (
                            let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                var"#anon2" .~ ((a * y) where {anonymous = true, created_by = (y .~ Normal(a .* y .+ b, 1))})
                            end + b
                        ) where {anonymous = true, created_by = (y .~ Normal(a .* y .+ b, 1))}
                    )
                end,
                1
            ) where {(created_by = (y .~ Normal(a .* y .+ b, 1)))}
        )
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output

    input = quote
        y .~ Normal(
            mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2)
        ) where {created_by = (y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2)))}
    end
    output = quote
        (
            y .~ (
                Normal(
                    mean = let var"#anon1" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                        var"#anon1" .~ (
                            (
                                let var"#anon2" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                    var"#anon2" .~ (
                                        (
                                            x * b
                                        ) where {
                                            anonymous = true,
                                            created_by = (y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))),
                                        }
                                    )
                                end + a
                            ) where {
                                anonymous = true,
                                created_by = (y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))),
                            }
                        )
                    end,
                    var = let var"#anon3" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                        var"#anon3" ~ (
                            det(
                                let var"#anon4" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                    var"#anon4" .~ (
                                        (
                                            let var"#anon5" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                                var"#anon5" .~ (
                                                    (
                                                        let var"#anon6" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                                            var"#anon6" ~ (
                                                                diagm(
                                                                    let var"#anon7" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                                                        var"#anon7" ~ (
                                                                            ones(
                                                                                2
                                                                            ) where {
                                                                                anonymous = true,
                                                                                created_by = (
                                                                                    y .~ Normal(
                                                                                        mean = x .* b .+ a,
                                                                                        var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2)
                                                                                    )
                                                                                ),
                                                                            }
                                                                        )
                                                                    end
                                                                ) where {
                                                                    anonymous = true,
                                                                    created_by = (
                                                                        y .~ Normal(
                                                                            mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2)
                                                                        )
                                                                    ),
                                                                }
                                                            )
                                                        end + let var"#anon8" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                                            var"#anon8" ~ (
                                                                diagm(
                                                                    let var"#anon9" = GraphPPL.create_anonymous_variable!(__model__, __context__)
                                                                        var"#anon9" ~ (
                                                                            ones(
                                                                                2
                                                                            ) where {
                                                                                anonymous = true,
                                                                                created_by = (
                                                                                    y .~ Normal(
                                                                                        mean = x .* b .+ a,
                                                                                        var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2)
                                                                                    )
                                                                                ),
                                                                            }
                                                                        )
                                                                    end
                                                                ) where {
                                                                    anonymous = true,
                                                                    created_by = (
                                                                        y .~ Normal(
                                                                            mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2)
                                                                        )
                                                                    ),
                                                                }
                                                            )
                                                        end
                                                    ) where {
                                                        anonymous = true,
                                                        created_by = (
                                                            y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))
                                                        ),
                                                    }
                                                )
                                            end / 2
                                        ) where {
                                            anonymous = true,
                                            created_by = (y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))),
                                        }
                                    )
                                end
                            ) where {
                                anonymous = true,
                                created_by = (y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))),
                            }
                        )
                    end
                ) where {(created_by = (y .~ Normal(mean = x .* b .+ a, var = det((diagm(ones(2)) .+ diagm(ones(2))) ./ 2))))}
            )
        )
    end
    @test_expression_generating apply_pipeline(input, convert_anonymous_variables) output
end

@testitem "proxy_args_rhs" setup = [TestUtils] begin
    import GraphPPL: proxy_args_rhs, apply_pipeline, recursive_rhs_indexing

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: Input expression with a function call in rhs arguments
    input = :x
    output = quote
        GraphPPL.proxy_label(:x, x, nothing, GraphPPL.False())
    end
    @test_expression_generating proxy_args_rhs(input) output

    input = quote
        x[1]
    end
    output = quote
        GraphPPL.proxy_label(:x, x, (1,), GraphPPL.False())
    end
    @test_expression_generating proxy_args_rhs(input) output

    input = quote
        x[1, 2]
    end
    output = quote
        GraphPPL.proxy_label(:x, x, (1, 2), GraphPPL.False())
    end
    @test_expression_generating proxy_args_rhs(input) output

    input = quote
        x[1][1]
    end
    output = quote
        GraphPPL.proxy_label(:x, GraphPPL.proxy_label(:x, x, (1,), GraphPPL.False()), (1,), GraphPPL.False())
    end
    @test_expression_generating proxy_args_rhs(input) output
end

@testitem "add_get_or_create_expression" setup = [TestUtils] begin
    import GraphPPL: add_get_or_create_expression, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    #Test 1: test scalar variable
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (nothing,))
        else
            x
        end
        x ~ (Normal(0, 1) where {(created_by = (x ~ Normal(0, 1)))})
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    #Test 1.1: test scalar variable
    input = quote
        x ~ Gamma(0, 1) where {created_by = (x ~ Gamma(0, 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Gamma, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (nothing,))
        else
            x
        end
        x ~ (Gamma(0, 1) where {(created_by = (x ~ Gamma(0, 1)))})
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    #Test 2: test vector variable
    input = quote
        x[1] ~ Normal(0, 1) where {created_by = (x[1] ~ Normal(0, 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (1,))
        else
            x
        end
        x[1] ~ Normal(0, 1) where {created_by = (x[1] ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    #Test 3: test matrix variable
    input = quote
        x[1, 2] ~ Normal(0, 1) where {created_by = (x[1, 2] ~ Normal(0, 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (1, 2))
        else
            x
        end
        x[1, 2] ~ Normal(0, 1) where {created_by = (x[1, 2] ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    #Test 4: test vector variable with variable as index
    input = quote
        x[i] ~ Normal(0, 1) where {created_by = (x[i] ~ Normal(0, 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (i,))
        else
            x
        end
        x[i] ~ Normal(0, 1) where {created_by = (x[i] ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    #Test 5: test matrix variable with symbol as index
    input = quote
        x[i, j] ~ Normal(0, 1) where {created_by = (x[i, j] ~ Normal(0, 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (i, j))
        else
            x
        end
        x[i, j] ~ Normal(0, 1) where {created_by = (x[i, j] ~ Normal(0, 1))}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    #Test 4: test function call  in parameters on rhs
    sym = gensym(:anon)
    input = quote
        x ~ Normal(
            begin
                $sym ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(Normal(0, 1), 1)}
            end,
            1
        ) where {created_by = (x ~ Normal(Normal(0, 1), 1))}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (nothing,))
        else
            x
        end
        x ~ Normal(
            begin
                $sym = if !(@isdefined($sym))
                    GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), $(QuoteNode(sym)), (nothing,))
                else
                    $sym
                end
                $sym ~ Normal(0, 1) where {anonymous = true, created_by = x ~ Normal(Normal(0, 1), 1)}
            end,
            1
        ) where {created_by = (x ~ Normal(Normal(0, 1), 1))}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    # Test 5: Input expression with VariableNodeLabel on rhs
    input = quote
        y ~ x where {created_by = (y := x), is_deterministic = true}
    end
    output = quote
        y = if !(@isdefined(y))
            GraphPPL.make_variable_ref(GraphPPL.Composite(), __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :y, (nothing,))
        else
            y
        end
        y ~ x where {created_by = (y := x), is_deterministic = true}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output

    # Test 6: Input expression with additional options on rhs
    input = quote
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1) where {q = q(x)q(y)}), q = q(x)q(y)}
    end
    output = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (nothing,))
        else
            x
        end
        x ~ Normal(0, 1) where {created_by = (x ~ Normal(0, 1) where {q = q(x)q(y)}), q = q(x)q(y)}
    end
    @test_expression_generating apply_pipeline(input, add_get_or_create_expression) output
end

@testitem "generate_get_or_create" setup = [TestUtils] begin
    import GraphPPL: generate_get_or_create, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: test scalar variable
    output = generate_get_or_create(:x, nothing, :(Normal(0, 1)))
    desired_result = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (nothing,))
        else
            x
        end
    end
    @test_expression_generating output desired_result

    # Test 2: test vector variable
    output = generate_get_or_create(:x, [1], :(Gamma(0, 1)))
    desired_result = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(Gamma, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (1,))
        else
            x
        end
    end
    @test_expression_generating output desired_result

    # Test 3: test matrix variable
    output = generate_get_or_create(:x, [1, 2], :(unknownsymbol))
    desired_result = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(GraphPPL.Composite(), __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (1, 2))
        else
            x
        end
    end
    @test_expression_generating output desired_result

    # Test 5: test symbol-indexed variable
    output = generate_get_or_create(:x, [:i, :j], :(unknownsymbol))
    desired_result = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(GraphPPL.Composite(), __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (i, j))
        else
            x
        end
    end
    @test_expression_generating output desired_result

    # Test 6: test vector of single symbol
    output = generate_get_or_create(:x, [:i], :(f(argument)))
    desired_result = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(f, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (i,))
        else
            x
        end
    end
    @test_expression_generating output desired_result

    # Test 7: test vector of symbols
    output = generate_get_or_create(:x, [:i, :j], :(f(keyword = 1)))
    desired_result = quote
        x = if !(@isdefined(x))
            GraphPPL.make_variable_ref(f, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :x, (i, j))
        else
            x
        end
    end
    @test_expression_generating output desired_result

    # Test 8: test error if un-unrollable index
    @test_throws MethodError generate_get_or_create(:x, 2, :(Normal()))

    # Test 9: test error if un-unrollable index
    @test_throws MethodError generate_get_or_create(:x, prod(0, 1), :(Normal()))
end

@testitem "keyword_expressions_to_named_tuple" setup = [TestUtils] begin
    import MacroTools: @capture
    import GraphPPL: keyword_expressions_to_named_tuple, apply_pipeline, convert_to_kwargs_expression

    using GraphPPL, MacroTools, Static, Distributions

    expr = [:($(Expr(:kw, :in1, :y))), :($(Expr(:kw, :in2, :z)))]
    @test keyword_expressions_to_named_tuple(expr) == :((in1 = y, in2 = z))

    expr = quote
        x ~ Normal(; μ = 0, σ = 1)
    end
    @capture(expr, (lhs_ ~ f_(; kwargs__)))
    @test keyword_expressions_to_named_tuple(kwargs) == :((μ = 0, σ = 1))

    input = quote
        x ~ Normal(0, 1; a = 1, b = 2) where {created_by = (x ~ Normal(0, 1; a = 1, b = 2))}
    end
    @capture(input, (lhs_ ~ f_(args__; kwargs__) where {options__}))
    @test keyword_expressions_to_named_tuple(kwargs) == :((a = 1, b = 2))

    input = quote
        x ~ Normal(μ, σ; a = 1, b = 2) where {created_by = (x ~ Normal(μ, σ; a = 1, b = 2))}
    end
    @capture(input, (lhs_ ~ f_(args__; kwargs__) where {options__}))
    @test keyword_expressions_to_named_tuple(kwargs) == :((a = 1, b = 2))
end

@testitem "combine_broadcast_args" setup = [TestUtils] begin
    import GraphPPL: combine_broadcast_args

    using GraphPPL, MacroTools, Static, Distributions

    @test_expression_generating combine_broadcast_args([:μ, :σ], nothing) quote
        args
    end
    @test_expression_generating combine_broadcast_args([], [Expr(:kw, :μ, :μ), Expr(:kw, :σ, :σ)]) quote
        NamedTuple{$(:μ, :σ)}(args)
    end
    # Both halves are sliced out of the broadcast closure's `args` tuple: the positional arguments come
    # first, the keyword values after them. Splicing the original expressions (`(μ, σ)`) would capture the
    # outer, un-broadcast collections instead of the per-element slots.
    @test_expression_generating combine_broadcast_args([:μ, :σ], [Expr(:kw, :τ, :τ), Expr(:kw, :θ, :θ)]) quote
        GraphPPL.MixedArguments((args[1], args[2]), (τ = args[3], θ = args[4]))
    end
    @test_expression_generating combine_broadcast_args([:μ], [Expr(:kw, :σ, :σ)]) quote
        GraphPPL.MixedArguments((args[1],), (σ = args[2],))
    end
end

@testitem "convert_tilde_expression" setup = [TestUtils] begin
    import GraphPPL: convert_tilde_expression, apply_pipeline

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: Test regular node creation input
    input = quote
        x ~ sum(0, 1) where {created_by = :(x ~ Normal(0, 1))}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x ~ Normal(0, 1)))),
                sum,
                GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()),
                (
                    GraphPPL.proxy_label(:anonymous, 0, nothing, GraphPPL.False()),
                    GraphPPL.proxy_label(:anonymous, 1, nothing, GraphPPL.False()),
                )
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 2: Test regular node creation input with kwargs
    input = quote
        x ~ sum(; μ = 0, σ = 1) where {created_by = :(x ~ sum(μ = 0, σ = 1))}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x ~ sum(μ = 0, σ = 1)))),
                sum,
                GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()),
                (
                    μ = GraphPPL.proxy_label(:anonymous, 0, nothing, GraphPPL.False()),
                    σ = GraphPPL.proxy_label(:anonymous, 1, nothing, GraphPPL.False()),
                )
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 3: Test regular node creation with indexed input
    input = quote
        x[i] ~ sum(μ[i], σ[i]) where {created_by = :(x[i] ~ sum(μ[i], σ[i]))}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x[i] ~ sum(μ[i], σ[i])))),
                sum,
                GraphPPL.proxy_label(:x, x, (i,), GraphPPL.True()),
                (GraphPPL.proxy_label(:μ, μ, (i,), GraphPPL.False()), GraphPPL.proxy_label(:σ, σ, (i,), GraphPPL.False()))
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 4: Test node creation with anonymous variable
    input = quote
        z ~ (
            Normal(
                let anon_1 = GraphPPL.create_anonymous_variable!(__model__, __context__)
                    anon_1 ~ ((x + 1) where {anonymous = true, created_by = :(z ~ Normal(x + 1, y))})
                end,
                y
            ) where {(created_by = :(z ~ Normal(x + 1, y)))}
        )
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(z ~ Normal(x + 1, y)))),
                Normal,
                GraphPPL.proxy_label(:z, z, nothing, GraphPPL.True()),
                (
                    GraphPPL.proxy_label(
                        :anonymous,
                        let anon_1 = GraphPPL.create_anonymous_variable!(__model__, __context__)
                            begin
                                var"#node2", var"#var2" = GraphPPL.make_node!(
                                    __model__,
                                    __context__,
                                    GraphPPL.FactorNodeCreationOptions((; anonymous = true, created_by = :(z ~ Normal(x + 1, y)))),
                                    +,
                                    GraphPPL.proxy_label(:anon_1, anon_1, nothing, GraphPPL.True()),
                                    (
                                        GraphPPL.proxy_label(:x, x, nothing, GraphPPL.False()),
                                        GraphPPL.proxy_label(:anonymous, 1, nothing, GraphPPL.False()),
                                    )
                                )
                                var"#var2"
                            end
                        end,
                        nothing,
                        GraphPPL.False()
                    ),
                    GraphPPL.proxy_label(:y, y, nothing, GraphPPL.False()),
                )
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 5: Test node creation with non-function on rhs

    input = quote
        x ~ y where {created_by = :(x := y), is_deterministic = true}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x := y), is_deterministic = true)),
                y,
                GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()),
                GraphPPL.proxy_label(:anonymous, $nothing, nothing, GraphPPL.False())
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 6: Test node creation with non-function on rhs with indexed statement

    input = quote
        x[i] ~ y where {created_by = :(x[i] := y), is_deterministic = true}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x[i] := y), is_deterministic = true)),
                y,
                GraphPPL.proxy_label(:x, x, (i,), GraphPPL.True()),
                GraphPPL.proxy_label(:anonymous, $nothing, nothing, GraphPPL.False())
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 7: Test node creation with non-function on rhs with multidimensional array

    input = quote
        x[i, j] ~ y where {created_by = :(x[i, j] := y), is_deterministic = true}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x[i, j] := y), is_deterministic = true)),
                y,
                GraphPPL.proxy_label(:x, x, (i, j), GraphPPL.True()),
                GraphPPL.proxy_label(:anonymous, $nothing, nothing, GraphPPL.False())
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 8: Test node creation with mixed args and kwargs on rhs
    input = quote
        x ~ sum(1, 2; σ = 1, μ = 2) where {created_by = :(x ~ sum(1, 2; σ = 1, μ = 2))}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x ~ sum(1, 2; σ = 1, μ = 2)))),
                sum,
                GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()),
                GraphPPL.MixedArguments(
                    (
                        GraphPPL.proxy_label(:anonymous, 1, nothing, GraphPPL.False()),
                        GraphPPL.proxy_label(:anonymous, 2, nothing, GraphPPL.False()),
                    ),
                    (
                        σ = GraphPPL.proxy_label(:anonymous, 1, nothing, GraphPPL.False()),
                        μ = GraphPPL.proxy_label(:anonymous, 2, nothing, GraphPPL.False()),
                    )
                )
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 9: Test node creation with additional options
    input = quote
        x ~ sum(μ, σ) where {created_by = :(x ~ sum(μ, σ) where {q = q(μ)q(σ)}), q = q(μ)q(σ)}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(x ~ sum(μ, σ) where {q = q(μ)q(σ)}), q = q(μ)q(σ))),
                sum,
                GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()),
                (GraphPPL.proxy_label(:μ, μ, nothing, GraphPPL.False()), GraphPPL.proxy_label(:σ, σ, nothing, GraphPPL.False()))
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 10: Test node creation with kwargs and symbols_to_expression
    input = quote
        y ~ (Normal(; μ = x, σ = σ) where {created_by = :(y ~ Normal(μ = x, σ = σ))})
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(y ~ Normal(μ = x, σ = σ)))),
                Normal,
                GraphPPL.proxy_label(:y, y, nothing, GraphPPL.True()),
                (μ = GraphPPL.proxy_label(:x, x, nothing, GraphPPL.False()), σ = GraphPPL.proxy_label(:σ, σ, nothing, GraphPPL.False()))
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    input = quote
        y ~ prior() where {created_by = :(y ~ prior())}
    end
    output = quote
        begin
            var"#node", var"#var" = GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(y ~ prior()))),
                prior,
                GraphPPL.proxy_label(:y, y, nothing, GraphPPL.True()),
                ()
            )
            var"#var"
        end
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 11: Test node creation with broadcasting call
    input = quote
        a .~ (Normal(μ, σ) where {created_by = :(a .~ Normal(μ, σ))})
    end
    output = quote
        var"#broad" = (μ, σ)
        a = if !(@isdefined(a))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :a, GraphPPL.__combine_axes(var"#broad"...))
        else
            a
        end
        var"#rvar#" = broadcast(a, var"#broad"...) do ilhs, args...
            return GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(a .~ Normal(μ, σ)))),
                Normal,
                ilhs,
                GraphPPL.proxy_label(:anonymous, args, nothing, GraphPPL.False())
            )
        end
        GraphPPL.__check_vectorized_input(var"#rvar#")
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 12: Test node creation with broadcasting call with kwargs
    input = quote
        a .~ (Normal(; μ = μ, σ = σ) where {created_by = :(a .~ Normal(μ = μ, σ = σ))})
    end
    output = quote
        var"#broad" = (μ, σ)
        a = if !(@isdefined(a))
            GraphPPL.make_variable_ref(Normal, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :a, GraphPPL.__combine_axes(var"#broad"...))
        else
            a
        end
        var"#rvar" = broadcast(a, var"#broad"...) do ilhs, args...
            return GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(a .~ Normal(μ = μ, σ = σ)))),
                Normal,
                ilhs,
                GraphPPL.proxy_label(:anonymous, NamedTuple{$(:μ, :σ)}(args), nothing, GraphPPL.False())
            )
        end
        GraphPPL.__check_vectorized_input(var"#rvar")
    end

    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 13: Test node creation with broadcasting call with mixed args and kwargs
    input = quote
        out .~ (some_node(a, b; μ = μ, σ = σ) where {created_by = :(out .~ some_node(a, b; μ = μ, σ = σ),)})
    end
    output = quote
        var"#broad" = (a, b, μ, σ)
        out = if !(@isdefined(out))
            GraphPPL.make_variable_ref(
                some_node, __model__, __context__, GraphPPL.VariableNodeCreationOptions(), :out, GraphPPL.__combine_axes(var"#broad"...)
            )
        else
            out
        end
        var"#rvar" = broadcast(out, var"#broad"...) do ilhs, args...
            return GraphPPL.make_node!(
                __model__,
                __context__,
                GraphPPL.FactorNodeCreationOptions((; created_by = :(out .~ some_node(a, b; μ = μ, σ = σ),))),
                some_node,
                ilhs,
                GraphPPL.MixedArguments(
                    (
                        GraphPPL.proxy_label(:args, args, (1,), GraphPPL.False()),
                        GraphPPL.proxy_label(:args, args, (2,), GraphPPL.False()),
                    ),
                    (
                        μ = GraphPPL.proxy_label(:args, args, (3,), GraphPPL.False()),
                        σ = GraphPPL.proxy_label(:args, args, (4,), GraphPPL.False()),
                    )
                )
            )
        end
        GraphPPL.__check_vectorized_input(var"#rvar")
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output

    # Test 14: Test node creation with splatting inside
    input = quote
        x ~ Normal(v...) where {created_by = :(x ~ Normal(v...))}
    end
    output = quote
        var"#node", var"#var" = GraphPPL.make_node!(
            __model__,
            __context__,
            GraphPPL.FactorNodeCreationOptions((; created_by = :(x ~ Normal(v...)))),
            Normal,
            GraphPPL.proxy_label(:x, x, nothing, GraphPPL.True()),
            (GraphPPL.proxy_label(:v, GraphPPL.Splat(v), nothing, GraphPPL.False())...,)
        )
        var"#var"
    end
    @test_expression_generating apply_pipeline(input, convert_tilde_expression) output
end

@testitem "options_vector_to_factoroptions" setup = [TestUtils] begin
    import GraphPPL: options_vector_to_named_tuple

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: Test with empty input
    input = []
    output = :((;))
    @test options_vector_to_named_tuple(input) == output

    # Test 2: Test with input with two clauses

    input = [:(anonymous = true), :(created_by = :(x ~ Normal(Normal(0, 1), 0)))]
    output = :((; anonymous = true, created_by = :(x ~ Normal(Normal(0, 1), 0))))
    @test options_vector_to_named_tuple(input) == output

    # Test 3: Test with factorized input on rhs
    input = [:(q = q(y_mean)q(y_var)q(y))]
    output = :((; q = q(y_mean)q(y_var)q(y)))
    @test options_vector_to_named_tuple(input) == output

    # Test 4. Test invalid options spec
    input = [:a]
    @test_throws ErrorException options_vector_to_named_tuple(input)

    # Test 5. Test invalid options spec
    input = [:("hello")]
    @test_throws ErrorException options_vector_to_named_tuple(input)
end

@testitem "model_macro_interior" setup = [TestUtils] begin
    using LinearAlgebra, Graphs
    import GraphPPL:
        model_macro_interior,
        create_model,
        get_context,
        get_or_create!,
        make_node!,
        proxy_label,
        add_terminated_submodel!,
        VariableNodeCreationOptions,
        FactorNodeCreationOptions,
        get_variable_data,
        get_factor_data,
        Context

    using GraphPPL, MacroTools, Static, Distributions

    # Test 1: Test regular node creation input
    @model function test_model(μ, σ)
        x ~ sum(μ, σ)
    end
    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    μ = get_or_create!(model, ctx, :μ, nothing)
    σ = get_or_create!(model, ctx, :σ, nothing)
    make_node!(model, ctx, options, test_model, proxy_label(:μ, μ, nothing), (σ = σ,))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4 && GraphPPL.num_edges(model) == 3

    # Test 2: Test regular node creation input with vector
    @model function test_model(μ, σ)
        local x
        for i in 1:10
            x[i] ~ sum(μ, σ)
        end
        y ~ x[1] + x[10]
    end

    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    μ = get_or_create!(model, ctx, :μ, nothing)
    σ = get_or_create!(model, ctx, :σ, nothing)
    make_node!(model, ctx, options, test_model, proxy_label(:μ, μ, nothing), (σ = σ,))
    x = GraphPPL.get_variable(GraphPPL.get_child(ctx, test_model, 1), :x)
    for i in x
        @test isa(i, GraphPPL.VariableNodeLabel) && isa(get_variable_data(model, i), GraphPPL.VariableNodeData)
    end
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 24

    # Test 3: Test regular node creation input with vector with illegal access
    @model function illegal_model(μ, σ)
        local x
        for i in 1:10
            x[i] ~ sum(μ, σ)
        end
        y ~ x[1] + x[10] + x[11]
    end
    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    μ = get_or_create!(model, ctx, :μ, nothing)
    σ = get_or_create!(model, ctx, :σ, nothing)
    @test_throws BoundsError make_node!(model, ctx, options, illegal_model, proxy_label(:μ, μ, nothing), (σ = σ,))

    # Test 4: Test Composite nodes with different number of interfaces
    @model function foo(x, y)
        x ~ y + 1
    end

    input_2 = quote
        function foo(x, y, z)
            x ~ y + z
        end
    end
    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    x = get_or_create!(model, ctx, :x, nothing)
    y = get_or_create!(model, ctx, :y, nothing)
    make_node!(model, ctx, options, foo, proxy_label(:x, x, nothing), (y = y,))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 4 && GraphPPL.num_edges(model) == 3

    # Test 5: Test deep anonymous deterministic function collapses to single node
    @model function model_with_deep_anonymous_call(x, y)
        z ~ Normal(x, Matrix{Float64}(Diagonal(ones(4))))
        y ~ Normal(z, 1)
    end
    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    x = get_or_create!(model, ctx, :x, nothing)
    y = get_or_create!(model, ctx, :y, nothing)
    newctx, _ = make_node!(model, ctx, options, model_with_deep_anonymous_call, proxy_label(:x, x, nothing), (y = y,))

    @test newctx isa Context
    @test newctx !== ctx

    collapsed_nodes = collect(
        filter(collect(GraphPPL.get_variables(model))) do v
            properties = GraphPPL.get_variable_data(model, v)
            return GraphPPL.is_constant(properties) && (
                (GraphPPL.get_value(properties) isa Diagonal && GraphPPL.get_value(properties) == Diagonal(ones(4))) ||
                    (GraphPPL.get_value(properties) isa Vector && GraphPPL.get_value(properties) == ones(4)) ||
                    (GraphPPL.get_value(properties) isa Number && GraphPPL.get_value(properties) == 4)
            )
        end
    )
    @test length(collapsed_nodes) === 0

    # in z ~ Normal(x, Matrix{Float64}(Diagonal(ones(4))))
    matrix_constant = only(
        filter(collect(GraphPPL.get_variables(model))) do v
            properties = GraphPPL.get_variable_data(model, v)
            return GraphPPL.is_constant(properties) && GraphPPL.get_value(properties) == Matrix{Float64}(Diagonal(ones(4)))
        end
    )
    @test GraphPPL.get_value(GraphPPL.get_variable_data(model, matrix_constant)) == Matrix{Float64}(Diagonal(ones(4)))

    # in y ~ Normal(z, 1)
    one_constant = only(
        filter(collect(GraphPPL.get_variables(model))) do v
            properties = GraphPPL.get_variable_data(model, v)
            return GraphPPL.is_constant(properties) && GraphPPL.get_value(properties) == 1
        end
    )
    @test GraphPPL.get_value(GraphPPL.get_variable_data(model, one_constant)) == 1

    connected_variables = count(v -> !isempty(GraphPPL.factor_neighbors(model, v)), GraphPPL.get_variables(model))
    connected_factors = count(f -> !isempty(GraphPPL.variable_neighbors(model, f)), GraphPPL.get_factors(model))
    @test connected_variables + connected_factors == 7 && GraphPPL.num_edges(model) == 6

    # Test add_terminated_submodel!
    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    for i in 1:10
        get_or_create!(model, ctx, :y, i)
    end
    y = get_or_create!(model, ctx, :y, 1)
    GraphPPL.add_terminated_submodel!(model, ctx, options, hgf, (y = y,), static(1))
    @test GraphPPL.has_variable(ctx, :ω_2) && GraphPPL.has_variable(ctx, :x_1) && GraphPPL.has_variable(ctx, :x_2) && GraphPPL.has_variable(ctx, :x_3)

    # Test anonymous variable creation
    model = create_test_model()
    ctx = get_context(model)
    options = FactorNodeCreationOptions()
    for i in 1:10
        get_or_create!(model, ctx, :x, i)
    end
    x_arr = get_or_create!(model, ctx, :x, 1)
    y = get_or_create!(model, ctx, :y, nothing)
    make_node!(model, ctx, options, anonymous_in_loop, proxy_label(:y, y, nothing), (x = x_arr,))
    @test (GraphPPL.num_variables(model) + GraphPPL.num_factors(model)) == 67
end

@testitem "ModelGenerator based constructor is being created" setup = [TestUtils] begin
    import GraphPPL: ModelGenerator

    using GraphPPL, MacroTools, Static, Distributions

    @model function foo(x, y)
        x ~ y + 1
    end

    @test foo(x = 1) isa ModelGenerator
    @test foo(y = 1) isa ModelGenerator
    @test foo(x = 1, y = 1) isa ModelGenerator
end

@testitem "`default_strategy` should be set from the `model_macro_interior`" setup = [TestUtils] begin
    import GraphPPL: default_strategy, model_macro_interior

    using GraphPPL, MacroTools, Static, Distributions

    model_spec = quote
        function hello(a, b, c)
            a ~ Normal(b, c)
        end
    end

    eval(model_macro_interior(TestUtils.TestGraphPPLStrategy, model_spec))

    @test default_strategy(hello) === TestUtils.TestGraphPPLStrategy()
end

@testitem "error message for other number of interfaces" begin
    using GraphPPL
    using Distributions

    import GraphPPL: @model

    @model function somemodel(a, b, c)
        a ~ Normal(b, c)
    end

    @test_throws "the arguments do not agree with the model `somemodel`: `c` has no value" GraphPPL.create_model(somemodel(a = 1, b = 2))

    @model function somemodel(a, b)
        c ~ Normal(b, a)
    end

    @test !isnothing(GraphPPL.create_model(somemodel(a = 1, b = 2)))
end

@testitem "model should warn users against incorrect usages of `=` operator with random variables" begin
    using GraphPPL, Distributions
    import GraphPPL: @model

    @model function somemodel()
        a ~ Normal(0, 1)
        t = exp(a)
        y ~ Normal(0, t)
    end

    @test_throws r"`exp\(.*\)` is ordinary Julia code.*with `:=`"s GraphPPL.create_model(somemodel())
end

@testitem "`@model` should reject keyword arguments in the model signature" setup = [TestUtils] begin
    import GraphPPL: model_macro_interior

    using GraphPPL, MacroTools, Static, Distributions

    # Keyword arguments used to be parsed and then silently dropped with only a warning, so the body
    # never saw them and the user's only signal was a later `UndefVarError`
    kwargs_spec = :(
        function model_with_kwargs(x; a = 1, b = 2)
            y ~ Normal(x, a)
        end
    )

    @test_throws "does not support keyword arguments in the model signature" model_macro_interior(
        TestUtils.TestGraphPPLStrategy, kwargs_spec
    )
    # the offending keyword arguments are named, and the supported form is shown
    @test_throws "but got 2: a, b" model_macro_interior(TestUtils.TestGraphPPLStrategy, kwargs_spec)
    @test_throws "model_with_kwargs(x)" model_macro_interior(TestUtils.TestGraphPPLStrategy, kwargs_spec)

    # positional-only signatures are unaffected
    positional_spec = :(
        function model_without_kwargs(x, a)
            y ~ Normal(x, a)
        end
    )
    @test model_macro_interior(TestUtils.TestGraphPPLStrategy, positional_spec) isa Expr
end
