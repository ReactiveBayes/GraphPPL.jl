# 0016: Model patches for model discovery

- Status: deferred to a separate effort after 5.0. The hard part is scope: which `mu` a patch changes if a submodel also has a `mu`, and if the patch itself is a submodel with a `mu`.
- Date: 2026-12-11, revised 2026-12-23
- Partly supersedes: 0007 (point 2), only if in-place editing (part 2) is accepted

## Context

Model discovery changes a model step by step: it replaces a prior, removes a factor, or adds a variable, and then it runs inference again.
In 5.0 the graph is append-only (decision 0007).

There are three places where a change can occur:

| Place | Advantage | Disadvantage |
|---|---|---|
| The model generator, before the graph exists | `infer` takes a generator, so inference works without changes. Plugins, constraints, and data see a normal model. | The full graph is built again. |
| A created model, into a new model | The old model stays valid. | Must copy contexts, extras, and the state of the inference package. |
| A created model, in place | No rebuild. | Needs removal in the storage, and an incremental protocol for each plugin. |

## Proposal

Part 1, patches on the generator:

1. `@patch` describes the changes. `patch(generator, p)` returns a new generator. The original does not change.
2. The patch applies while the model is built, at the point where a `~` statement makes its node. The submodel syntax is the same as in `@constraints`.
3. Patches compose: `patch(patch(m, p1), p2)`.
4. A rule that matches no statement is an error, with the nearest names in the message (decision 0017).
5. Each new node keeps its patch in the `created_by` extra.

Syntax sketch (not decided):

```julia
wider_prior = @patch begin
    mu ~ Normal(mean = 0, var = 100)     # replace the statement that defines `mu`
    for q in noise_model                 # in each call of this submodel
        tau ~ Gamma(1, 1)
    end
    delete(outlier)                      # remove a variable and its statement
end

infer(model = patch(coin(), wider_prior), data = data)
```

Part 2, in-place editing: later, and only if a use case shows that the rebuild is too slow.
It needs a storage trait `supports_removal(S)`, removal functions on the write path, hooks for removed nodes, and an incremental form of `on_model!`.

## Open questions

- What does a rule match when more than one statement defines the name, for example `x[1]` and `x[i]`?
- What happens to a variable that no statement uses after `delete`?
- Is `@patch` or `@model_patch` the better name? The working names are `@patch` and `patch`.

## Consequences

- Part 1 changes no storage contract. It changes `model-construction.md`, `dsl.md`, and `public-api.md`.
- Tests compare a patched model with the same model written by hand.
