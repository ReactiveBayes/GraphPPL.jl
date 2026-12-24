using RxInfer
@model function np(y); p ~ Normal(mean=0.5, var=0.1); y ~ Bernoulli(p); end
@model function logit(y); p ~ Normal(mean=0.0, var=1.0); t := 1/(1+exp(-p)); y ~ Bernoulli(t); end
@model function course(x); σ ~ Dirichlet([1.,1.]); x ~ Normal(mean=0.0, var=σ); end
@model function gammaprec(y); τ ~ LogNormal(0.0, 1.0); for i in eachindex(y); y[i] ~ Normal(mean=0.0, precision=τ); end; end
runs = [("Normal prior on Bernoulli p", np(), (y=1.0,)), ("logit link", logit(), (y=1.0,)), ("course: Dirichlet variance", course(), (x=1.0,)), ("LogNormal precision", gammaprec(), (y=randn(5),))]
for (n, m, d) in runs, (fn, fb) in (("none", nothing), ("LocalLaplace", LocalLaplace()), ("NGMP", NaturalGradientPropagation()))
    try
        r = isnothing(fb) ? infer(model=m, data=d, disable_inference_error_hint=true) : infer(model=m, data=d, fallback=fb, iterations=20, disable_inference_error_hint=true)
        println(n, " | ", fn, " | OK ", first(replace(string(r.posteriors), r"\s+"=>" "), 170))
    catch e
        msg = sprint(showerror, e)
        println(n, " | ", fn, " | ", nameof(typeof(e)), " mentions fallback=", occursin("fallback", msg), " | ", first(replace(msg, r"\s+"=>" "), 260))
    end
end
