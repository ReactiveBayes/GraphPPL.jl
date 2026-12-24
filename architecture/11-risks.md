# 11. Risks and known limitations

## Risks

| Risk | Effect | How the design limits it |
|---|---|---|
| Some fields keep an abstract type (functional form, constant value, ReactiveMP nodes). | A hot loop in an inference package has dynamic dispatch. | A plugin declares the narrowest type that is correct, and a hot loop uses a function barrier (decision 0004). |
| The model type has many type parameters. | The compile time can increase. | Requirement P2 in section 10 measures it. Precompile workloads in GraphPPL and RxInfer cover the usual models. |
| Tests change at the same time as the code. | A change of behavior is not found. | The oracle tests change only for a rename or for a decision (decision 0006). |
| RxInfer uses many names of GraphPPL. | A change in GraphPPL breaks inference. | [`public-api.md`](05-building-blocks/public-api.md) lists the names that a downstream package can use, and CI runs the tests of RxInfer (requirement F2). |
| `check_loops` of RxInfer predicts the inputs of each message. | The prediction can be different from inference. | It uses the function of ReactiveMP that inference uses, and its tests compare the prediction with inference (decision 0017). |
| The documents and the code can become different. | A reader gets a wrong contract. | Each contract names its test, and a pull request changes both together (`README.md`). |

## Known limitations

A limitation is a known limit of the present design. If it matters to a user, the package gives a clear error or a message.

### Model language and model creation

- The graph depends on the data: the length of a loop, and the branches of an `if`. Thus a model call without its data has no graph and no picture.
- Two loops that use the same name use the same variable. For example, two loops with `tmp[i] ~ ...` give each `tmp[i]` two statements. A variable with `local` is new in each step. A test in `test/graph_construction_tests.jl` is marked as broken for this.
- `Model` and `Context` accept only a `Function` as the model function, not a callable struct.
- Model creation does not roll back. After an error, the model is not usable (decision 0020, point 8).
- A created model cannot lose a node or an edge (decision 0007).
- A nested call with a collection, such as `sum(x)`, allocates a `Vector` with the node data of each element (`linked_variables`, `src/core/anonymous_variable.jl`). The new variable keeps it as its `link`.

### Constraints

- A form constraint is for one variable or one element. A range (`q(x[1:2]) :: ...`) and more than one variable (`q(x, y) :: ...`) give an error with the alternative.
- A factorization constraint cannot separate the inputs of an expression without a name, for example `x` and `u` in `A * x + B * u`. The error tells how to name the expression.

### Errors

- `ModelError` explains the mistakes that `explain_model_error` knows. Each other error stays as it is.
- `==(::VariableRef, ::Any)` explains a mistake such as `x == 1`. The method invalidates about 1,080 compiled methods of Base and the standard library.
  `@recompile_invalidations` compiles them again during precompilation. A limit to numbers, text, and arrays would remove the invalidations, but then `x == nothing` gives `false` without an error.

### Pictures

- One box stands for all steps of a loop. If the clusters of a statement differ between the steps, the picture has a mark and no areas for these variables, and the text lists each case (decision 0019).
- A submodel is in the tooltip and in the text. It has no box of its own.
- A model that calls itself recursively makes a wide picture, because each level is a different statement.
- The picture shows the complete model. There is no selection of a part.
