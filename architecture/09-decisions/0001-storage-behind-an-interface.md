# 0001: Put the graph storage behind an interface

- Status: accepted. 0021 replaces the BipartiteFactorGraphs implementation with plain vectors.
- Date: 2026-12-08

## Context

In GraphPPL 4.x, the model-construction code uses one concrete type, `Model`.
`Model` contains a `MetaGraphsNext.MetaGraph`.
All code (model construction, plugins, extensions, and RxInfer) uses the fields and functions of this type directly.

There is a need for more than one storage:

- The 5.0 work uses `BipartiteFactorGraphs.jl`. This package knows that the graph is bipartite.
- The branch `codex/compiled-backend` adds a compact graph storage. It must change `graph_engine.jl` to do this.

A change of storage must not change the model-construction code.

## Decision

1. GraphPPL defines a graph storage interface (`AbstractGraphStorage`, see decision 0011).
   The interface has functions to add variable nodes, factor nodes, and edges, to read their data, and to find neighbors.
2. The model-construction layer, the plugins, and the extensions use the storage only through this interface.
3. The interface uses two label types: `VariableNodeLabel` and `FactorNodeLabel`.
   Each label wraps an `Int`. Thus, the code cannot use a factor label where it must use a variable label.
4. `BipartiteStorage` is the first implementation and the default (decision 0011).
5. A conformance test checks the contract. Each implementation must pass this test.

## Consequences

- A new storage needs only a new implementation and a pass of the conformance test.
- Code that reads `model.graph` or other fields of an implementation breaks the rule. A review must reject it.
- The interface fixes the label type to an `Int` wrapper. A storage that cannot give `Int` labels needs a change of the interface. This is acceptable: all known storages use integer vertex IDs.
- The storage interface does not include save and load to a file.
  If GraphPPL needs this, it goes into a package extension. Then `JLD2` is not a hard dependency.
