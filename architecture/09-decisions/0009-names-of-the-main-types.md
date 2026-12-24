# 0009: The names of the main abstract types

- Status: accepted. Points 1 and 2 are replaced by decision 0011.
- Date: 2026-12-08

## Context

4.9 uses the concrete type `Model` and the word "backend".
An early version of 5.0 used `FactorGraphModelInterface` and `FactorNodeStrategy`.
The names must be short, and they must follow Julia conventions.

## Decision

1. The abstract type for a graph storage is `AbstractModel`. No type has the name `Model`.
2. The default implementation is `BipartiteModel`.
3. The concept "backend" of 4.9 has the name "strategy" in 5.0.
   The abstract type is `AbstractStrategy`. The default implementation is `DefaultStrategy`.
4. The abstract type for a plugin is `AbstractPlugin`.

## Consequences

- The names follow the Julia convention `Abstract<Concept>`.
- The migration guide maps `Model`, `DefaultBackend`, and the backend functions to the new names.
