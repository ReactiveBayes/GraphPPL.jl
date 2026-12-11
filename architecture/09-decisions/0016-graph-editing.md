# 0016: Graph editing for model discovery

- Status: proposed
- Date: 2026-12-11
- Partly supersedes: 0007 (point 2), when accepted

## Context

Model discovery changes a model step by step: it removes a factor, replaces a factor, or connects an interface to another variable, and then it runs inference again.
In 5.0 the graph is append-only. Decision 0007 removes `prune!` and says that the storage interface has no function to remove a node or an edge.
The labels are stable (storage invariant S2), and the plugin hooks only see new elements (decision 0010). `on_model!` runs one time, at the end (model invariant M5).

There are two ways to support discovery:

- In place: the model and the storage can remove and change elements.
- Functional: a rewrite builds a new model from an old model. The old model does not change.

The functional way fits the append-only storage and needs no change to the storage contract. Thus, it can be the first step.

## Decision

The work has two parts. Part 1 can be done without part 2.

Part 1, functional rewrites:

1. `transform(model, rules) -> Model` builds a new model from `model`. Each rule is a pair of a pattern and a replacement.
2. The new model gets new labels. Each new node keeps its source in the `created_by` extra (provenance), for example the rule and the old node.
3. A rewrite uses only the public reads of the old model (`public-api.md`) and the write path of the new model.

Part 2, in-place editing:

1. A storage capability trait `supports_removal(::Type{S})`. The default is `false`. A storage that returns `true` implements the remove functions.
2. A removal leaves a tombstone. A removed label stays invalid for reads, and the storage never gives it again. Thus S2 stays true.
3. `get_variables`, `get_factors`, `variable_neighbors`, and `factor_neighbors` skip removed nodes and edges. `num_*` count only the live elements.
4. `Model` gets `remove_factor!`, `remove_variable!`, `replace_factor!`, and `rewire_edge!`. They are in the single write path, as `add_variable!`, `add_factor!`, and `add_edge!` (model invariant M1).
5. Each edit keeps the context consistent: the context does not keep a removed label.
6. New hooks with no-op defaults: `on_remove_variable!`, `on_remove_factor!`, `on_remove_edge!`.
7. An incremental protocol replaces the one-shot `on_model!` for plugins that process the complete model (for example the variational constraints plugin). The plugin processes only the changed part.

## Consequences

- Part 1 changes no contract. It adds `transform` to `public-api.md` and a section to `model-construction.md`. It needs end-to-end tests that compare a transformed model with a model that was built directly.
- Part 2 changes `graph-storage.md` (the trait, the remove functions, new invariants for tombstones and for the iterators), `model.md` (the edit functions, a new invariant for the context), `plugins.md` (the remove hooks and the incremental protocol), and `context.md`.
- The storage conformance test (`test/storage/graph_storage_conformance.jl`) gets test sets for the new invariants. They run only for a storage with `supports_removal(S) == true`.
- A storage that does not support removal stays valid. `BipartiteStorage` can stay append-only until part 2 is needed.
- Decision 0007, point 2, stays true for storages with `supports_removal(S) == false`.
