# 13. Roadmap and state of the work

This page is the starting point to continue the work. Last update: 2026-12-23.

## State

| Item | State |
|---|---|
| GraphPPL: pull request #336, branch `interface_disentanglement` | Draft. It has the refactor of Wouter, 4.10, and all the work of this page. |
| RxInfer: pull request ReactiveBayes/RxInfer.jl#717, branch `graphppl-5` | Draft, on top of 6.3.0. `[sources]` points to the branch of #336. |
| RxInferExamples.jl: pull request ReactiveBayes/RxInferExamples.jl#120, branch `model-structure` | Draft. It needs a release of RxInfer with `visualize_model`. |
| Integration workflow of GraphPPL | Tests the branch `graphppl-5` of RxInfer. It fails if the tests of RxInfer do not run. |

## Agreed direction

1. 5.0 gives better diagnostics and pictures together with the breaking changes, not only performance.
2. The 4.9 names go away without aliases.
3. The conjugate suggestion comes first, and the advanced options are visible by default. `RXINFER_ADVANCED_HINTS=false` hides them.
4. Knowledge of conjugate pairs, rules, and loops is in RxInfer, not in GraphPPL.
5. `infer` shows only its summary. The picture of a model has its own functions.
6. The BMLIP course does not change this year. The target is the next year.
7. These design documents stay during the development. They will possibly be removed before the release.

## Done

| Work | Decision |
|---|---|
| Storage with separate counters, and `filter_variables`, `filter_factors`, `filter_nodes` | 0021 |
| Pictures: interactive HTML with a dark mode and a download button, SVG, Mermaid, and text. The GraphViz and GraphPlot extensions are removed. | 0019 |
| `visualize`, `add_link!`, `add_mark!`, and `add_note!` for other packages. RxInfer draws its automatic updates and its algorithms with them. Form constraints have a tag. | 0019 |
| `ModelError` for mistakes in the code of a model | 0017 |
| RxInfer: `NonConjugatePriorError`, `MissingFactorizationError`, `MissingInitializationError`, `check_model`, `check_loops` | 0017 |
| The port of RxInfer to 5.0 | 0005 |
| The examples in the documentation of GraphPPL and RxInfer show their models | 0019 |
| The pictures work in a live Pluto notebook and in JupyterLab, also in a notebook that is not trusted | 0019 |
| A review of the code, and a comparison of the time with 4.10 and 6.3.0 (section 10) | - |
| Precompile workloads in GraphPPL and RxInfer. `infer` and `create_model` are compiled once for all models. | - |
| `Unrolled`, `StaticArrays`, `TupleTools`, `NamedTupleTools`, and `DataStructures` are removed | - |

## Before the release

1. Make `resolve_dependencies` public in ReactiveMP ([#696](https://github.com/ReactiveBayes/ReactiveMP.jl/pull/696), draft).
2. Change the version to 5.0.0. Then RxInfer changes its `[compat]` entry to `"5"` and removes `[sources]`. RxInfer does not precompile with 4.10 any more.
3. Decide about this folder. The migration guide in `docs/src/` links to it.
4. Merge and release GraphPPL, then RxInfer, then RxInferExamples.jl. Use a squash merge for RxInferExamples.jl: its branch has 8.4 MB of replaced GIFs in the history.

## Later, each in its own pull request

- `@patch` (0016). The scope of a name in a submodel is not solved.
- Tracing (0018).
- The unary minus node in StandardMessagePassingRules, see "Findings".
- The open points of the decisions 0017 and 0019.
- ReactiveMP: concrete types in the creation plan of a node. This is the largest gain that remains for model creation.
- ExponentialFamily without BlockArrays: `using RxInfer` was about 0.45 s faster with a local copy.
- Precompile workloads for mixtures and hidden Markov models, in the packages with their rules.

## RxInferExamples.jl

`infer` shows only its summary. The structure has its own functions:

- `visualize_model(model | data)`, without inference
- `visualize_model(model | data; constraints, algorithm, autoupdates)`, with tags for the algorithms and the form constraints, and with an arrow for each automatic update
- `result.model.structure`, after inference
- `visualize_model(engine)`, after streaming inference, with the automatic updates

The repository has 63 notebooks (state of `fee58d2`). One of them says only that the example moved. The branch `model-structure` adds a cell with the picture for each model of the other 62, and replaces GraphViz in "Bayesian Networks".
Weave shows a picture as a static SVG. `examples/make.jl` now writes the interactive HTML in the page.

Findings of the first run of the notebooks (2026-12-23):

- `Litter Model/Project.toml` had a wrong UUID for CSV (`...-4ca0-...`, the correct one is `...-5ca0-...`). The branch corrects it.
- `conditional_regression` (Contextual Bandits) had 49 copies of `latent_context[n] ~ past_contexts[n]`, because each step has a different distribution object. This is corrected: it is one node now.
- `LVAR` stays very wide. It calls a submodel recursively, so each level is a different statement.

## Findings

The behavior of RxInfer 6.3.0 with GraphPPL 4.10. The scripts are in [`experiments/`](experiments/README.md).

- `z = mu + 1` gives a `MethodError` with the full type of `VariableRef`. `x[i-1]` at `i = 1` gives a `BoundsError` on a vector of labels.
- A wrong name in `@constraints` gives a warning, and then a `RuleNotFoundError` with 47 lines.
- A wrong data name gives `Missing interface y`.
- **Unary minus.** `-x` on a random variable fails: "`-` has `2` input interfaces `(:in1, :in2)`, but `1` arguments provided". A constant or data argument works, because GraphPPL computes the value.
  The node `-` in StandardMessagePassingRules has exactly two inputs. The pass `compose_simple_operators_with_brackets` in RxInfer changes only `+` and `*`, so `-x` reaches the node with one input.
  The fix is a separate pull request for StandardMessagePassingRules, not a part of this work. It must also work for a vector `x`.
- **Fallbacks on composed expressions.** `t := 1/(1+exp(0-p))` fails with `NaturalGradientPropagation` and with `LocalLaplace`. The same formula in one function, `t := f(p)`, works with both.
- **An unsuitable prior.** A `Dirichlet` prior for a variance (an example of the course) fails with both fallbacks, with an unclear `TypeError` or `MethodError`. This is a wrong support, not only a non-conjugate prior, and it needs its own message.
- **Swapped priors** (2026-12-23). `Gamma` on a variance fails with `DomainError with 0.0: InverseGamma: the condition α > zero(α)`, and `Wishart` on a covariance matrix with a `ProductOf` error or an `ArgumentError`.
  The type of the error does not identify the mistake, so RxInfer searches the graph for it after an error (`src/conjugacy.jl`). `LocalLaplace` and `NaturalGradientPropagation` also fail for these two.
- **Streaming without autoupdates.** `infer(model, datastream)` without `autoupdates` fails with `MethodError: no method matching keys(::Nothing)`, also in 6.3.0. It needs a message.
- **Wrong examples in the documentation of 4.10.** `μ := 1 + 2`, `x := p + p`, and `NormalMeanVariance` without an import did not work. The documentation now runs its models.
- **Conjugate, but joint.** With an unknown mean and an unknown precision, `infer` said that variables "have not been updated". It did not say that a constraint is missing. `MeanField()` alone gives the same error, because the initialization is also missing.
  `MeanField()` with `FromPriors()` works for the normal-gamma model, a random walk with an unknown precision, and a Gaussian mixture.
- **Loops depend on the rules.** In a random walk with an unknown precision and `q(x, τ) = q(x)q(τ)`, the initial value `q(τ)` is sufficient, but `q(x)` is not.
  The rule for `τ` needs the joint marginal of `x[t - 1]` and `x[t]`. The prediction of `check_loops` agreed with `infer` in 12 cases, with and without constraints and initial values.
- **`NormalMixture` without constraints** gives an `ArgumentError` about clusters. `MissingFactorizationError` does not cover it yet.
- **Wrong examples in the documentation of RxInfer 6.3.0.** The hierarchical model `outer` (two pages) indexed a single variable, `θ[2]`, and could not be created.
- **Loops and scope.** A variable that is created in a loop does not exist after the loop. The examples use `local` for this. `ModelError` now gives this advice.

## Open questions

- The picture shows the constraints as areas and as factors that are cut (decision 0019). A statement whose clusters differ between the steps of a loop has no areas, only a mark and a list. For example, `q(z_0, z) = q(z_0)q(z)` in the filter of the course (PP4): the first step uses `z_0`, and the others `z[k - 1]`, in an expression without a name. Several boxes for one loop, for example `2:50`, `51`, and `52:100`, could show it. Form constraints, such as `q(x) :: PointMassFormConstraint()`, have no sign in the picture yet.
- `==(::VariableRef, ::Any)` explains a mistake such as `x == 1`, but it invalidates about 1,080 compiled methods of Base and the standard library, of about 3,170 for `using GraphPPL`. The method stays. `@recompile_invalidations` compiles these methods again during precompilation: a set of calls that use them (`Pkg.status`, a completion, `show`, a backtrace) takes 1.27 s after `using GraphPPL`, against 1.55 s without the macro (Julia 1.13, five runs). A limit to numbers, text, and arrays removes the invalidations, but then `x == nothing` gives `false` without an error.
- Can `@model` show a sketch of the structure immediately, from its statements and without data? The number of nodes and the branches of an `if` depend on the data, so it is only a sketch.
- Is an option of `@model` necessary to disable the picture, or is the environment variable sufficient?
