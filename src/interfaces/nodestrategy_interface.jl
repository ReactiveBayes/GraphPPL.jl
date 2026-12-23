"""
    AbstractStrategy

Abstract interface defining strategies for factor node interpretation in GraphPPL.jl.
This defines how factor nodes should be interpreted, behaved, and parametrized,
allowing for different strategies to be integrated with the core modeling framework.
"""
abstract type AbstractStrategy end

"""
    get_aliases(strategy::AbstractStrategy, fform)

Returns a collection of aliases for `fform` specific to the chosen strategy.
This function must be implemented by concrete strategy subtypes.
"""
function get_aliases end

get_aliases(strategy::AbstractStrategy, fform) = throw(GraphPPLInterfaceNotImplemented(get_aliases, typeof(strategy), AbstractStrategy))

"""
    get_factor_alias(strategy::AbstractStrategy, fform, interfaces)

Returns the specific alias for a given `fform` and `interfaces` combination,
according to the chosen strategy.
This function must be implemented by concrete strategy subtypes.
"""
function get_factor_alias end

get_factor_alias(strategy::AbstractStrategy, fform, interfaces) = throw(GraphPPLInterfaceNotImplemented(get_factor_alias, typeof(strategy), AbstractStrategy))

"""
    get_interfaces(strategy::AbstractStrategy, fform, ninterfaces)

Returns the interface specification (e.g., names, types) for a given `fform`
and a specific number of interfaces `ninterfaces`, according to the strategy.
`ninterfaces` is typically an `Integer` or `StaticInt`.
This function must be implemented by concrete strategy subtypes.
"""
function get_interfaces end

get_interfaces(strategy::AbstractStrategy, fform, ninterfaces) = throw(GraphPPLInterfaceNotImplemented(get_interfaces, typeof(strategy), AbstractStrategy))

"""
    get_interface_aliases(strategy::AbstractStrategy, fform)

Returns the aliases for interfaces of a given `fform`, according to the strategy.
This function must be implemented by concrete strategy subtypes.
"""
function get_interface_aliases end

get_interface_aliases(strategy::AbstractStrategy, fform) =
    throw(GraphPPLInterfaceNotImplemented(get_interface_aliases, typeof(strategy), AbstractStrategy))

"""
    get_default_parametrization(strategy::AbstractStrategy, nodetype, fform, rhs)

Returns the default parametrization for a given `fform` and `rhs` (right-hand side of an expression),
considering the `nodetype` and the chosen strategy.
This function must be implemented by concrete strategy subtypes.
"""
function get_default_parametrization end

get_default_parametrization(strategy::AbstractStrategy, nodetype, fform, rhs) = throw(GraphPPLInterfaceNotImplemented(get_default_parametrization, typeof(strategy), AbstractStrategy))

"""
    get_pretty_name(strategy::AbstractStrategy, fform)

    get_pretty_name(fform)

The name of a factor node in pictures. Optional: a strategy can add a method for its own
node names. The default calls the one-argument method, which gives `string(fform)`. The one-argument method can
be extended for a type, independent of the strategy (as `prettyname(fform)` in 4.9).
"""
function get_pretty_name end

get_pretty_name(::AbstractStrategy, fform) = get_pretty_name(fform)
get_pretty_name(fform) = string(fform)

"""
    warnings_enabled(strategy::AbstractStrategy)

Whether GraphPPL emits optional warnings during model construction. Optional: the default is `true`.
A strategy can add a method to opt out.
"""
function warnings_enabled end

warnings_enabled(::AbstractStrategy) = true

"""
    instantiate(strategy_type::Type{<:AbstractStrategy})

Instantiates a default strategy object of the specified `strategy_type`.
This function must be implemented for each concrete strategy type that subtypes `AbstractStrategy`.

# Arguments
- `strategy_type::Type{<:AbstractStrategy}`: The type of the strategy to instantiate.

# Returns
- An instance of the specified `strategy_type`.
"""
function instantiate end

instantiate(strategy_type::Type{S}) where {S <: AbstractStrategy} =
    throw(GraphPPLInterfaceNotImplemented(instantiate, strategy_type, AbstractStrategy))

"""
    NodeType

Abstract type representing either `Composite` or `Atomic` trait for a given object. With `DefaultStrategy`, everything except a `@model` function is `Atomic`.
"""
abstract type NodeType end

"""
    Composite

`Composite` object used as a trait of structs and functions that are composed of multiple nodes and therefore implement `make_node!`.
"""
struct Composite <: NodeType end

"""
    Atomic
`Atomic` object used as a trait of structs and functions that are composed of a single node and are therefore materialized as a single node in the factor graph.
"""
struct Atomic <: NodeType end

"""
    get_node_type(strategy::AbstractStrategy, fform)

Returns a `NodeType` object (`Atomic` or `Composite`) for a given strategy and `fform`.
This function must be implemented by concrete strategy subtypes.
"""
get_node_type(strategy::AbstractStrategy, fform) = throw(GraphPPLInterfaceNotImplemented(get_node_type, typeof(strategy), AbstractStrategy))

"""
    NodeBehaviour

Abstract type representing either `Deterministic` or `Stochastic` for a given object. `DefaultStrategy` gives `Deterministic` for an object without a specific method.
"""
abstract type NodeBehaviour end

"""
    Stochastic

`Stochastic` object used to parametrize factor node object with stochastic type of relationship between variables.
"""
struct Stochastic <: NodeBehaviour end

"""
    Deterministic

`Deterministic` object used to parametrize factor node object with determinstic type of relationship between variables.
"""
struct Deterministic <: NodeBehaviour end

"""
    get_node_behaviour(strategy::AbstractStrategy, fform)

Returns a `NodeBehaviour` object (`Deterministic` or `Stochastic`) for a given strategy and `fform`.
This function must be implemented by concrete strategy subtypes.
"""
get_node_behaviour(strategy::AbstractStrategy, fform) = throw(GraphPPLInterfaceNotImplemented(get_node_behaviour, typeof(strategy), AbstractStrategy))

