# 0014: The storage numbers all nodes from one counter, and its reads are read-only

- Status: accepted. Points 3 and 5 are superseded by 0021.
- Date: 2026-12-11

## Context

The first form of the storage contract (`graph-storage.md`) had these gaps:

- `filter(predicate, model)` gave all variables, then all factors. 4.9 gave the nodes in the sequence of creation, variables and factors mixed. Decision 0006 asks for the 4.9 behaviour.
- The GraphViz and plotting extensions of that time (decision 0019 removes them) read `label.label` and assumed that variables and factors share one counter. The contract did not say so (S2 only says that two nodes of the same kind never share a label).
- `get_variables`, `get_factors`, `variable_neighbors`, and `factor_neighbors` of `BipartiteStorage` returned its internal vectors. A caller could change the storage with `push!` or `sort!`.
- `ResizableArray` uses label 0 to mark an empty slot. The contract did not say that labels start at 1.

## Decision

1. New invariant S11: a caller cannot change the storage through the result of a read function. `BipartiteStorage` returns a `ReadOnlyVector` view.
2. New invariant S12: the number in a label is 1 or more.
3. New invariant S13: the storage numbers the variable and the factor nodes from one shared counter, in the sequence of creation.
4. `node_number(label)` gives the number of a node. Code outside the storage uses it, not the `label` field.
5. `filter` merges `get_variables` and `get_factors` by `node_number`, so it gives the 4.9 sequence. The extensions use `node_number`.
6. The conformance test checks S11, S12, and S13.

## Consequences

- A storage with separate counters for variables and factors did not conform. Decision 0021 permits it.
- `filter` allocates no list of all labels.
- A read result is a view. A loop over `get_factors(model)` that adds factors also sees the new factors.
