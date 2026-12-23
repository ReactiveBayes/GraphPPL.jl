# 13. Roadmap and state of the work

This page is the starting point to continue the work. Last update: 2026-12-23.

## State

| Item | State |
|---|---|
| Pull request #336 (Wouter, `interface_disentanglement`) | Open. The points of the review are addressed. It conflicts with `main` (4.10). |
| Branch `experiment/graphppl-5-usability` | Local. Pull request #336 with 4.10 merged in, `warnings_enabled` ported. We work here, so that we do not disturb the branch of the pull request. |
| Integration workflow | Shows a warning when the RxInfer tests did not run, and fails if that occurs on `graphppl-5`. Not yet run on GitHub. |
| RxInfer port | Not started. No pull request, branch, or fork on GitHub on 2026-12-23. The guide is `migration-rxinfer.md`. |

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

| Step | Work | Decision |
|---|---|---|
| 1 | Port RxInfer to 5.0 on a branch `graphppl-5`. Compare results and `infer` timings. | 0005 |
| 2 | Locations in `@model`, typed errors, the short error of `infer`, the banner by kind of error | 0017 |
| 3 | `check(model)`, with the table of conjugate pairs in RxInfer | 0017 |
| 4 | The model view and a first renderer. Remove the old extensions. | 0019 |
| 5 | Lean storage with separate counters | 0021 |
| 6 | `@patch` | 0016 |

Steps 4, 5, and 6 do not depend on each other. Steps 5 and 6 can come after the release of 5.0, but the removal of S13 is easier before it.

## Findings

From RxInfer 6.3.0 with GraphPPL 4.10. The scripts are in [`experiments/`](experiments/README.md).

- `z = mu + 1` gives a `MethodError` with the full type of `VariableRef`. `x[i-1]` at `i = 1` gives a `BoundsError` on a vector of labels.
- A wrong name in `@constraints` gives a warning, and then a `RuleNotFoundError` with 47 lines.
- A wrong data name gives `Missing interface y`.
- **Unary minus.** `-x` on a random variable fails: "`-` has `2` input interfaces `(:in1, :in2)`, but `1` arguments provided". A constant or data argument works, because GraphPPL computes the value.
  The node `-` in StandardMessagePassingRules has exactly two inputs. The pass `compose_simple_operators_with_brackets` in RxInfer changes only `+` and `*`, so `-x` reaches the node with one input.
  The fix is in RxInfer or in StandardMessagePassingRules, not in GraphPPL. It must also work for a vector `x`.
- **Fallbacks on composed expressions.** `t := 1/(1+exp(0-p))` fails with `NaturalGradientPropagation` and with `LocalLaplace`. The same formula in one function, `t := f(p)`, works with both.
- **An unsuitable prior.** A `Dirichlet` prior for a variance (an example of the course) fails with both fallbacks, with an unclear `TypeError` or `MethodError`. This is a wrong support, not only a non-conjugate prior, and it needs its own message.

## Open questions

- Has Wouter started a port of RxInfer that is not on GitHub?
- Which renderer comes first (0019)?
- Is the changed sequence of a mixed `filter` acceptable (0021)?
- The syntax of `@patch` (0016).
