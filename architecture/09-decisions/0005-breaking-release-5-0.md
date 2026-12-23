# 0005: The refactor is a breaking release, GraphPPL 5.0

- Status: accepted. 0007, 0019, and 0021 remove or change some behavior.
- Date: 2026-12-08

## Context

The refactor changes many names that downstream packages use.
RxInfer uses about 60 GraphPPL names in 10 source files.
For example: `Model`, `NodeData`, `NodeLabel`, `NodeDataExtraKey`, `VariableNodeProperties`, `FactorID`, `getcontext`, `plugin_type`, `DefaultBackend`, `NodeCreationOptions`.

It is possible to keep the old names with aliases. But aliases keep the old concepts alive, and the new layers would then have two vocabularies.

## Decision

1. The refactor is GraphPPL 5.0. It can change and remove public names.
2. The 5.0 release must keep all functionality of 4.9. Each feature of 4.9 must have a way to do the same thing in 5.0.
3. `05-building-blocks/public-api.md` lists the public API of 5.0. It is the list of names that downstream packages can use.
4. A migration guide (`docs/src/migration_4_to_5.md`) maps each removed or changed 4.9 name to its 5.0 replacement.
5. The 5.0 release needs a matching RxInfer pull request. The RxInfer integration test on `main` must pass against that pull request before the release.

## Consequences

- The names in the code can follow `12-glossary.md` directly.
- The RxInfer pull request is part of the work. It is not an extra step after the release.
- The migration guide grows during the work. Each rename adds one line to it.
