# 1. Introduction and goals

## What GraphPPL does

GraphPPL is a probabilistic programming language for Julia.
A user writes a probabilistic model as a Julia function with the `@model` macro.
GraphPPL converts the model into a factor graph.
An inference package, for example RxInfer, uses the factor graph to do inference.
GraphPPL does no inference itself.

```julia
@model function coin(y, a, b)
    θ ~ Beta(a, b)
    for i in eachindex(y)
        y[i] ~ Bernoulli(θ)
    end
end

model = create_model(coin(a = 1.0, b = 1.0)) do model, context
    return (; y = data_label(model, context, VariableNodeCreationOptions(kind = :data), :y, data))
end
```

The result contains these nodes:

- One factor node for `Beta`.
- One factor node for each `Bernoulli`.
- One variable node for `θ`.
- One variable node for each `y[i]`.
- One constant variable node for `a` and one for `b`.

Each edge connects a variable node to an interface of a factor node.

## The philosophy of the package

1. **A model reads as mathematics.** The user writes statements with `~` and normal Julia code. The graph is a result, and not something that the user builds.
2. **GraphPPL describes a model, and it does not solve it.** It knows statements, names, submodels, interfaces, and constraints.
   Rules, conjugate pairs, and the loops of message passing belong to the inference package (section 3).
3. **A mistake is a moment to learn.** An error tells where the mistake is, what is wrong, and what to try. The advice for a student comes first, and the options for an expert follow (decision 0017).
4. **A model can show itself.** The picture has the size of the model code, and not of the data (decision 0019). If a picture cannot be correct, GraphPPL says so and does not draw it.
5. **Other packages can extend each of these.** The strategy, the plugins, the storage, and the picture have a public interface.

## Goals of the design

1. The semantics of the model language are separate from the storage of the graph.
2. Model creation and each read from a model are type stable.
3. The code is easy to change: each part has one documented contract and one test for that contract.
4. A user can find and correct a mistake in a model without knowledge of GraphPPL.
5. All functionality of GraphPPL 4.9 is available.

## Quality goals (design principles)

These principles are in the sequence of priority.
If two principles conflict, the principle with the higher position wins.
Section 10 (`10-quality.md`) tells how to check them.

1. **Type stability.** Model creation and each read from a created model must be type stable.
   Each type that GraphPPL can know at compile time must be a type parameter, not a value of type `Any`.
   This includes the strategy, the plugins, the storage, and the schema of the node data (decision 0004).
2. **All functionality of 4.9 stays.** Names can be different in 5.0. The behavior is the same, except where a decision record changes it (decisions 0005, 0007, 0019, 0021).
3. **Dependency inversion at the real points of variation.**
   An abstraction is necessary only where more than one implementation exists or is useful: the graph storage, the strategy, and the plugins.
   Other parts are concrete (decision 0002).
4. **Simple code.** Prefer a small number of concepts. Each concept has one name (see `12-glossary.md`).

## Stakeholders

| Stakeholder | Expectation |
|---|---|
| Model authors (users of RxInfer and GraphPPL) | The model syntax works as in 4.9. Clear error messages. |
| Students who learn probabilistic modelling (the BMLIP course) | An error tells where the mistake is and how to correct it. A picture shows the structure of the model. |
| Advanced users (RxInferExamples.jl) | Large and nested models, non-conjugate models, and model discovery. Advanced options are visible in the messages. |
| RxInfer developers | A stable, documented public API. Type-stable access to the graph. A migration guide. |
| GraphPPL developers | Clear contracts for each part. Tests that show that behavior stays the same. |
| Developers of other storages (for example a compact graph) | One interface and one conformance test. |
