# 0015: Graphs.jl stays a dependency; `AbstractPlugin` is optional

- Status: accepted
- Date: 2026-12-11

## Context

The review of PR #336 found two statements in the architecture that the code does not follow:

- Decision 0013 says: "After this change, GraphPPL possibly does not need Graphs.jl." GraphPPL still uses Graphs.jl.
- The glossary ("Plugin"), `04-solution-strategy.md`, and decision 0009 point 4 say that `AbstractPlugin` is the plugin interface. In the code a plugin is any type: the hooks and the field declarations dispatch on the plugin type, and each hook has a default that does nothing (decision 0010). `AbstractPlugin` is optional.

## Decision

1. Graphs.jl stays a direct dependency. GraphPPL extends `Graphs.savegraph` and `Graphs.loadgraph` (the 4.9 names, decision 0008; the methods are in the JLD2 extension), and the plotting extension uses `Graphs.SimpleGraph`.
2. A plugin does not have to subtype `AbstractPlugin`. A plugin can subtype it to document that it is a plugin. The contract of a plugin is the hooks of decision 0010 and the field declarations (`variable_fields`, `factor_fields`, `edge_fields`).

## Consequences

- The glossary and `04-solution-strategy.md` describe `AbstractPlugin` as optional.
- RxInfer plugins do not have to change their supertype.
