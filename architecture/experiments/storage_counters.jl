using GraphPPL, Distributions, BenchmarkTools, Test, Printf
import GraphPPL: @model, AbstractGraphStorage, VariableNodeLabel as VL, FactorNodeLabel as FL
# Lean storage with plain vectors. Shared=true: one counter (S13). Shared=false: one counter per kind.
mutable struct Lean{V,F,E,Shared} <: AbstractGraphStorage{V,F,E}
    vdata::Vector{V}; fdata::Vector{F}; vs::Vector{VL}; fs::Vector{FL}
    v2f::Vector{Vector{FL}}; f2v::Vector{Vector{VL}}; ed::Vector{Vector{E}}; pos::Dict{Int,Dict{Int,Int}}; n::Int; ne::Int
end
struct LeanShared{V,F,E} <: AbstractGraphStorage{V,F,E} end
struct LeanSplit{V,F,E} <: AbstractGraphStorage{V,F,E} end
mk(V,F,E,s) = Lean{V,F,E,s}(V[],F[],VL[],FL[],Vector{FL}[],Vector{VL}[],Vector{E}[],Dict{Int,Dict{Int,Int}}(),0,0)
GraphPPL.create_storage(::Type{LeanShared}, ::Type{V}, ::Type{F}, ::Type{E}) where {V,F,E} = mk(V,F,E,true)
GraphPPL.create_storage(::Type{LeanSplit}, ::Type{V}, ::Type{F}, ::Type{E}) where {V,F,E} = mk(V,F,E,false)
put!(x, i, v) = (length(x) < i && resize!(x, i); @inbounds x[i] = v; nothing)
nextid!(s::Lean{V,F,E,true}, own) where {V,F,E} = (s.n += 1)
nextid!(s::Lean{V,F,E,false}, own) where {V,F,E} = length(own) + 1
function GraphPPL.add_variable!(s::Lean{V}, d::V) where {V}
    i = nextid!(s, s.vs); put!(s.vdata, i, d); push!(s.vs, VL(i)); put!(s.v2f, i, FL[]); VL(i)
end
function GraphPPL.add_factor!(s::Lean{V,F,E}, d::F) where {V,F,E}
    i = nextid!(s, s.fs); put!(s.fdata, i, d); push!(s.fs, FL(i)); put!(s.f2v, i, VL[]); put!(s.ed, i, E[]); FL(i)
end
function position(s::Lean, v, f)
    l = s.f2v[f.label]; length(l) > 32 ? get(s.pos[f.label], v.label, nothing) : findfirst(==(v), l)
end
GraphPPL.has_edge(s::Lean, v::VL, f::FL) = position(s, v, f) !== nothing
function GraphPPL.add_edge!(s::Lean{V,F,E}, v::VL, f::FL, d::E) where {V,F,E}
    position(s, v, f) === nothing || return false
    l = s.f2v[f.label]; push!(s.v2f[v.label], f); push!(l, v); push!(s.ed[f.label], d); s.ne += 1
    n = length(l)
    n == 33 ? (s.pos[f.label] = Dict(l[k].label => k for k in 1:n)) : n > 33 && (s.pos[f.label][v.label] = n)
    true
end
GraphPPL.get_variable_data(s::Lean, v::VL) = s.vdata[v.label]
GraphPPL.get_factor_data(s::Lean, f::FL) = s.fdata[f.label]
GraphPPL.get_edge_data(s::Lean, v::VL, f::FL) = s.ed[f.label][position(s, v, f)]
GraphPPL.get_variables(s::Lean) = GraphPPL.ReadOnlyVector(s.vs)
GraphPPL.get_factors(s::Lean) = GraphPPL.ReadOnlyVector(s.fs)
GraphPPL.variable_neighbors(s::Lean, f::FL) = GraphPPL.ReadOnlyVector(s.f2v[f.label])
GraphPPL.factor_neighbors(s::Lean, v::VL) = GraphPPL.ReadOnlyVector(s.v2f[v.label])
GraphPPL.num_variables(s::Lean) = length(s.vs); GraphPPL.num_factors(s::Lean) = length(s.fs); GraphPPL.num_edges(s::Lean) = s.ne

@model function ssm(n)
    μ ~ Normal(0, 1); σ ~ Gamma(1, 1); x[1] ~ Normal(μ, σ)
    for i in 2:n; x[i] ~ Normal(x[i-1], σ); end
end
mf() = @constraints begin
    q(x) = q(x[begin]) .. q(x[end]); q(x, σ) = q(x)q(σ); q(μ, σ) = q(μ)q(σ)
end
@model function gcv(κ, ω, θ, x, y)
    log_σ := κ * ω + θ; σ := exp(log_σ); y ~ Normal(x, σ)
end
@model function hgf(length)
    κ ~ Normal(0, 1); ω ~ Normal(0, 1); θ ~ Normal(0, 1); x_begin ~ Normal(0, 1)
    means[1] ~ gcv(κ = κ, ω = ω, θ = θ, x = x_begin)
    for i in 2:length; means[i] ~ gcv(κ = κ, ω = ω, θ = θ, x = means[i-1]); end
end
gen(g, c, S) = GraphPPL.with_storage(GraphPPL.with_plugins(g, c === nothing ? GraphPPL.PluginsCollection() : GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin(c))), S)
fp(m) = [(GraphPPL.get_functional_form(GraphPPL.get_factor_data(m,f)), [(string(GraphPPL.get_name(GraphPPL.get_variable_data(m,v))), GraphPPL.get_index(GraphPPL.get_variable_data(m,v)), GraphPPL.get_name(GraphPPL.get_edge_data(m,v,f))) for v in GraphPPL.variable_neighbors(m,f)]) for f in GraphPPL.get_factors(m)]
stores = ("Bipartite" => GraphPPL.BipartiteStorage, "Lean shared" => LeanShared, "Lean split" => LeanSplit)
for (name, g, c) in (("ssm 10000", ssm(n=10_000), nothing), ("ssm 10000 MF", ssm(n=10_000), mf()), ("hgf 1000", hgf(length=1000), nothing))
    ref = nothing
    for round in 1:2, (sn, S) in stores
        gg = gen(g, c, S); m = GraphPPL.create_model(gg)
        round == 1 && (p = fp(m); ref === nothing ? (ref = p) : @assert(isequal(p, ref)))
        b = @benchmark GraphPPL.create_model($gg) evals=1 seconds=1.5 samples=300
        @printf("%-13s round %d %-12s median %6.2f ms  min %6.2f ms  %5.1f MiB  %d allocs\n", name, round, sn, median(b).time/1e6, minimum(b).time/1e6, b.memory/2^20, b.allocs)
    end
end
