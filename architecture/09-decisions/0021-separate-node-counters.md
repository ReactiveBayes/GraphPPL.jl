# 0021: A storage can number variables and factors separately

- Status: accepted, done
- Date: 2026-12-23
- Supersedes: 0014, points 3 and 5 (invariant S13)

## Context

Decision 0014 says that one counter numbers all nodes. Thus the numbers also give the sequence of creation of variables and factors together.
With separate counters, variables have the numbers 1, 2, 3, ..., and factors also have the numbers 1, 2, 3, .... The labels stay different, because they have different types.

Who needs the shared counter:

| User | Need |
|---|---|
| `filter(predicate, model)` (4.x) | Only the sequence of a mixed result, for example `as_context(...)` |
| GraphViz and GraphPlot extensions | The sequence of the drawing and unique names. Decision 0019 removes them. |
| `unique_variable_key` (`src/core/anonymous_variable.jl`) | Unique numbers of variables only. Separate counters are sufficient. |
| RxInfer, ReactiveMP, RxInferExamples | A search of the source found no use. |

`experiments/storage_counters.jl` compares the storage of that time with two prototypes that differ only in the counter.
All three build the same factors, neighbors, and edges. Median of the second round, Julia 1.13, Apple M-series:

| Model | Old `BipartiteStorage` | Lean, shared counter | Lean, separate counters |
|---|---|---|---|
| State space, 10 000 | 5.51 ms, 16.9 MiB | 4.31 ms, 11.5 MiB | 4.30 ms, 9.1 MiB |
| State space, 10 000, mean field | 23.67 ms, 51.9 MiB | 20.94 ms, 44.2 MiB | 20.43 ms, 40.8 MiB |
| Hierarchical, 1000 | 3.57 ms, 11.6 MiB | 3.19 ms, 9.6 MiB | 3.09 ms, 8.4 MiB |

The lean storage gives the largest part of the gain. Separate counters save 8 to 21 % of memory, and at most 3 % of time in this round.

## Decision

1. Remove invariant S13 from the contract. A storage can use one counter or two.
2. `filter(predicate, model)` becomes `filter_variables`, `filter_factors`, and `filter_nodes`. `filter_nodes` gives the variables, then the factors, each in the sequence of creation.
3. `BipartiteStorage` keeps its name, and now uses plain vectors with separate counters. It passes the conformance test.

## Consequences

- The sequence of a mixed result changes from 4.9. The migration guide says so.
- `node_number` is unique only for one kind of node.
- The compact storage of the branch `codex/compiled-backend` can conform.
- GraphPPL does not depend on BipartiteFactorGraphs.jl anymore. This changes point 4 of decision 0001 and point 3 of decision 0011.
