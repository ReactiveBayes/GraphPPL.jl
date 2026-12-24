# GraphPPL.jl Documentation

Welcome to the documentation of `GraphPPL.jl`, a **P**robabilistic **P**rogramming **L**anguage for Julia for models in the form of a factor graph. A model can contain other models, and `GraphPPL` does not depend on an inference package. Plugins add information for inference to the nodes, for example the constraints of variational inference. A package can define its own nodes and transformations of the syntax.

`GraphPPL.jl` is not an inference package and does not run inference.
For inference, you may need a `GraphPPL.jl` compatible package, for example [`RxInfer.jl`](https://rxinfer.ml).

## Table of Contents

```@contents
Pages = [
  "getting_started.md",
  "nested_models.md",
  "syntax_guide.md",
  "visualization.md",
  "model_errors.md",
  "plugins/constraint_specification.md",
  "plugins/overview.md",
  "migration_4_to_5.md",
  "migration_3_to_4.md",
  "developers_guide.md",
  "custom_strategy.md"
]
Depth = 2
```

## Index

```@index
```
