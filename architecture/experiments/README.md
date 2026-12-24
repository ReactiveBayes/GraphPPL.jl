# Experiments

Scripts behind some measurements in [`../09-decisions/`](../09-decisions/). They keep the evidence for a decision. They are not tests, and CI does not run them.

| Script | Environment | What it shows |
|---|---|---|
| `student_mistakes.jl` | GraphPPL 4.10, RxInfer 6.3.0 | The error of 16 typical mistakes: type, message, number of stack frames (decision 0017) |
| `non_conjugate_priors.jl` | GraphPPL 4.10, RxInfer 6.3.0 | Non-conjugate priors without a fallback, with `LocalLaplace`, and with `NaturalGradientPropagation` (decision 0017) |
| `storage_counters.jl` | GraphPPL 5.0, Distributions, BenchmarkTools | Shared or separate node counters, in two prototype storages (decision 0021) |
