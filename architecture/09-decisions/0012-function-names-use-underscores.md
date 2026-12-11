# 0012: Function names split words with an underscore

- Status: accepted
- Date: 2026-12-08

## Context

GraphPPL 4.9 uses two styles for function names:

- joined words: `getname`, `getcontext`, `getextra`, `getorcreate!`, `getproperties`;
- words split with an underscore: `is_variable`, `is_constant`, `add_toplevel_model!`.

The branch started to use underscores everywhere (`get_name`, `get_extra`, `get_functional_form`).
Two styles make the API hard to guess. 5.0 is a breaking release (decision 0005).

## Decision

1. Each function name that GraphPPL owns splits its words with an underscore.
   Examples: `get_name`, `get_context`, `get_extra`, `set_extra!`, `has_extra`, `get_or_create!`.
2. Names that GraphPPL does not own keep their style. Examples: `haskey`, `getindex`, `isempty`, `showerror` (Base), `nv`, `ne` (Graphs).
3. Abbreviations are not used where a full word is clear. Example: `get_functional_form`, not `fform`.
4. Type names stay in `CamelCase`.
5. A layer gets the new names when we change that layer. All layers have the new names (2026-12-09). `migration-rxinfer.md`, section 15, lists each rename.

## Consequences

- RxInfer must rename its calls. `migration-rxinfer.md` lists each rename.
- The 4.9 names are not kept as aliases. An alias makes two names for one function.
