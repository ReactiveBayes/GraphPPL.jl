# 0011: One concrete model type wraps a graph storage

- Status: accepted. 0021 replaces point 3 (the adapter around BipartiteFactorGraphs).
- Date: 2026-12-08
- Replaces: points 1 and 2 of decision 0009

## Context

Decision 0009 made `AbstractModel` the abstract type of a graph storage.
On the branch, the storage type (`BipartiteModel`) also holds the root context, the strategy, the plugins, and the source code.
Thus, each new storage must hold these four items and give functions to read them.
This breaks rule 3 of the dependency rule in section 5: a storage must not know about contexts, strategies, or plugins.

## Decision

1. GraphPPL has one concrete model type: `Model{S, T, P, X}`.
   It holds a graph storage (`S`), the root context, the strategy (`T`), the plugins (`P`), and the source code (`X`).
2. The abstract type of a graph storage is `AbstractGraphStorage`.
   Its interface has only graph functions: add nodes and edges, read data, and find neighbors (`05-building-blocks/graph-storage.md`).
3. The default storage is `BipartiteStorage`. It is a thin adapter around `BipartiteFactorGraphs.BipartiteFactorGraph`.
   The adapter converts between `Int` vertex IDs and the label types, and keeps the sequence of the edges of each factor.
4. `AbstractStrategy` and `AbstractPlugin` stay as in decision 0009.
5. There is no type `AbstractModel`.

## Consequences

- A new storage implements about 15 functions and passes one conformance test.
- The type `Model` keeps its 4.9 name, but the type is different. The migration guide tells this.
- `Model` is concrete when its type parameters are concrete (requirement T5 in section 10).
- BipartiteFactorGraphs is a package of the same team. If the adapter needs a feature or more speed, we change BipartiteFactorGraphs, not the adapter.
  An example: if BipartiteFactorGraphs keeps the neighbors in insertion order, the adapter does not need its own neighbor lists.
