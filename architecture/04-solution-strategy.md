# 4. Solution strategy

This section gives the main ideas of the design. Each idea comes from a goal in section 1.

| Goal | Approach | Details |
|---|---|---|
| Separate the language from the storage | The model-construction code uses only the storage interface `AbstractGraphStorage`. One concrete `Model` type wraps the storage. | Decisions 0001 and 0011, section 5 |
| Type stability | The strategy, the plugins, the storage type, and the schema of the node data are type parameters of the model. The plugins declare their extra fields. `create_model` computes the node data types from these declarations. | Decision 0004 |
| Type stability | Compile-time values (`Static.True`, `StaticInt`, `StaticInterfaces`) select methods by dispatch, not by branches at run time. | Section 8 |
| Keep all functionality | The end-to-end tests of 4.9 are the oracle. A test can change only for a rename that a decision allows. | Decision 0006 |
| Points of variation | Three abstract types: `AbstractGraphStorage` (storage), `AbstractStrategy` (interpretation of nodes), `AbstractPlugin` (extra behavior; optional, decision 0015). All other parts are concrete. | Decisions 0001, 0002, 0009, 0010, 0011 |
| The storage is a free choice | The caller chooses the storage at `create_model`. The strategy does not choose it. | Decision 0003 |
| One language, many users | The `@model` macro generates only calls to a small runtime API. The meaning of each node comes from the strategy. | Section 5, `dsl.md` |
| Variables of unknown shape | Lazy references (`VariableRef`, `ProxyLabel`) postpone the creation of variable nodes until their first use. | Section 8 |
| Each contract is checked | Each interface has a conformance test. Each implementation runs it. | Decision 0006, section 10 |
