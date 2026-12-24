# A precompile workload: the macros on the usual syntax, a small model, and its pictures. The macros are the part that a user
# waits for, because the first `@model` of a session runs all of the macro code, also with the strategy of an inference package.
# Disable it with the preference of PrecompileTools:
# `PrecompileTools.Preferences.set_preferences!(GraphPPL, "precompile_workload" => false; force = true)`.
module PrecompileWorkload

using ..GraphPPL
using PrecompileTools: @setup_workload, @compile_workload

struct Stochastic end

GraphPPL.get_node_behaviour(::GraphPPL.DefaultStrategy, ::Type{Stochastic}) = GraphPPL.Stochastic()

@setup_workload begin
    # The macros run before the module uses them: what is compiled before the workload is not in the cache
    model = :(
        @model function chain(y, a)
            τ ~ Stochastic(shape = 1.0, rate = 1.0)
            x[1] ~ Stochastic(0.0, a)
            y[1] ~ Stochastic(x[1], τ) where {meta = 1}
            local z
            for i in 2:length(y)
                x[i] ~ Stochastic(a * x[i - 1] + 1, 1.0)
                z := x[i] + a
                y[i] ~ Stochastic(mean = x[i], precision = τ)
            end
            w .~ Stochastic(0.0, 1.0)
            return x
        end
    )
    constraints = :(
        @constraints begin
            q(x, τ) = q(x)q(τ)
            q(x) = q(x[begin]) .. q(x[end])
            q(τ)::Stochastic
            μ(x)::Stochastic
            for q in submodel
                q(x, τ) = q(x)q(τ)
            end
        end
    )
    meta = :(
        @meta begin
            Stochastic(x, τ) -> 1
            x -> 1
            for meta in submodel
                Stochastic(x) -> 1
            end
        end
    )
    @compile_workload begin
        for expression in (model, constraints, meta)
            macroexpand(GraphPPL, expression)
        end
    end
end

GraphPPL.@model function iid(y)
    m ~ Stochastic(0.0, 1.0)
    for i in eachindex(y)
        y[i] ~ Stochastic(m, 1.0)
    end
end

@setup_workload begin
    counter = GraphPPL.HTML_VIEW_COUNTER[]
    @compile_workload begin
        view = GraphPPL.model_view(iid(); y = [1.0, 2.0, 3.0])
        repr(MIME"text/html"(), view)
        repr(MIME"text/plain"(), view)
        GraphPPL.@constraints begin
            q(a, b) = q(a)q(b)
            q(x, y, z) = q(x, y)q(z)
            q(a)::Stochastic
        end
    end
    # The counter is a part of the cache file
    GraphPPL.HTML_VIEW_COUNTER[] = counter
end

end
