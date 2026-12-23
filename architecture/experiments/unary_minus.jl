using RxInfer
@model function rvneg(y); p ~ Normal(mean=0.0, var=1.0); z := -p; y ~ Normal(mean=z, var=1.0); end
@model function rvnegin(y); p ~ Normal(mean=0.0, var=1.0); y ~ Normal(mean=-p, var=1.0); end
@model function constneg(y, c); p ~ Normal(mean=-c, var=1.0); y ~ Normal(mean=p, var=1.0); end
@model function dataneg(y, c); p ~ Normal(mean=-c, var=1.0); y ~ Normal(mean=p, var=1.0); end
@model function binminus(y); p ~ Normal(mean=0.0, var=1.0); y ~ Normal(mean=p-1.0, var=1.0); end
@model function three(y); a ~ Normal(mean=0.0,var=1.0); b ~ Normal(mean=0.0,var=1.0); c ~ Normal(mean=0.0,var=1.0); y ~ Normal(mean=a+b+c, var=1.0); end
@model function logit(y); p ~ Normal(mean=0.0, var=1.0); t := 1/(1+exp(0-p)); y ~ Bernoulli(t); end
@model function sig(y); p ~ Normal(mean=0.0, var=1.0); t := f(p); y ~ Bernoulli(t); end
f(p) = 1/(1+exp(-p))
t(n, g) = try r = g(); println(n, " | OK ", first(replace(string(r.posteriors), r"\s+"=>" "), 130)) catch e; println(n, " | ", nameof(typeof(e)), " ", first(replace(sprint(showerror, e), r"\s+"=>" "), 260)) end
k = (disable_inference_error_hint=true,)
t("z := -p (random)", () -> infer(; model=rvneg(), data=(y=1.0,), k...))
t("mean=-p (random)", () -> infer(; model=rvnegin(), data=(y=1.0,), k...))
t("-c constant", () -> infer(; model=constneg(c=2.0), data=(y=1.0,), k...))
t("-c data", () -> infer(; model=dataneg(), data=(y=1.0,c=2.0), k...))
t("p-1.0", () -> infer(; model=binminus(), data=(y=1.0,), k...))
t("a+b+c", () -> infer(; model=three(), data=(y=1.0,), k...))
for (n, fb) in (("NGMP", NaturalGradientPropagation()), ("Laplace", LocalLaplace()))
 t("1/(1+exp(0-p)) $n", () -> infer(; model=logit(), data=(y=1.0,), fallback=fb, iterations=20, k...))
 t("f(p) $n", () -> infer(; model=sig(), data=(y=1.0,), fallback=fb, iterations=20, k...))
end
