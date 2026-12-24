# 0018: Tracing and profiling of model creation

- Status: idea. GraphPPL does not have this (see `13-ideas.md`). The inference report of RxInfer records timings of its own.
- Date: 2026-12-11

## Context

A user cannot see which submodel creates which nodes, or which part of a model takes the most time to create.
The plugin hooks see each new node and edge (decision 0010), but no hook runs when a submodel starts or ends. A plugin cannot group the nodes by submodel call while the model is created.

## Idea

1. A new hook `on_context!(plugin, model, context)` runs when the model construction enters a submodel, after `create_child_context`. A matching exit hook runs after `set_return_value!`. Both hooks have a default that does nothing.
2. The write path of the model (`add_variable!`, `add_factor!`, `add_edge!`) gives `@debug` log events. With the default log level, the events cost nothing.
3. An opt-in `TracePlugin` uses the hooks and its declared extras to record the sequence of events, the submodel of each node, and the time of each submodel call. It is not in the default plugins.

## What it would change

- `plugins.md` adds the two hooks to the table of hooks, with the time when each runs. `model-construction.md` ("Submodels") tells where the model construction calls them.
- `dsl.md` changes: the generated `make_node!` method of a submodel calls the hooks, so the hooks are in the list of runtime functions.
- `public-api.md` lists the hooks and `TracePlugin`.
- Tests: a sequence test as in `test/plugins_collection_tests.jl` that checks that the enter and exit hooks of each submodel call run one time, in order, and in pairs. A test that checks that a model without `TracePlugin` has the same nodes and edges (plugin invariant H4).
- Performance: an empty hook is removed by the compiler (decision 0010). The `@debug` events must not change the requirements P1 and P2 of `10-quality.md`.
