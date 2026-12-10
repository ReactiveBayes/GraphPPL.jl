# 0006: The test runner and the behavioral oracle

- Status: accepted
- Date: 2026-12-08

## Context

On `main`, the tests use ReTestItems. `make test` runs them, and `make test test_args="folder:file"` runs a part of them.
Each test item includes `testutils.jl`.

The branch changed the runner to TestItemRunner, with `@testmodule TestUtils` and `setup = [TestUtils]`.
The branch also rewrote many tests at the same time as the code.
Thus, no fixed set of tests shows that the behavior stays the same.

## Decision

1. GraphPPL keeps the ReTestItems runner and the `Makefile` of `main`.
   The shared test modules use `@testsetup module`.
2. The end-to-end tests of `main` are the behavioral oracle for 5.0.
   These tests use the public API, for example `create_model`, `filter`, and `as_node`. They include:
   - `test/graph_construction_tests.jl`
   - `test/model_macro_tests.jl`
   - `test/multi_and_zero_output_tests.jl`
   - the integration tests of the plugins
3. A change to an oracle test is permitted only for a rename that decision 0005 allows, or for a change that a decision record accepts.
   The test must check the same behavior after the change.
4. Each contract in `05-building-blocks/` has a conformance test.
   The conformance test for the storage interface is a function that takes a storage type.
   Each storage implementation runs it.
5. Unit tests for internal functions can change with the code.

## Consequences

- The work has a clear end state: all oracle tests pass on 5.0.
- When a test changes, the reviewer checks that the test still checks the same behavior.
- Tests that call internal functions of 4.9 (for example `graph_engine_tests.jl`) are not oracle tests. They are replaced by unit tests and conformance tests.
