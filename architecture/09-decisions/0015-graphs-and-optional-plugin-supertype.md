# 0015: Graphs.jl stays a dependency; `AbstractPlugin` is optional

- Status: accepted
- Date: 2026-12-11

## Context

Two points were not clear from the earlier decisions:

- Decision 0013 removes the Graphs.jl names for the reads of a model. Does GraphPPL still need Graphs.jl?
- Decision 0009 names `AbstractPlugin` as the abstract type of a plugin. In the code a plugin is any type: the hooks and the field declarations dispatch on the plugin type, and each hook has a default that does nothing (decision 0010).

## Decision

1. Graphs.jl stays a direct dependency. GraphPPL extends `Graphs.savegraph` and `Graphs.loadgraph` (the 4.9 names, decision 0008). The methods are in the JLD2 extension.
2. A plugin does not have to subtype `AbstractPlugin`. A plugin can subtype it to document that it is a plugin. The contract of a plugin is the hooks of decision 0010 and the field declarations (`variable_fields`, `factor_fields`, `edge_fields`).

## Consequences

- The glossary and `04-solution-strategy.md` describe `AbstractPlugin` as optional.
- RxInfer plugins do not have to change their supertype.
