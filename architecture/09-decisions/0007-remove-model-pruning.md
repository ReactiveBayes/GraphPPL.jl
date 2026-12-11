# 0007: Remove model pruning

- Status: accepted
- Date: 2026-12-08

## Context

In 4.9, `prune!(model)` removes all nodes that have no edges.
The branch removed this function (commit `f3cea07`).
RxInfer does not use it.
A removal of nodes makes the labels of a storage less stable, and each storage implementation must then support it.

## Decision

1. GraphPPL 5.0 has no `prune!` function.
2. The storage interface has no function to remove a node or an edge.
3. The migration guide records the removal.

## Consequences

- A storage implementation can keep its nodes in append-only collections.
- A label stays valid for the full life of a model.
