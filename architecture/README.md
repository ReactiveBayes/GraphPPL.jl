# GraphPPL architecture

This folder describes the design of GraphPPL: its ideas, its parts, its scope, and its limitations.
It tells what each part must do, how the parts connect, and why the design is as it is.

## Living documents

These documents change together with the package. Nothing in them is final:

- A decision is the best choice for the reasons that its record gives. If a reason changes, the decision can change.
- The documents must agree with the implementation. A change of the code that changes the design also changes the document, in the same pull request.
- The documents describe the package as it is now. They are not a plan of work: open tasks belong in the issues and the pull requests on GitHub.
- An idea for the future is welcome in [`13-ideas.md`](13-ideas.md). An idea is a direction that the design permits, and not a promise.

## Structure

The documents follow the [arc42](https://arc42.org) template. The diagrams use Mermaid and the C4 levels.

| Section | File | Contents |
|---|---|---|
| 1 | [`01-goals.md`](01-goals.md) | What GraphPPL does, the philosophy of the package, and the quality goals (design principles) |
| 2 | [`02-constraints.md`](02-constraints.md) | The technical and organizational constraints |
| 3 | [`03-context.md`](03-context.md) | GraphPPL and the systems around it (C4 level 1) |
| 4 | [`04-solution-strategy.md`](04-solution-strategy.md) | The main ideas of the design |
| 5 | [`05-building-blocks/`](05-building-blocks/README.md) | The layers, the dependency rule, and one contract for each layer (C4 levels 2 and 3) |
| 6 | [`06-runtime.md`](06-runtime.md) | What occurs when GraphPPL runs: the stages and the sequence diagrams |
| 8 | [`08-patterns.md`](08-patterns.md) | The patterns that more than one layer uses |
| 9 | [`09-decisions/`](09-decisions/) | The design decisions and the reasons for them |
| 10 | [`10-quality.md`](10-quality.md) | How to check the quality goals |
| 11 | [`11-risks.md`](11-risks.md) | The risks and the known limitations |
| 12 | [`12-glossary.md`](12-glossary.md) | The terms that all other documents use |
| 13 | [`13-ideas.md`](13-ideas.md) | Ideas that the design permits and the package does not have (not an arc42 section) |
| | [`migration-rxinfer.md`](migration-rxinfer.md) | How the API for inference packages changed from 4.9 to 5.0, with RxInfer as the example (not an arc42 section) |
| | [`experiments/`](experiments/README.md) | The scripts behind some measurements in the decisions |

Section 7 of arc42 (deployment view) does not apply to a Julia library.

Read sections 1, 12, and 5 first. Then read the other sections when you need them.

## Rules for these documents

1. The documents are normative.
   "Must" is a requirement. "Should" is a recommendation. "Can" is a permission.
2. A document tells the behavior and the contract of a part. It does not repeat the code.
   The docstrings in the code are the API reference.
3. Each contract names the test that checks it. That test is the executable form of the contract.
4. If the code and a document are different, one of them has a bug.
   Decide which one is correct. Then correct the other one.
5. Change a document in the same pull request as the code that the change affects.
6. Record each design decision in `09-decisions/` with the next free number.
   If the choice itself changes, write a new decision, and name it in the status of the old one. Thus the reasons of the old choice stay readable.
   If only a detail changes, for example a name or a file, correct the record.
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

Many contracts compare with GraphPPL 4.9, because its behavior is the reference for 5.0 (decision 0005). "As in 4.9" means that the behavior did not change.
