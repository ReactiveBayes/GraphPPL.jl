# 10. Quality requirements

This section tells how to check the quality goals of section 1.

## Type stability (principle 1)

| ID | Requirement | Check |
|---|---|---|
| T1 | Each function of the storage interface is type stable for `BipartiteStorage` with concrete data types. | `@inferred` in the conformance test of the storage |
| T2 | A read of an extra with a typed key returns the declared type and does not allocate. | `@inferred` and `@allocated` in the node data tests |
| T3 | A write of an extra does not allocate after the first write. | `@allocated` in the node data tests |
| T4 | `make_node!` for an atomic node with known interfaces is type stable. | `@inferred` in the model-construction tests |
| T5 | The type of a created model is concrete. | `isconcretetype(typeof(model))` in the generator tests |

## Functionality (principle 2)

| ID | Requirement | Check |
|---|---|---|
| F1 | All oracle tests of decision 0006 pass. | `make test` |
| F2 | The RxInfer integration test passes with the RxInfer pull request for 5.0. | The integration test workflow of `main` |
| F3 | Each 4.9 name that 5.0 removes or changes has a line in the migration guide. | Review |

## Performance

| ID | Requirement | Check |
|---|---|---|
| P1 | The time for model creation. | Open. The maintainers decide the target at the end of the work, with the benchmarks in `benchmark/`. |
| P2 | The compile time of the first model creation. | Open. Same as P1. |

## Maintainability (principles 3 and 4)

| ID | Requirement | Check |
|---|---|---|
| M1 | No code outside a storage implementation reads its fields. | Review. A search for `.graph` outside `src/storage/` finds nothing. |
| M2 | Each contract in section 5 has a conformance test. | Review |
| M3 | Each design decision has a record in section 9. | Review |
