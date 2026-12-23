# Experiments

Scripts behind the numbers in [`../13-roadmap.md`](../13-roadmap.md). They are not tests, and CI does not run them.

| Script | Environment | What it shows |
|---|---|---|
| `student_mistakes.jl` | RxInfer 6.3.0 | The error of 16 typical mistakes: type, message, number of stack frames |
| `non_conjugate_priors.jl` | RxInfer 6.3.0 | Non-conjugate priors without a fallback, with `LocalLaplace`, and with `NaturalGradientPropagation` |
| `unary_minus.jl` | RxInfer 6.3.0 | `-x` on random variables, constants, and data |
| `storage_counters.jl` | This branch, Distributions, BenchmarkTools | Shared or separate node counters, in two prototype storages (decision 0021) |
