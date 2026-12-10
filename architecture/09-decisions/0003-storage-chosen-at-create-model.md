# 0003: The caller chooses the graph storage at `create_model`

- Status: accepted
- Date: 2026-12-08

## Context

On the branch, the strategy chooses the storage type: `get_model_type(strategy)` returns `BipartiteModel`.

The strategy and the storage are two independent choices:

- The strategy tells how to interpret the nodes. For example, `Normal` is stochastic and has the interfaces `out`, `μ`, `σ`.
- The storage tells how to keep the graph in memory.

One strategy (RxInfer) can work with more than one storage. One storage can work with all strategies.

## Decision

1. The strategy interface has no function that returns a storage type. `get_model_type` goes away.
2. The `ModelGenerator` keeps the storage type, next to the plugins and the strategy.
3. The caller can set the storage type with `create_model` or with a `with_*` function on the generator.
4. If the caller does not set it, GraphPPL uses `BipartiteStorage` (decision 0011).

## Consequences

- A test can run the same model with all storages and the same strategy.
- RxInfer does not need to know which storages exist. It can give a default if it wants to.
