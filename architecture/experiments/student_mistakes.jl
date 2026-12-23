using RxInfer
y = randn(10)
cases = Pair{String,Function}[]
add(f, n) = push!(cases, n => f)
add("1 typo in variable") do
    @eval @model function m1(y); mu ~ Normal(mean=0.0, var=1.0); for i in eachindex(y); y[i] ~ Normal(mean=mux, var=1.0); end; end
    @eval infer(model=m1(), data=(y=y,))
end
add("2 = instead of ~ / plain arithmetic assign") do
    @eval @model function m2(y); mu ~ Normal(mean=0.0, var=1.0); z = mu + 1; y ~ Normal(mean=z, var=1.0); end
    @eval infer(model=m2(), data=(y=1.0,))
end
add("3 wrong keyword") do
    @eval @model function m3(y); mu ~ Normal(mean=0.0, variance=1.0); y ~ Normal(mean=mu, var=1.0); end
    @eval infer(model=m3(), data=(y=1.0,))
end
add("4 positional Normal") do
    @eval @model function m4(y); mu ~ Normal(0.0, 1.0); y ~ Normal(mu, 1.0); end
    @eval infer(model=m4(), data=(y=1.0,))
end
add("5 data name mismatch") do
    @eval @model function m5(y); mu ~ Normal(mean=0.0, var=1.0); y ~ Normal(mean=mu, var=1.0); end
    @eval infer(model=m5(), data=(x=1.0,))
end
add("6 x[i-1] at i=1") do
    @eval @model function m6(y); for i in eachindex(y); x[i] ~ Normal(mean=x[i-1], var=1.0); y[i] ~ Normal(mean=x[i], var=1.0); end; end
    @eval infer(model=m6(), data=(y=y,))
end
add("7 x[i+1] never created") do
    @eval @model function m7(y); x[1] ~ Normal(mean=0.0, var=1.0); for i in 2:length(y); y[i] ~ Normal(mean=x[i], var=1.0); end; end
    @eval infer(model=m7(), data=(y=y,))
end
add("8 same variable twice") do
    @eval @model function m8(y); s ~ Gamma(1.0,1.0); y ~ Normal(mean=s, var=s); end
    @eval infer(model=m8(), data=(y=1.0,))
end
add("9 unknown distribution") do
    @eval @model function m9(y); mu ~ Gausian(0.0, 1.0); y ~ Normal(mean=mu, var=1.0); end
    @eval infer(model=m9(), data=(y=1.0,))
end
add("10 missing constraints/no rule") do
    @eval @model function m10(y); mu ~ Normal(mean=0.0, var=1.0); t ~ Gamma(1.0,1.0); for i in eachindex(y); y[i] ~ Normal(mean=mu, precision=t); end; end
    @eval infer(model=m10(), data=(y=y,))
end
add("11 constraints without init") do
    @eval @model function m11(y); mu ~ Normal(mean=0.0, var=1.0); t ~ Gamma(1.0,1.0); for i in eachindex(y); y[i] ~ Normal(mean=mu, precision=t); end; end
    @eval infer(model=m11(), data=(y=y,), constraints=MeanField(), iterations=3)
end
add("12 non-conjugate prior") do
    @eval @model function m12(y); p ~ Normal(mean=0.0, var=1.0); y ~ Bernoulli(p); end
    @eval infer(model=m12(), data=(y=1.0,))
end
add("13 if on random variable") do
    @eval @model function m13(y); mu ~ Normal(mean=0.0, var=1.0); if mu > 0; y ~ Normal(mean=mu, var=1.0); else; y ~ Normal(mean=0.0, var=1.0); end; end
    @eval infer(model=m13(), data=(y=1.0,))
end
add("14 constraint names absent var") do
    @eval @model function m14(y); mu ~ Normal(mean=0.0, var=1.0); t ~ Gamma(1.0,1.0); y ~ Normal(mean=mu, precision=t); end
    @eval infer(model=m14(), data=(y=1.0,), constraints=(@constraints begin; q(mu, tau)=q(mu)q(tau); end))
end
add("15 function call on RV with := missing") do
    @eval @model function m15(y); x ~ Normal(mean=0.0, var=1.0); y ~ Normal(mean=exp(x), var=1.0); end
    @eval infer(model=m15(), data=(y=1.0,))
end
add("16 dimension mismatch") do
    @eval @model function m16(y); x ~ MvNormal(mean=zeros(2), covariance=[1.0 0; 0 1]); y ~ MvNormal(mean=x, covariance=[1.0 0 0;0 1 0;0 0 1]); end
    @eval infer(model=m16(), data=(y=[1.0,2.0,3.0],))
end
for (n, f) in cases
    println("\n### ", n)
    try
        r = Base.invokelatest(f); println("NO ERROR -> ", first(replace(sprint(show, r), r"\s+" => " "), 160))
    catch e
        e isa LoadError && (e = e.error)
        msg = sprint(showerror, e); fr = stacktrace(catch_backtrace())
        println(typeof(e).name.name, " | message lines=", count(==('\n'), msg)+1, " | frames=", length(fr), " | trace chars=", length(sprint(Base.show_backtrace, catch_backtrace())))
        println(first(msg, 700))
    end
end
