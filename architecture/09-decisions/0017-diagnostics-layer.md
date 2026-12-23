# 0017: Diagnostics: errors that explain themselves, and `check(model)`

- Status: proposed (the direction is agreed)
- Date: 2026-12-11, revised 2026-12-23

## Context

Most errors in a model specification are text only. An error does not tell the statement, the source line, or the submodel.
`experiments/student_mistakes.jl` runs 16 typical mistakes on RxInfer 6.3.0. No message gives the line in the model, and the traces have 18 to 113 frames.

There are two audiences. Master students (the BMLIP course, in Pluto) need the cause and one fix.
Experts need the same, and also the original exception and the advanced options.

## Proposal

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

```text
In `y ~ Bernoulli(p)`, line 4 of `coin`:
the prior of `p` is Normal, but this likelihood needs a Beta prior.
Try:       p ~ Beta(1, 1)
Advanced:  keep this prior and use an approximation (link to the documentation)
```

### Non-conjugate priors (RxInfer)

1. A non-conjugate prior is valid. It is not a mistake for an expert, because `fallback = NaturalGradientPropagation()` or `LocalLaplace()` can handle it.
2. The message first suggests the conjugate prior, because the course teaches that. Then it gives the advanced options.
3. RxInfer keeps a table of conjugate pairs. The table makes a check possible before inference.
4. At run time, the undefined type also gives a suggestion: in `ProductOf{NormalMeanVariance, Beta}`, `Beta` is the form of the likelihood message.
   This works for pairs that the table does not have, but it applies only when one of the two parts comes from the prior.
5. An environment variable shows or hides the advanced options. The default shows them. The course can hide them. Working name: `RXINFER_ADVANCED_HINTS`.

### The general banner of RxInfer

The present banner (`inference_process_error` in `src/inference/inference.jl`) is the same text for each error.
Replace it with help for the kind of error. An unknown error gives one line with the link to the discussions.

### `check(model)`

`check(model)` returns a list of issues and does not run inference. It never changes the model.
Each issue has a kind, a severity, the nodes, the location, and a message. An assignment can test the list in code.

| Issue | Package |
|---|---|
| A variable that no statement uses | GraphPPL |
| Data or an argument that the model does not use | GraphPPL |
| A constraint that names a variable that does not exist, with the nearest name | GraphPPL |
| Form constraints that conflict | GraphPPL |
| Data names that do not agree with the arguments of the model | RxInfer |
| A non-conjugate pair without a fallback | RxInfer |
| A loop or a factorization that needs an initialization | RxInfer |

An inference package adds its own checks through a function on the strategy.

## Open questions

- Does `check` take the model, or the generator and the data? RxInfer needs the data for some checks.
- Does `infer` run the cheap checks always, or only after an error?

## Consequences

- `model-construction.md`, `model.md` (M4), `dsl.md`, `strategy.md`, and `public-api.md` change.
- The 16 mistakes become a permanent test set. Each test checks the exception type, the statement, the location, and the suggestion.
- Oracle tests that match the text of a message change when this record is accepted (decision 0006, point 3).
