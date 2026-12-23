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
        (after_loop(), :name, "after_loop", "`m` is created inside a loop or another block", "`local m` before the block", "x ~ Normal(m[1], 1.0)", UndefVarError),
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

@testitem "ModelError: `dot` with a random variable" begin
    using LinearAlgebra, Distributions
    import GraphPPL: @model, create_model, ModelError

    @model function linear(y, x)
        θ ~ MvNormal([0.0, 0.0], [1.0 0.0; 0.0 1.0])
        z = dot(x, θ)
        y ~ Normal(z, 1.0)
    end

    error = try
        create_model(linear(x = [1.0, 2.0], y = 1.0))
    catch e
        e
    end
    @test error isa ModelError && error.kind === :random_variable
    @test occursin("`z := dot(x, θ)`", sprint(showerror, error))
    @test error.cause isa Union{ArgumentError, StackOverflowError} # the second on Julia 1.10
end

@testitem "ModelError: a function of the user that calls itself without end is not a mistake of the model" begin
    using Distributions
    import GraphPPL: @model, create_model, ModelError

    endless(x) = 1 + endless(x)
    @model function recursive(y)
        θ ~ Normal(0.0, 1.0)
        y ~ Normal(endless(1.0), 1.0)
    end
    @test_throws StackOverflowError create_model(recursive(y = 1.0))
end

@testitem "ModelError: the location is in the model, or absent" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, create_model, with_plugins, PluginsCollection, ModelError

    @model function inner(u, v)
        u ~ Normal(v, 1)
    end
    @model function outer(y)
        v ~ Normal(0, 1)
        y ~ inner(wrong = v)
    end
    caught(f) = try
        f()
    catch e
        e
    end
    error = caught(() -> TestUtils.with_data(outer(); y = 1.0))
    @test error isa ModelError && error.kind === :arguments && !isnothing(error.location)
    @test endswith(first(error.location), "model_errors_tests.jl")

    struct FailingPlugin end
    GraphPPL.on_model!(::FailingPlugin, model) = Base.error("a defect of the plugin")
    @model function simple(y)
        y ~ Normal(0, 1)
    end
    # An error of a plugin is not a mistake in the model, also inside of another macro
    error = caught(() -> @elapsed TestUtils.with_data(with_plugins(simple(), PluginsCollection(FailingPlugin())); y = 1.0))
    @test error isa ErrorException
end

@testitem "The option `statement` and a docstring are allowed on a model" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, create_model

    "A documented model."
    @model function documented(y)
        y ~ Normal(0, 1) where {statement = 1}
    end
    @test TestUtils.with_data(documented(); y = 1.0) isa GraphPPL.Model
    @test occursin("A documented model.", string(@doc documented))
end

@testitem "ModelError: an error in a function that the model calls" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, create_model, ModelError

    caught(generator; data...) = try
        TestUtils.with_data(generator; data...)
    catch e
        e
    end
    unknown_name(a) = a + mm
    own_error(a) = Base.error("a message of the user")
    inner_call(a) = exp(a)
    outer_call(a) = inner_call(a) + 1

    @model function calls(y, f)
        mm ~ Normal(0, 1)
        z = f(1.0)
        y ~ Normal(mm, 1)
    end
    # These are not mistakes in the model, so the error is the original one
    @test caught(calls(f = unknown_name); y = 1.0) isa UndefVarError
    @test caught(calls(f = own_error); y = 1.0) == ErrorException("a message of the user")

    @model function calls_with_variable(y, f)
        mm ~ Normal(0, 1)
        z = f(mm)
        y ~ Normal(mm, 1)
    end
    text = sprint(showerror, caught(calls_with_variable(f = outer_call); y = 1.0))
    @test occursin("`exp(mm)` is ordinary Julia code", text)
    @test occursin(r"The model calls:\n    .*outer_call.*\n    .*inner_call", text)
end

@testitem "ModelError: syntax that needs a value" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, ModelError

    message(generator) = try
        TestUtils.with_data(generator; y = 1.0)
        ""
    catch e
        @test e isa ModelError
        sprint(showerror, e)
    end
    with_keyword(a::Number; k = 1) = a
    @model function range_of(y)
        m ~ Poisson(3)
        for i in 1:m
            y ~ Normal(0, 1)
        end
    end
    @test occursin("`1:m` is a range", message(range_of()))
    @model function array_of(y)
        m ~ Normal(0, 1)
        v = zeros(3)
        v[1] = m
        y ~ Normal(m, 1)
    end
    @test occursin("an array of numbers cannot store it", message(array_of()))
    @model function keyword_of(y)
        m ~ Normal(0, 1)
        z = with_keyword(m; k = 3)
        y ~ Normal(m, 1)
    end
    @test occursin("with_keyword(m, k = 3)` is ordinary", message(keyword_of()))
    @model function index_of(y)
        m ~ Normal(0, 1)
        y ~ Normal(m[1], 1)
    end
    @test occursin("Indexing a single node label `m`", message(index_of()))
    @model function condition_of(y)
        m ~ Bernoulli(0.5)
        if m
            y ~ Normal(0, 1)
        end
    end
    @test occursin("`m` is used as a condition", message(condition_of()))
    @model function lag_of(y)
        x[1] ~ Normal(0, 1)
        for t in 2:4
            x[t] ~ Normal(x[t - 2], 1)
        end
        y ~ Normal(x[4], 1)
    end
    @test occursin("start the loop later", message(lag_of()))
end

@testitem "ModelError: the arguments of a submodel" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, ModelError

    @model function sub(o, input)
        o ~ Normal(input, 1)
    end
    @model function sees_nothing(o, input)
        o ~ Normal(input, tau)
    end
    @model function wrong_name(y)
        a ~ Normal(0, 1)
        y ~ sub(inpu = a)
    end
    @model function extra(y)
        a ~ Normal(0, 1)
        y ~ sub(input = a, other = 1)
    end
    @model function none(y)
        y ~ sub()
    end
    @model function parent_name(y)
        a ~ Normal(0, 1)
        tau ~ Gamma(1, 1)
        tau2 ~ Gamma(1, 1)
        y ~ sees_nothing(input = a)
    end
    for (model, part) in (
        (wrong_name(), "use the name `input` in place of `inpu`"),
        (extra(), "there is no argument `other`"),
        (none(), "only one argument can be the variable on the left side"),
        (parent_name(), "a submodel does not see it")
    )
        error = try
            TestUtils.with_data(model; y = 1.0)
        catch e
            e
        end
        @test error isa ModelError && !isnothing(error.location)
        @test occursin(part, sprint(showerror, error))
    end
end

@testitem "An error does not contain the data" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model

    @model function too_long(y)
        for i in 1:(2 * length(y))
            y[i] ~ Normal(0, 1)
        end
    end
    error = try
        TestUtils.with_data(too_long(); y = fill(0.123456, 10_000))
    catch e
        e
    end
    @test !occursin("0.123456", sprint(showerror, error)) && !occursin("0.123456", repr(error))
    @test occursin("10000-element", sprint(showerror, error))
end

@testitem "The names of a context are the names in the code" begin
    using Distributions
    import GraphPPL: @model, create_model, get_context, collect_names!

    @model function names_of(n)
        local x
        for i in 1:n
            local z ~ Normal(0, 1)
            x[i] ~ Normal(z, 1)
        end
        s := x[1] + 1
        y ~ Normal(exp(s), 1)
    end
    @test collect_names!(Set{Symbol}(), get_context(create_model(names_of(n = 2)))) == Set([:x, :s, :y])
end
