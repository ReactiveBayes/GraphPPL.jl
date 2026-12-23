# 0017: Diagnostics: errors that explain themselves, and `check(model)`

- Status: accepted, done. The section "Open" lists the rest.
- Date: 2026-12-11, revised 2026-12-23

## Context

Most errors in a model specification are text only. An error does not tell the statement, the source line, or the submodel.
`experiments/student_mistakes.jl` runs 16 typical mistakes. On RxInfer 6.3.0, no message gives the line in the model, and the traces have 18 to 113 frames.

There are two audiences. Master students (the BMLIP course, in Pluto) need the cause and one fix.
Experts need the same, and also the original exception and the advanced options.

## Decision

### Division of work

| Package | Knows | Reports |
|---|---|---|
| GraphPPL | Statements, names, submodels, interfaces, constraints | Structure errors, and the location of each statement |
| RxInfer | Data, rules, conjugacy, initialization, algorithms | Inference errors, with the location that GraphPPL recorded |

GraphPPL does not decide which priors are conjugate.

### Errors

1. `@model` records the source location of each statement, next to `created_by`.
2. Each model-specification error has its own exception type. It keeps the statement, the location, the context path, the names and indices of the variables, and the original exception as its cause.
3. A message has this sequence: where, what is wrong, what to try, then the advanced options.
4. When a name is unknown, the message gives the nearest names of the model.
5. `infer` throws one short error. The original exception and its backtrace stay available from it.
6. The cost of the location must stay in the limits P1 and P2 of `10-quality.md`.

#### The errors of GraphPPL (done)

`create_model` catches an error one time, and `explain_model_error` changes it to a `ModelError` if it knows the mistake. A correct model has no cost, because the explanation starts after the error.

- One type with a field `kind` (`:random_variable`, `:index`, `:name`, `:arguments`, `:statement`) replaces point 2, because no caller needs separate types.
- The location comes from the backtrace. For this, the generated code keeps only the line numbers of the user.
- An unknown error, or an error in the explanation itself, gives the original error.

### Non-conjugate priors (RxInfer)

1. A non-conjugate prior is valid. It is not a mistake for an expert, because `fallback = NaturalGradientPropagation()` or `LocalLaplace()` can handle it.
2. The message first suggests the conjugate prior, because the course teaches that. Then it gives the advanced options.
3. RxInfer keeps a table of conjugate pairs. The table makes a check possible before inference.
4. The type of the original error does not identify the mistake, so RxInfer searches the graph for a pair that is not conjugate after an error (`src/conjugacy.jl`).
5. The environment variable `RXINFER_ADVANCED_HINTS` hides the advanced options if it is `false`. The default shows them. The course can hide them.

### The general banner of RxInfer

In 6.3.0, the banner (`inference_process_error` in `src/inference/inference.jl`) is the same text for each error.
Now the text depends on the kind of error. An unknown error gives a short text with the link to the discussions.

### The three barriers of inference

A model can fail for three reasons, one after the other. An error must name the first one that applies.

1. **Conjugacy.** A prior does not fit the statement that uses it. `NonConjugatePriorError` in RxInfer reports it (done).
2. **Factorization.** Each prior is conjugate, but a node has two unknown variables that stay joint, for example the mean and the precision of a `Normal`.
   RxInfer splits data and constants from the cluster automatically. Thus `y ~ Normal(0, τ)` works, and the same statement with a random mean does not.
   The clusters of each factor are in the extra `factorization_constraint_indices`. The advice is `MeanField()`, or the smallest constraint that separates the variables. `MissingFactorizationError` reports it (done).
3. **Initialization.** The constraints or a loop of the graph need values to start from. The advice is `FromPriors()`, or `check_loops`. `MissingInitializationError` reports it (done).

### `check(model)` and `check_loops(model)` (RxInfer)

Both functions are in RxInfer, because they need the rules, the constraints, and the initialization. They use the public API of GraphPPL. They do not run inference, and they never change the model.
They take the keyword arguments of `infer`, because the constraints, the data, and the initialization change the result. They also take a created model. `infer` runs these checks only after an error, so a correct model has no cost.

- `check(model = ..., data = ...)` gives a short list of issues, by the three barriers. Each issue has a kind, a severity, the nodes, the statement, a message, and advice. An assignment can test the list in code.
- `check_loops(model = ..., data = ...)` gives the loops of the dependencies (see below), the variables of each loop, and which variables can start it, with an example of `@initialization`.
- The result shows itself as the picture of the model with the nodes of the issues or the loops marked, and as text in the terminal.
- An error about initialization names `check_loops`.

#### What a loop is

The structure of the model is not sufficient to find a loop. Three things together give the inputs of a message:

- the structure of the model;
- the constraints, because a rule reads messages from its own cluster and marginals from the other clusters;
- the node and its algorithm, because they can declare their own inputs (`@define_dependencies`). For example, a rule of a Delta node can read the inbound message on the same edge.

Thus `check_loops` does not search the graph of the model. It makes a graph of dependencies: one vertex for each message and each marginal, and one edge for each input.
ReactiveMP gives the inputs of each message with `resolve_dependencies`, the same function that the engine uses. The check does not copy those rules.

- A *loop* is a strongly connected component of this graph.
- A quantity is *computable* if all its inputs are computable, or if it has an initial value. An initial value comes from `@initialization`, from `FromPriors()`, from the statement (`initial_messages`), or from the node.
- A loop needs an initialization if its quantities are not computable. The check then tries each variable of the loop, and reports which ones are sufficient.

`resolve_dependencies` is internal to ReactiveMP. It must become public before a release.

| Issue | Reported by | State |
|---|---|---|
| A prior that is not conjugate, without a fallback | `check` | Done |
| Unknown variables of a statement that stay joint | `check` | Done |
| A loop without an initialization | `check`, `check_loops` | Done |
| A name in the model, or a data name, that does not exist | `ModelError` | Done |
| A constraint that names a variable that does not exist | A warning with the most similar name | Done |
| A variable that no statement uses, or an argument that the model does not use | - | Open |
| A cluster without a rule | - | Open. An empty result of `check` does not guarantee that inference works. |

`visualize`, `add_link!`, and `add_mark!` of GraphPPL draw the results (decision 0019).
The documentation of RxInfer has one page for `check` and `check_loops`, and one page for each of the first two barriers.

## Open

- `NormalMixture` without constraints gives an `ArgumentError` about clusters, not a `MissingFactorizationError`.
- `infer` with a data stream and without `autoupdates` gives a `MethodError`.
- A prior with a wrong support, for example a `Dirichlet` prior for a variance, needs its own message.
- A name in `@initialization` that is not in the model gives `KeyError: key :tau not found`. It needs a message with the most similar name.
- The two open rows of the table above.

## Consequences

- `create_model` throws a `ModelError` where 4.x throws a `MethodError`, a `BoundsError`, an `UndefVarError`, or an `ErrorException`. The migration guide says so.
- The typical mistakes in a model are tests in `test/model_errors_tests.jl`. The mistakes of inference are tests in RxInfer.
- The contracts of the construction layer do not change: they tell which error the layer throws, and `create_model` explains it.
