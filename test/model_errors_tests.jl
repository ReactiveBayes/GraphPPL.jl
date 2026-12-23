@testitem "ModelError: typical mistakes in a model name the statement and say what to try" begin
    import GraphPPL: @model, create_model, ModelError

    using Distributions

    failure(generator) =
        try
            create_model(generator)
            nothing
        catch error
            error
        end

    @model function arithmetic()
        μ ~ Normal(0.0, 1.0)
        z = μ + 1
        x ~ Normal(z, 1.0)
    end
    @model function ordinary_function()
        x[1] ~ Normal(0.0, 1.0)
        x[2] ~ Normal(0.0, 1.0)
        z = exp(x[2])
        y ~ Normal(z, 1.0)
    end
    @model function before_first()
        for i in 1:3
            x[i] ~ Normal(x[i - 1], 1.0)
        end
    end
    @model function not_created()
        x[1] ~ Normal(0.0, 1.0)
        for i in 2:3
            w[i] ~ Normal(x[i], 1.0)
        end
    end
    @model function typo()
        temperature ~ Normal(0.0, 1.0)
        x ~ Normal(temprature, 1.0)
    end
    @model function unknown_distribution()
        x ~ Bernouli(0.5)
    end
    @model function inner(out, in)
        w = 2 * in
        out ~ Normal(w, 1.0)
    end
    @model function outer()
        μ ~ Normal(0.0, 1.0)
        x ~ inner(in = μ)
    end

    @model function after_loop()
        for i in 1:3
            m[i] ~ Normal(0.0, 1.0)
        end
        x ~ Normal(m[1], 1.0)
    end

    cases = [
        (after_loop(), :name, "after_loop", "`m` is created inside a loop", "`local m` before the loop", "x ~ Normal(m[1], 1.0)", UndefVarError),
        (
            arithmetic(),
            :random_variable,
            "arithmetic",
            "`μ + 1` is ordinary Julia code, but `μ` is a variable",
            "z := μ + 1",
            "z = μ + 1",
            MethodError
        ),
        (ordinary_function(), :random_variable, "ordinary_function", "`exp(x[2])`", ":= exp(x[2])", "z = exp(x[2])", MethodError),
        (
            before_first(),
            :index,
            "before_first",
            "`x[0]` does not exist, because the first index is 1",
            "x[1] ~",
            "x[i] ~ Normal(x[i - 1], 1.0)",
            BoundsError
        ),
        (
            not_created(),
            :index,
            "not_created",
            "`x[2]` does not exist yet. At this statement, `x` has 1 element",
            "x[2] ~",
            "w[i] ~ Normal(x[i], 1.0)",
            BoundsError
        ),
        (typo(), :name, "typo", "`temprature` does not exist", "`temperature`", "x ~ Normal(temprature, 1.0)", UndefVarError),
        (
            unknown_distribution(),
            :name,
            "unknown_distribution",
            "`Bernouli` does not exist",
            "`Bernoulli`",
            "x ~ Bernouli(0.5)",
            UndefVarError
        ),
        (outer(), :random_variable, "inner", "`2 * in` is ordinary Julia code", ":= 2 * in", "w = 2 * in", MethodError)
    ]
    for (generator, kind, model, message, advice, line, cause) in cases
        error = failure(generator)
        @test error isa ModelError
        error isa ModelError || continue
        @test error.kind === kind && error.model == model && error.cause isa cause
        text = sprint(showerror, error)
        @test occursin(message, text)
        @test any(line -> occursin(advice, line), error.advice)
        @test occursin(line, text) # the source of the statement
        @test !occursin("VariableRef", text)
        @test count('\n', text) < 14
        # The short text can be in a log, so it has no path
        @test startswith(repr(error), "ModelError(:$kind, \"$model\", ") && !occursin(@__DIR__, repr(error)) && !occursin("Ptr", repr(error))
    end

    # Other errors stay as they are
    @model function other_error()
        x ~ Normal(0.0, 1.0)
        throw(DomainError(1, "from the user"))
    end
    @test failure(other_error()) isa DomainError

    # A plain error keeps its message and gets the location
    @model function condition()
        μ ~ Normal(0.0, 1.0)
        if μ > 0
            x ~ Normal(μ, 1.0)
        end
    end
    @model function twice()
        s ~ Gamma(1.0, 1.0)
        x ~ Normal(s, s)
    end
    for (generator, message, line) in
        ((condition(), "Comparing Factor Graph variable `μ`", "if μ > 0"), (twice(), "duplicate edge", "x ~ Normal(s, s)"))
        error = failure(generator)
        @test error isa ModelError && error.kind === :statement && error.cause isa ErrorException
        @test occursin(message, sprint(showerror, error)) && occursin(line, sprint(showerror, error))
    end
end

@testitem "ModelError: the arguments of a model" begin
    import GraphPPL: @model, create_model, ModelError, nearest_name, edit_distance

    using Distributions

    @model function measurement(y, sigma)
        y ~ Normal(0.0, sigma)
    end
    message(; arguments...) =
        try
            create_model(measurement(; arguments...))
            ""
        catch error
            @test error isa ModelError && error.kind === :arguments
            sprint(showerror, error)
        end
    text = message(sigma = 1.0, x = 2.0)
    @test occursin("`y` has no value, and there is no argument `x`", text) && occursin("use the name `y` in place of `x`", text)
    text = message(sigm = 1.0)
    @test occursin("use the name `sigma` in place of `sigm`", text) && occursin("give a value for `y`", text)
    text = message(sigma = 1.0, y = 1.0, x = 2.0)
    @test occursin("remove `x`", text) && occursin("the arguments of `measurement` are `y` and `sigma`", text)

    @test edit_distance("kitten", "sitting") == 3 && edit_distance("", "abc") == 3 && edit_distance("μ", "μ") == 0
    @test nearest_name(:tua, [:tau, :theta]) === nothing # two of three letters differ in place
    @test nearest_name(:taus, [:tau, :theta]) === :tau
    @test nearest_name(:a, [:b, :c]) === nothing
end

@testitem "A constraint with an unknown name gives the nearest name" begin
    import GraphPPL: @model, @constraints, create_model, with_plugins, PluginsCollection, VariationalConstraintsPlugin

    using Distributions

    @model function two()
        mean_x ~ Normal(0.0, 1.0)
        tau ~ Gamma(1.0, 1.0)
        x ~ Normal(mean_x, tau)
    end
    constraints = @constraints begin
        q(mean_x, taus) = q(mean_x)q(taus)
    end
    generator = with_plugins(two(), PluginsCollection(VariationalConstraintsPlugin(constraints)))
    @test_logs (:warn, r"not present in the context: `taus`. Did you mean `tau` in place of `taus`") match_mode = :any create_model(
        generator
    )
end

@testitem "The name of a file in a message has no cell id of Pluto" begin
    import GraphPPL: source_name
    @test source_name("/home/student/notebook.jl#==#00000011-0000-4000-8000-000000000000") == "notebook.jl"
    @test source_name("/home/student/model.jl") == "model.jl"
    @test source_name(Symbol("REPL[3]")) == "REPL[3]"
end
