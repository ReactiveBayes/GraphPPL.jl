# GraphPPL architecture

This folder is the specification for the architecture of GraphPPL 5.0.
It tells what the parts of the package are, what each part must do, and how the parts connect.
The source code is one implementation of this specification.

## Status

The 5.0 work is in the draft pull request #336 (branch `interface_disentanglement`): the refactor, GraphPPL 4.10, the new errors, and the new pictures.
The matching RxInfer work is in the draft pull request ReactiveBayes/RxInfer.jl#717 (branch `graphppl-5`).
These documents give the target design. They are for the time of the development, and they will possibly be removed before the release.
[`13-roadmap.md`](13-roadmap.md) tells what is done and what is open.

## Structure

The documents follow the [arc42](https://arc42.org) template. The diagrams use Mermaid and the C4 levels.

| Section | File | Contents |
|---|---|---|
| 1 | [`01-goals.md`](01-goals.md) | What GraphPPL does, the goals of 5.0, and the quality goals (design principles) |
| 2 | [`02-constraints.md`](02-constraints.md) | The technical and organizational constraints |
| 3 | [`03-context.md`](03-context.md) | GraphPPL and the systems around it (C4 level 1) |
| 4 | [`04-solution-strategy.md`](04-solution-strategy.md) | The main ideas of the design |
| 5 | [`05-building-blocks/`](05-building-blocks/README.md) | The layers, the dependency rule, and one contract for each layer (C4 levels 2 and 3) |
| 6 | [`06-runtime.md`](06-runtime.md) | What occurs when GraphPPL runs: the stages and the sequence diagrams |
| 8 | [`08-patterns.md`](08-patterns.md) | The patterns that more than one layer uses |
| 9 | [`09-decisions/`](09-decisions/) | The design decisions and the reasons for them |
| 10 | [`10-quality.md`](10-quality.md) | How to check the quality goals |
| 11 | [`11-risks.md`](11-risks.md) | The risks and the technical debt |
| 12 | [`12-glossary.md`](12-glossary.md) | The terms that all other documents use |
| 13 | [`13-roadmap.md`](13-roadmap.md) | The state of the work, the agreed direction, and the open questions (not an arc42 section). Start here to continue the work. |
| — | [`migration-rxinfer.md`](migration-rxinfer.md) | The changes that RxInfer must make for 5.0 (not an arc42 section) |

Section 7 of arc42 (deployment view) does not apply to a Julia library.

Read sections 1, 12, and 5 first. Then read the other sections when you need them.

## Rules for these documents

1. The documents are normative.
   "Must" is a requirement. "Should" is a recommendation. "Can" is a permission.
2. A document tells the behavior and the contract of a part. It does not repeat the code.
   The docstrings in the code are the API reference.
3. Each contract names the test that checks it. That test is the executable form of the contract.
4. If the code and a document are different, one of them has a bug.
   Make a decision about which one is correct. Then correct the other one.
5. Change a document in the same commit as the code that the change affects.
6. Record each design decision in `09-decisions/` with the next free number.
   After a decision is committed, do not change it. Write a new decision that replaces it.
   Before the first commit, a decision can change. A decision with the status "proposed" can also change.
7. Write in ASD-STE100 Simplified Technical English where possible.
   Code names, file paths, and quoted text stay as they are.
8. Function names that GraphPPL owns split words with an underscore, for example `get_extra` (decision 0012).

## The sources of truth

| Question | Source of truth |
|---|---|
| Which layers exist, and what can each layer use? | These documents |
| What must an implementation of an interface do? | The contract document and its conformance test |
| What does a model specification produce, in detail? | The end-to-end tests (for example `test/graph_construction_tests.jl`) |
| What do the functions do, one by one? | The docstrings |

The behavior of GraphPPL 4.9 is the reference for the behavior of 5.0. The one addition of 4.10, `warnings_enabled`, is also in 5.0.
The 5.0 release can change names and the API. It must keep all functionality.
