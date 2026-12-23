# 13. Roadmap and state of the work

This page is the starting point to continue the work. Last update: 2026-12-23.

## State

| Item | State |
|---|---|
| Pull request #336 (Wouter, `interface_disentanglement`) | Draft. It has the refactor of Wouter, 4.10, and all the work of this page. We push to this branch. |
| Integration workflow | Uses the branch `graphppl-5` of RxInfer.jl. It fails if the tests of RxInfer do not run. |
| RxInfer port | Draft pull request ReactiveBayes/RxInfer.jl#717, branch `graphppl-5`, on top of 6.3.0. `[sources]` points to the branch of #336. Remove it before the merge. |
| RxInferExamples.jl | Local branch `model-structure`, not pushed. |
| Counters and storage | Done (0021). |
| Visualization | First version done (0019). |

## Agreed direction

1. 5.0 gives better diagnostics together with the breaking changes, not only performance.
2. The 4.9 names go away without aliases, if RxInfer can move to the new names.
3. The conjugate suggestion comes first, and the advanced options are visible by default. An environment variable can hide them.
4. Knowledge of conjugate pairs is in RxInfer, not in GraphPPL.
5. `check(model)` is a main feature.
6. The old GraphViz and GraphPlot extensions can be replaced or removed.
7. Tracing waits for a separate effort.
8. The course does not change this year. The target is the next year.
9. These design documents stay during the development. They will possibly be removed before the release.

## Plan

| Step | Work | Decision | State |
|---|---|---|---|
| 1 | Port RxInfer to 5.0. Compare results and `infer` timings with 6.3.0. | 0005 | Ported. The comparison of the timings is open. |
| 2 | Lean storage with separate counters, and `filter_variables`, `filter_factors`, `filter_nodes` | 0021 | Done |
| 3 | The model view with SVG, interactive HTML, Mermaid, and text | 0019 | Done. The window can zoom and download the picture. Arrays show their size, or a short text such as `zeros(1000)`. |
| 4 | Typed errors with the location from `StatementInfo`, the short error of `infer`, the banner by kind of error | 0017 | In RxInfer: `NonConjugatePriorError`, `MissingFactorizationError`, `MissingInitializationError`, and the banner are written. In GraphPPL: `ModelError` (`src/core/model_errors.jl`), with the line of the user. |
| 5 | `check(model)` and `check_loops(model)` in RxInfer, with a page in the documentation | 0017 | Written (`src/check/`), the complete test suite of RxInfer passes, except one wrong test that is now corrected |
| 5a | `visualize`, `add_link!`, and `add_mark!` in GraphPPL, for the information of other packages in a picture | 0019 | Written |
| 6 | Remove the GraphViz and GraphPlot extensions | 0019 | Done |
| 7 | The autoupdates of RxInfer in the picture: `visualize(model, autoupdates)` | 0019 | Written, on `add_link!` |
| 8 | All examples in the documentation of GraphPPL and RxInfer show their model. Then RxInferExamples.jl, see below. | 0019 | GraphPPL done. RxInfer written. RxInferExamples.jl: each notebook was run, see below. |

### RxInferExamples.jl (step 8)

`infer` shows only its summary. The structure has its own functions:

- `visualize(model | data)`, without inference
- `visualize(model | data, autoupdates)`, with an arrow for each automatic update
- `result.model.structure`, after inference
- `visualize(engine)`, after streaming inference, with the automatic updates

The repository has 63 notebooks (state of `fee58d2`). One of them says only that the example moved. The branch `model-structure` adds a cell with the picture for each model of the other 62, and replaces GraphViz in "Bayesian Networks".
Weave shows a picture as a static SVG. `examples/make.jl` now writes the interactive HTML in the page.

Findings of the first run of the notebooks (2026-12-23):

- `Litter Model/Project.toml` had a wrong UUID for CSV (`...-4ca0-...`, the correct one is `...-5ca0-...`). The branch corrects it.
- The pictures had empty space at the left, up to 78 percent of the width. This is corrected.
- `conditional_regression` (Contextual Bandits) had 49 copies of `latent_context[n] ~ past_contexts[n]`, because each step has a different distribution object. This is corrected: it is one node now.
- `LVAR` stays very wide. It calls a submodel recursively, so each level is a different statement.

Not in this work, each in its own pull request:

- `@patch` (0016). The scope of a name in a submodel is not solved.
- Tracing (0018).
- The unary minus node in StandardMessagePassingRules.

## Findings

From RxInfer 6.3.0 with GraphPPL 4.10. The scripts are in [`experiments/`](experiments/README.md).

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

- **Conjugate, but joint.** With an unknown mean and an unknown precision, `infer` says that variables "have not been updated". It does not say that a constraint is missing. `MeanField()` alone gives the same error, because the initialization is also missing.
  `MeanField()` with `FromPriors()` works for the normal-gamma model, a random walk with an unknown precision, and a Gaussian mixture.
- **Loops depend on the rules.** In a random walk with an unknown precision and `q(x, τ) = q(x)q(τ)`, the initial value `q(τ)` is sufficient, but `q(x)` is not.
  The rule for `τ` needs the joint marginal of `x[t - 1]` and `x[t]`. The prediction of `check_loops` agreed with `infer` in 12 cases, with and without constraints and initial values.
- **`NormalMixture` without constraints** gives an `ArgumentError` about clusters. `MissingFactorizationError` does not cover it yet.
- **Wrong examples in the documentation of RxInfer 6.3.0.** The hierarchical model `outer` (two pages) indexed a single variable, `θ[2]`, and could not be created.

- **Loops and scope.** A variable that is created in a loop does not exist after the loop. The examples use `local` for this. `ModelError` now gives this advice.

## Open questions

- Can `@model` show a sketch of the structure immediately, from its statements and without data? The number of nodes and the branches of an `if` depend on the data, so it is only a sketch.
- Is an option of `@model` necessary to disable the picture, or is the environment variable sufficient?
- When does the version of GraphPPL change to 5.0.0? RxInfer `graphppl-5` needs it for its `[compat]` entry.
