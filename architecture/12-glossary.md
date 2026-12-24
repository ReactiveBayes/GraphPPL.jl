# 12. Glossary

This document defines the terms that the other architecture documents use.
Each term has one meaning only.
The code names are in `code` font. They are the 5.0 names (see decisions 0009 and 0012). `docs/src/migration_4_to_5.md` gives the 4.9 names.

## The graph

**Factor graph**
: A bipartite graph. It has variable nodes and factor nodes.
  Each edge connects one variable node to one factor node.
  An edge never connects two variable nodes or two factor nodes.

**Variable node**
: A node for one random variable, one data value, or one constant.
  A variable node has these properties:

  | Property | Meaning |
  |---|---|
  | name | The name of the variable in the model, for example `:θ`. |
  | index | The index in a collection, for example `3` for `x[3]`, or `nothing`. |
  | kind | One of `random`, `data`, `constant`, `unknown`. |
  | value | The value of a constant, or the value of a folded deterministic data variable (see "Folding"). |
  | link | The variable nodes that a deterministic anonymous variable came from. |
  | context | The context in which GraphPPL created the node. |

**Variable kind**
: `random`: a latent variable. Inference gives a posterior for it.
  `data`: an observed variable. Its value comes from outside the model, maybe later.
  `constant`: a value that is known when GraphPPL creates the model.
  `unknown`: a data label that has no kind yet.

**Anonymous variable**
: A variable that the user did not name.
  For example, `x ~ Normal(f(y), 1)` creates an anonymous variable for the result of `f(y)`.
  The name of an anonymous variable is the reserved name `:anonymous_var_graphppl`.
  "Anonymous" is a property of the name. It is not a kind.
  Each anonymous variable has a unique key in its context.

**Factor node**
: A node for one factor of the joint distribution, or for one deterministic function.
  A factor node has a functional form, a context, and the data that plugins add.

**Functional form** (`fform`)
: The object that a factor node represents.
  It can be a type (`Normal`), a function (`+`, `sqrt`), or another object, for example a distribution instance in `θ ~ Beta(1, 1)`.

**Factor key**
: The key that identifies factors of the same functional form in a context.
  A function or a type is its own key.
  Any other object has its type as its key.
  GraphPPL never hashes or compares the value of such an object.
  Thus, `Beta(1, 1)` and `Beta(1.0, 1.0)` give two different factor nodes.

**Interface**
: A named slot of a factor node, for example `out`, `μ`, or `σ`.
  Each edge connects a variable node to one interface.
  An interface can be indexed. Then the interface connects to a vector of variables, and each edge has an index.

**Edge**
: The connection between one variable node and one interface of one factor node.
  An edge has the interface name and an optional index.

**Label**
: A small value that identifies one node in a graph storage.
  `VariableNodeLabel` identifies a variable node.
  `FactorNodeLabel` identifies a factor node.
  A label is valid only for the storage that made it.

**Extras**
: A store of extra data on a node or on an edge.
  Plugins and downstream packages write to and read from the extras.
  A key in the extras is a typed key: the key has a name and the type of its value.
  Each plugin declares its keys before model creation.

**Schema**
: The list of all extra keys and their types for one element (variable node, factor node, or edge) in one model.
  `create_model` makes the schema from the declarations of all plugins.
  The node data types are parametric on the schema. Thus, the compiler knows the type of each extra.

## The model

**Model**
: The result of model creation. The type is `Model`.
  The model contains the graph storage, the root context, the strategy, the plugins, and the source code of the model (decision 0011).

**Graph storage**
: The part of the model that keeps the nodes, the edges, and their data.
  The abstract type `AbstractGraphStorage` defines its interface. `BipartiteStorage` is the default implementation.
  A storage knows only nodes, edges, and their data. It does not know contexts, strategies, or plugins.

**Context**
: The scope of one call of a model or a submodel.
  A context keeps:
  - the names of the variables in this scope, and the nodes for them;
  - the factor nodes that GraphPPL created in this scope, for each factor key;
  - the child contexts, one for each submodel call;
  - the return value of the model function;
  - the node creation options of the call (for example inline constraints).

  The contexts make a tree. The root context is the context of the top-level model.

**Submodel**
: A model that another model calls with `~`, for example `y ~ my_submodel(x = x)`.
  A submodel is a composite node.

**Atomic node**
: A functional form that becomes exactly one factor node.

**Composite node**
: A functional form that becomes a subgraph.
  Each model that `@model` defines is a composite node.
  GraphPPL creates no factor node for a composite node.
  It creates a child context and runs the body of the submodel in it.

**Stochastic node**
: A functional form that defines a probabilistic relation, for example `Normal`.
  GraphPPL always creates a node for it.

**Deterministic node**
: A functional form that defines a deterministic function, for example `+` or `sqrt`.

**Folding**
: The evaluation of a deterministic node at model creation time.
  Folding applies only when the result goes to an anonymous variable.
  If the result goes to a named variable and no argument is a variable, GraphPPL gives an error.
  If all arguments are constants, GraphPPL calls the function and creates a constant variable for the result.
  If all arguments are constants or data, GraphPPL creates a data variable. Its value is the function and the arguments.
  In these two cases, GraphPPL creates no factor node.
  In all other cases, GraphPPL creates a factor node and a random variable.

## Model syntax and its runtime objects

**`~` statement**
: `lhs ~ f(args...) where { options }`.
  It connects the variable on the left to a new node for `f`.

**`:=` statement**
: A deterministic statement. GraphPPL converts `x := f(a)` to `x ~ f(a) where { is_deterministic = true }`.

**`.~` statement**
: The broadcast form of `~`. It creates one node for each element.

**Node creation options**
: The options in the `where { ... }` block of a statement, for example `meta`, `q`, `created_by`.
  Plugins read them.

**VariableRef**
: A lazy reference to a variable name in a context.
  The generated code creates a `VariableRef` when it sees a new name.
  For an atomic node, GraphPPL creates the variable node at once. For a submodel without an index, it creates the variable nodes only when the reference is used.
  Then the shape of a variable (single, vector, or tensor) comes from its first use.
  A `VariableRef` can also hold an external collection, for example the data for `y`.
  Then the collection limits the indices that the model can use.

**ProxyLabel**
: A reference to a variable from a parent context, with an optional index.
  Submodels and the left side of `~` use proxy labels.
  A proxy label has a flag `maycreate`. This flag tells if the use of the label can create new variable nodes.

**Data label**
: A `VariableRef` of kind `data`, wrapped in a proxy label.
  The callback of `create_model` uses `data_label` to give data to the model.

**`new(x[i])`**
: Syntax that forces the creation of a new variable for `x[i]`.

**`local x ~ ...`, `local x .~ ...`**
: Syntax that creates a variable, or an array of variables, that is local to one loop iteration.

## Configuration

**Strategy** (in 4.x: "backend")
: An object that tells GraphPPL how to interpret each functional form:
  the node type (atomic or composite), the node behavior (stochastic or deterministic), the interfaces, the aliases, and the default parametrization.
  The abstract type is `AbstractStrategy`. RxInfer gives its own strategy. `DefaultStrategy` is for tests and for pictures of models.

**Alias**
: A different functional form or interface name that means the same thing.
  For example, a strategy can map `+` to `sum`, or the interface `mean` to `μ`.

**Default parametrization**
: The rule that maps positional arguments to interface names, for example `Normal(m, v)` to `(μ = m, σ = v)`.

**Plugin**
: An object that adds behavior to model creation.
  A plugin can process each new variable node, factor node, and edge.
  A plugin can also process the complete model at the end.
  A plugin can subtype `AbstractPlugin`, but it does not have to (decision 0015). Each plugin declares the extra fields that it adds (see "Schema").
  Examples: variational constraints, meta, node ID, node tag, created-by, statement.

**ModelGenerator**
: A lazy model call. It keeps the model function and its arguments, the plugins, the strategy, the storage type, and the source code.
  `create_model` turns a generator into a model.

## Errors and pictures

**Statement info**
: The code of a statement, its file and line, and the loops around it.
  The type is `StatementInfo`. The `@model` macro makes one for each statement. `NodeStatementPlugin` keeps it on the factor nodes.

**Model error**
: The error of `create_model` for a known mistake in a model. The type is `ModelError`.
  It names the statement and tells what to try. It keeps the original error.

**View**
: The data of the picture of a model, without a format. The type is `ModelView`.
  The nodes of one statement are one group in the view, and a loop is one step.

**Renderer**
: Code that draws a view in one format: interactive HTML, SVG, Mermaid, or text.

**Link** (in a view)
: An arrow that is not an edge of the factor graph, for example an automatic update of RxInfer. `add_link!` makes it.
  Do not confuse it with `get_link` of a variable node.

**Mark**
: A sign on a node of a view, with a severity and a text. `add_mark!` makes it. `check_model` in RxInfer uses marks to show problems.

**Note** (in a view)
: A text about a node, in a tag beside it. The tag has its own space in the layout. `add_note!` makes it. A note on a variable is its form
  constraint. RxInfer adds a note with the algorithm of a factor node.
