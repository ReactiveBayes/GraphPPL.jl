# Model creation on GraphPPL 4.9 and 5.0 with the same model code (quality requirements P1 and P2,
# architecture/10-quality.md). The script uses only the API that both versions have.
#
# Usage: make one environment for each version, with GraphPPL (dev), BenchmarkTools, and Distributions, then
#     BENCH_OUT=v49.csv julia --project=env49 benchmark/compare_with_4_9.jl
#     BENCH_OUT=v50.csv julia --project=env50 benchmark/compare_with_4_9.jl
# Run the two versions in alternation, two times each, and compare the medians.
# `BENCH_QUICK=1` checks only that each model builds, and prints its size.
# Runs on GraphPPL 4.9 (main) and 5.0 (branch): only the shared public API.
const T0 = time()
using GraphPPL
const LOAD = time() - T0
using Distributions, BenchmarkTools, Printf
import GraphPPL: @model

const NEW = isdefined(GraphPPL, :num_factors)
counts(m) = NEW ? (GraphPPL.num_variables(m), GraphPPL.num_factors(m), GraphPPL.num_edges(m)) :
    (count(_ -> true, GraphPPL.variable_nodes(m)), count(_ -> true, GraphPPL.factor_nodes(m)), GraphPPL.Graphs.ne(m))

@model function state_space_model(n)
    μ ~ Normal(0, 1)
    σ ~ Gamma(1, 1)
    x[1] ~ Normal(μ, σ)
    for i in 2:n
        x[i] ~ Normal(x[i - 1], σ)
    end
end
ssm_mf() = @constraints begin
    q(x) = q(x[begin]) .. q(x[end])
    q(x, σ) = q(x)q(σ)
    q(μ, σ) = q(μ)q(σ)
end

@model function gcv(κ, ω, θ, x, y)
    log_σ := κ * ω + θ
    σ := exp(log_σ)
    y ~ Normal(x, σ)
end
@model function hgf(length)
    κ ~ Normal(0, 1); ω ~ Normal(0, 1); θ ~ Normal(0, 1); x_begin ~ Normal(0, 1)
    means[1] ~ gcv(κ = κ, ω = ω, θ = θ, x = x_begin)
    for i in 2:length
        means[i] ~ gcv(κ = κ, ω = ω, θ = θ, x = means[i - 1])
    end
end
hgf_mf() = @constraints begin
    q(means) = q(means[begin]) .. q(means[end])
    for q in gcv
        q(σ, log_σ) = q(σ)q(log_σ)
        q(x, σ, y) = q(x, y)q(σ)
    end
end

@model function chain(y, depth)
    if depth == 0
        y ~ Normal(0, 1)
    else
        μ ~ Normal(0, 1)
        y ~ Normal(μ, 1)
        μ ~ chain(depth = depth - 1)
    end
end
@model function recursive(depth)
    y ~ chain(depth = depth)
end

function dot end
function relu end
@model function neuron(in, out)
    local w
    for i in 1:(length(in))
        w[i] ~ Normal(0.0, 1.0)
    end
    bias ~ Normal(0.0, 1.0)
    unactivated := dot(in, w) + bias
    out := relu(unactivated)
end
@model function layer(in, out, n)
    for i in 1:n
        out[i] ~ neuron(in = in)
    end
end
@model function neural_net(h_size)
    local x
    for i in 1:10
        x[i] ~ Normal(0.0, 1.0)
    end
    h1 ~ layer(in = x, n = h_size)
    h2 ~ layer(in = h1, n = h_size)
    h3 ~ layer(in = h2, n = h_size)
    h4 ~ layer(in = h3, n = h_size)
    out ~ layer(in = h4, n = 5)
end

build(gen, c) = GraphPPL.create_model(
    GraphPPL.with_plugins(
        gen,
        c === nothing ? GraphPPL.PluginsCollection() : GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin(c))
    )
)

# Time to first model (compilation included), in this fresh process
const TTFM = @elapsed build(state_space_model(n = 10), nothing)
const TTFM_C = @elapsed build(state_space_model(n = 10), ssm_mf())

cases = Any[]
for n in (10, 100, 1_000, 10_000)
    push!(cases, ("state space", "none", n, () -> state_space_model(n = n), nothing))
    push!(cases, ("state space", "mean field", n, () -> state_space_model(n = n), ssm_mf()))
end
for n in (10, 100, 1_000)
    push!(cases, ("hierarchical", "none", n, () -> hgf(length = n), nothing))
    push!(cases, ("hierarchical", "mean field", n, () -> hgf(length = n), hgf_mf()))
end
for n in (10, 50, 100)
    push!(cases, ("recursive", "none", n, () -> recursive(depth = n), nothing))
    push!(cases, ("recursive", "MeanField()", n, () -> recursive(depth = n), MeanField()))
end
for n in (4, 16, 32)
    push!(cases, ("neural net", "none", n, () -> neural_net(h_size = n), nothing))
end

out = get(ENV, "BENCH_OUT", "bench.csv")
open(out, "w") do io
    println(io, "model,constraints,n,vars,factors,edges,median_s,min_s,allocs,bytes,samples")
    @printf(io, "_load,,,,,,%.6f,%.6f,,,1\n_ttfm,none,10,,,,%.6f,%.6f,,,1\n_ttfm,mean field,10,,,,%.6f,%.6f,,,1\n", LOAD, LOAD, TTFM, TTFM, TTFM_C, TTFM_C)
    for (name, cname, n, gen, c) in cases
        local m
        try
            m = build(gen(), c)
        catch e
            println(stderr, "FAILED $name $cname $n: ", sprint(showerror, e)[1:min(end, 300)])
            continue
        end
        v, f, e = counts(m)
        if haskey(ENV, "BENCH_QUICK")
            println(stderr, "ok $name $cname $n: $v vars, $f factors, $e edges"); continue
        end
        b = @benchmark build($(gen()), $c) evals = 1 seconds = 5 samples = 200
        @printf(io, "%s,%s,%d,%d,%d,%d,%.6f,%.6f,%d,%d,%d\n", name, cname, n, v, f, e, median(b).time / 1.0e9, minimum(b).time / 1.0e9, b.allocs, b.memory, length(b.times))
        flush(io)
        println(stderr, "done $name $cname $n")
    end
end
