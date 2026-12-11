# 0019: Visualization and inspection of a model

- Status: proposed
- Date: 2026-12-11

## Context

The GraphViz extension draws all nodes of a model (`GraphViz.load(model; strategy)`). It does not show the submodels, and it cannot show a part of a large model.
There is no text summary of a model. `show(model)` gives only the counts.
4.9 had `getextra(nodedata)`, which gave all extras of a node. 5.0 has no equivalent (`docs/src/migration_4_to_5.md`).
Students use Pluto notebooks (decision 0017). The SVG output of the GraphViz extension goes through `showable` (`ext/GraphPPLGraphVizExt.jl`). Nobody has checked this path in Pluto.

## Decision

1. The GraphViz extension groups the nodes of each context in a cluster.
2. The GraphViz extension can draw a part of the model: the nodes that match a filter predicate (`filter(predicate, model)`), or the neighborhood of a node to a given depth.
3. The GraphViz extension can highlight nodes, for example the nodes of a diagnostic issue (decision 0017).
4. `summary(model)` prints the context tree, with the number of variables and factors in each context.
5. `extras(data)` iterates over the declared extras of a node data record, with their values. It replaces the 4.9 `getextra(nodedata)`. An extra with no value is shown as empty.
6. Check the SVG `showable` path in Pluto, and fix it if necessary.

## Consequences

- `node-data.md` adds `extras(data)` to the table "Read and write of extras", with an invariant: the iterator gives each declared key one time, in the sequence of the schema.
- `public-api.md` adds `summary(model)`, `extras(data)`, and the new keyword arguments of `GraphViz.load`.
- `docs/src/migration_4_to_5.md` maps `getextra(nodedata)` to `extras(data)`.
- Tests: the GraphViz integration tests (`test/ext/graphviz_integration_tests.jl`) check the clusters, the filter, and the highlights in the DOT string. A test for `summary` checks the tree of a nested model. The node data tests check `extras`. The plotting extension still has no test (`11-risks.md`).
