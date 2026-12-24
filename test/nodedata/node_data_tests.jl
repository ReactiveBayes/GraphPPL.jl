# Tests for the node data contract: architecture/05-building-blocks/node-data.md
# Each test set is named after the invariant (N1 ... N9) that it checks.

@testsetup module NodeDataSetup
using GraphPPL
import GraphPPL: variable_fields, factor_fields, edge_fields

export PluginA, PluginB, PluginClash, NoFieldsPlugin, records, root_context

struct PluginA end
struct PluginB end
struct PluginClash end
struct NoFieldsPlugin end

GraphPPL.variable_fields(::Type{PluginA}) = @NamedTuple{count::Int, anything::Any}
GraphPPL.factor_fields(::Type{PluginA}) = @NamedTuple{label::String}
GraphPPL.edge_fields(::Type{PluginA}) = @NamedTuple{weight::Float64}
GraphPPL.variable_fields(::Type{PluginB}) = @NamedTuple{maybe::Union{Nothing, Int}, number::Real}
GraphPPL.variable_fields(::Type{PluginClash}) = @NamedTuple{count::Float64}

root_context() = GraphPPL.Context()

# One record of each kind, for the plugins `PluginA` and `PluginB`.
function records()
    V, F, E = GraphPPL.node_data_types(Tuple{PluginA, PluginB, NoFieldsPlugin})
    ctx = root_context()
    v = V(name = :x, index = 1, context = ctx)
    f = F(functional_form = sum, context = ctx)
    e = E(name = :out)
    return v, f, e
end
end

@testitem "node data: schema" setup = [NodeDataSetup] begin
    import GraphPPL: node_data_types, DuplicateExtraFieldError

    @testset "merge of the declarations" begin
        V, F, E = node_data_types(Tuple{PluginA, PluginB})
        @test fieldnames(fieldtype(V, :extras)) == (:count, :anything, :maybe, :number)
        @test fieldnames(fieldtype(F, :extras)) == (:label,)
        @test fieldnames(fieldtype(E, :extras)) == (:weight,)
    end

    @testset "no plugins gives empty stores" begin
        V, F, E = node_data_types(Tuple{})
        @test fieldnames(fieldtype(V, :extras)) == ()
        @test fieldnames(fieldtype(F, :extras)) == ()
        @test fieldnames(fieldtype(E, :extras)) == ()
    end

    @testset "duplicate declaration" begin
        err = try
            node_data_types(Tuple{PluginA, PluginClash})
            nothing
        catch e
            e
        end
        @test err isa DuplicateExtraFieldError
        @test err.key === :count
        @test occursin("PluginA", sprint(showerror, err)) && occursin("PluginClash", sprint(showerror, err))
    end

    @testset "the schema is inferred" begin
        @test (@inferred node_data_types(Tuple{PluginA, PluginB})) isa Tuple
    end
end

@testitem "node data: core fields" setup = [NodeDataSetup] begin
    import GraphPPL: get_name, get_index, get_link, get_value, get_kind, get_context, get_functional_form, is_random, is_data, is_constant, is_anonymous, VariableNameAnonymous

    v, f, e = records()
    @test get_name(v) === :x
    @test get_index(v) == 1
    @test get_link(v) === nothing
    @test get_value(v) === nothing
    @test is_random(v) && !is_data(v) && !is_constant(v)
    @test get_kind(v) === :random
    @test !is_anonymous(v)
    @test get_context(v) === get_context(f)
    @test get_functional_form(f) === sum
    @test get_name(e) === :out
    @test get_index(e) === nothing

    V = typeof(v)
    c = V(name = :c, kind = :constant, value = 3, context = get_context(v))
    @test is_constant(c) && get_value(c) == 3
    a = V(name = VariableNameAnonymous, context = get_context(v))
    @test is_anonymous(a)
end

@testitem "node data: invariants" setup = [NodeDataSetup] begin
    import GraphPPL: NodeDataExtraKey, has_extra, get_extra, set_extra!, UndeclaredExtraError, ExtraAlreadySetError, EmptyExtraError, ExtraKeyTypeError

    @testset "N1: declared keys only" begin
        v, f, e = records()
        @test_throws UndeclaredExtraError set_extra!(v, :label, "x")   # declared for factors, not for variables
        @test_throws UndeclaredExtraError get_extra(f, :count)
        # The reads of 4.9: an undeclared key has no value. Type-stable and without allocations.
        @test (@inferred has_extra(e, NodeDataExtraKey{:nothere, Any}())) === false
        @test (@inferred has_extra(v, :label)) === false
        get_label(x) = get_extra(x, :label, nothing)
        @test (@inferred get_label(v)) === nothing
        @test (@inferred get_extra(e, NodeDataExtraKey{:nothere, Int}(), 0)) === 0
        has_label(x) = has_extra(x, :label)
        has_label(v)
        @test (@allocated has_label(v)) == 0
        msg = sprint(showerror, UndeclaredExtraError(:label, typeof(v)))
        @test occursin("variable_fields", msg)
    end

    @testset "N2: empty start" begin
        v, f, e = records()
        @test !has_extra(v, :count) && !has_extra(v, :anything) && !has_extra(v, :maybe)
        @test !has_extra(f, :label)
        @test !has_extra(e, :weight)
        @test_throws EmptyExtraError get_extra(v, :count)
        @test get_extra(v, :count, -1) == -1
    end

    @testset "N3: write once" begin
        v, _, _ = records()
        @test set_extra!(v, :count, 1) == 1
        @test_throws ExtraAlreadySetError set_extra!(v, :count, 2)
        @test get_extra(v, :count) == 1
    end

    @testset "N4: declared type" begin
        v, _, e = records()
        @test set_extra!(e, :weight, 1) === 1.0          # converted to Float64
        @test_throws Exception set_extra!(v, :count, "one")
        @test !has_extra(v, :count)
    end

    @testset "N5: typed key agrees" begin
        v, _, _ = records()
        set_extra!(v, NodeDataExtraKey{:count, Int}(), 3)
        @test get_extra(v, NodeDataExtraKey{:count, Int}()) === 3
        @test get_extra(v, NodeDataExtraKey{:count, Integer}()) === 3   # a supertype is permitted
        @test_throws ExtraKeyTypeError get_extra(v, NodeDataExtraKey{:count, Float64}())
        @test_throws ExtraKeyTypeError set_extra!(v, NodeDataExtraKey{:anything, Int}(), 1)  # declared `Any` is not a subtype of `Int`
    end

    @testset "N6: nothing is a value" begin
        v, _, _ = records()
        set_extra!(v, :maybe, nothing)
        @test has_extra(v, :maybe)
        @test get_extra(v, :maybe) === nothing
        @test get_extra(v, :maybe, 5) === nothing
    end

    @testset "N7: type stability and no allocations" begin
        v, f, e = records()
        key = NodeDataExtraKey{:count, Int}()
        @test (@inferred has_extra(v, key)) === false
        @test (@inferred set_extra!(v, key, 4)) === 4
        @test (@inferred get_extra(v, key)) === 4
        @test (@inferred Union{Nothing, Int} get_extra(v, NodeDataExtraKey{:maybe, Union{Nothing, Int}}(), 0)) === 0
        @test (@inferred get_extra(e, NodeDataExtraKey{:weight, Float64}(), 0.0)) === 0.0
        read_count(v) = get_extra(v, :count)
        read_count(v)
        @test (@inferred read_count(v)) === 4
        has_count(v) = has_extra(v, key)
        has_count(v)
        @test (@allocated has_count(v)) == 0
        get_count(v) = get_extra(v, key)
        get_count(v)
        @test (@allocated get_count(v)) == 0
        set_weight(e) = set_extra!(e, NodeDataExtraKey{:weight, Float64}(), 2.0)
        # Measure inside a function: at the scope of the test set, Julia 1.10 counts 16 bytes that are not from `set_extra!`.
        # A slot is written once only, so each call uses a new record.
        allocated_set_weight(e) = @allocated set_weight(e)
        allocated_set_weight(records()[3])
        @test allocated_set_weight(records()[3]) == 0
    end

    @testset "N8: concrete records" begin
        v, f, e = records()
        for r in (v, f, e)
            @test isconcretetype(typeof(r))
            @test isconcretetype(fieldtype(typeof(r), :extras))
        end
    end

    @testset "N9: independent records" begin
        v1, _, _ = records()
        v2 = typeof(v1)(name = :y, context = GraphPPL.get_context(v1))
        set_extra!(v1, :count, 10)
        @test !has_extra(v2, :count)
        @test v1.extras.count !== v2.extras.count
    end
end

# main: test/graph_engine_tests.jl, items "NodeData constructor", "NodeDataExtraKey", and "NodeData extra properties".
# In 5.0 a plugin declares the extra keys (decision 0004). The items declare `a`, `b`, `c`, and `d` in a plugin.

@testitem "NodeData constructor (4.9)" setup = [TestUtils] begin
    import GraphPPL: get_context, VariableNodeData, FactorNodeData

    model = TestUtils.create_test_model()
    context = get_context(model)

    @testset "FactorNodeData" begin
        nodedata = GraphPPL.new_factor_data(model, context, String)
        @test nodedata isa FactorNodeData
        @test get_context(nodedata) === context
        output = sprint(show, nodedata)
        @test !isempty(output)
        @test contains(output, "String") # fform
    end

    @testset "VariableNodeData" begin
        nodedata = GraphPPL.new_variable_data(model, context; name = :x, index = 1)
        @test nodedata isa VariableNodeData
        @test get_context(nodedata) === context
        output = sprint(show, nodedata)
        @test !isempty(output)
        @test contains(output, "x") # name
        @test contains(output, "1") # index
    end
end

@testitem "NodeDataExtraKey (4.9)" begin
    import GraphPPL: NodeDataExtraKey, get_key

    @test NodeDataExtraKey{:a, Int}() isa NodeDataExtraKey
    @test NodeDataExtraKey{:a, Int}() === NodeDataExtraKey{:a, Int}()
    @test NodeDataExtraKey{:a, Int}() !== NodeDataExtraKey{:a, Float64}()
    @test NodeDataExtraKey{:a, Int}() !== NodeDataExtraKey{:b, Int}()
    @test get_key(NodeDataExtraKey{:a, Int}()) === :a
    @test get_key(NodeDataExtraKey{:a, Float64}()) === :a
    @test get_key(NodeDataExtraKey{:b, Float64}()) === :b
end

@testitem "NodeData extra properties (4.9)" setup = [TestUtils] begin
    import GraphPPL: get_context, set_extra!, get_extra, has_extra, NodeDataExtraKey, PluginsCollection

    struct ExtraPropertiesPlugin <: GraphPPL.AbstractPlugin end
    GraphPPL.variable_fields(::Type{ExtraPropertiesPlugin}) = @NamedTuple{a::Int, b::Int, c::Float64, d::Int64}
    GraphPPL.factor_fields(::Type{ExtraPropertiesPlugin}) = @NamedTuple{a::Int, b::Int, c::Float64, d::Int64}

    model = TestUtils.create_test_model(plugins = PluginsCollection(ExtraPropertiesPlugin()))
    context = get_context(model)

    @testset for nodedata in (GraphPPL.new_factor_data(model, context, String), GraphPPL.new_variable_data(model, context; name = :x, index = 1))
        @test !has_extra(nodedata, :a)
        @test get_extra(nodedata, :a, 2) === 2
        @test !has_extra(nodedata, :a) # the default should not add the extra property, only return
        set_extra!(nodedata, :a, 1)
        @test has_extra(nodedata, :a)
        @test get_extra(nodedata, :a) === 1
        @test get_extra(nodedata, :a, 2) === 1
        @test !has_extra(nodedata, :b)
        @test_throws Exception get_extra(nodedata, :b)
        @test get_extra(nodedata, :b, 2) === 2

        # In the current implementation it is not possible to update extra properties
        @test_throws Exception set_extra!(nodedata, :a, 2)

        @test !has_extra(nodedata, :b)
        set_extra!(nodedata, :b, 2)
        @test has_extra(nodedata, :b)
        @test get_extra(nodedata, :b) === 2

        constkey_c_float = NodeDataExtraKey{:c, Float64}()

        @test !@inferred(has_extra(nodedata, constkey_c_float))
        @test @inferred(get_extra(nodedata, constkey_c_float, 4.0)) === 4.0
        @inferred(set_extra!(nodedata, constkey_c_float, 3.0))
        @test @inferred(has_extra(nodedata, constkey_c_float))
        @test @inferred(get_extra(nodedata, constkey_c_float)) === 3.0
        @test @inferred(get_extra(nodedata, constkey_c_float, 4.0)) === 3.0

        # The default has a different type from the key (4.0 is Float and 4 is Int), thus the error
        @test_throws MethodError get_extra(nodedata, constkey_c_float, 4)

        constkey_d_int = NodeDataExtraKey{:d, Int64}()

        @test !@inferred(has_extra(nodedata, constkey_d_int))
        @inferred(set_extra!(nodedata, constkey_d_int, 4))
        @test @inferred(has_extra(nodedata, constkey_d_int))
        @test @inferred(get_extra(nodedata, constkey_d_int)) === 4
    end
end

@testitem "N1: the error of an undeclared key names the key, and a read with a default does not allocate" setup = [NodeDataSetup] begin
    import GraphPPL: NodeDataExtraKey, get_extra, set_extra!

    v, f, e = records()
    # The error names the key and the declaration function of the record kind
    @test_throws "`label`" set_extra!(v, :label, "x")
    @test_throws "variable_fields" set_extra!(v, :label, "x")
    @test_throws "`count`" get_extra(f, :count)
    @test_throws "factor_fields" get_extra(f, :count)
    @test_throws "`nothere`" set_extra!(e, NodeDataExtraKey{:nothere, Int}(), 1)
    @test_throws "edge_fields" get_extra(e, NodeDataExtraKey{:nothere, Int}())

    # `get_extra(data, key, default)` with a constant key does not allocate: undeclared and declared keys
    read_undeclared(x) = get_extra(x, :label, nothing)
    read_declared(x) = get_extra(x, :count, -1)
    read_typed(x) = get_extra(x, NodeDataExtraKey{:nothere, Int}(), 0)
    allocations(read::R, x) where {R} = @allocated read(x)
    for (read, record) in ((read_undeclared, v), (read_declared, v), (read_typed, e))
        read(record)
        allocations(read, record)
        @test allocations(read, record) == 0
    end
end

@testitem "N8: the records of a concrete schema are concrete, and the core fields have the declared types" setup = [NodeDataSetup] begin
    import GraphPPL: node_data_types, Context

    V, F, E = node_data_types(Tuple{PluginA, PluginB, NoFieldsPlugin})
    # The core fields and their declared types (node-data.md, "Core fields")
    declared = (
        (V, (name = Symbol, index = Any, kind = Symbol, link = Any, value = Any, context = Context)),
        (F, (functional_form = Any, context = Context)),
        (E, (name = Symbol, index = Any)),
    )
    for (T, core) in declared
        @test isconcretetype(T)
        @test fieldnames(T) == (keys(core)..., :extras)
        for (field, type) in pairs(core)
            @test fieldtype(T, field) === type
            @test isconcretetype(fieldtype(T, field)) || fieldtype(T, field) === type
        end
        X = fieldtype(T, :extras)
        @test isconcretetype(X)
        @test all(isconcretetype, fieldtypes(X))
    end
end

@testitem "is_extra_declared: true for a declared key, with or without a value" setup = [NodeDataSetup] begin
    import GraphPPL: NodeDataExtraKey, is_extra_declared, set_extra!, has_extra

    v, f, e = records()
    @test is_extra_declared(v, :count) && !has_extra(v, :count)
    set_extra!(v, :count, 1)
    @test is_extra_declared(v, :count)
    @test is_extra_declared(v, NodeDataExtraKey{:count, Int}())
    @test is_extra_declared(v, :maybe)                  # from the second plugin
    @test !is_extra_declared(v, :label)                 # declared for factors, not for variables
    @test is_extra_declared(f, :label)
    @test !is_extra_declared(f, :count)
    @test is_extra_declared(e, :weight)
    @test !is_extra_declared(e, NodeDataExtraKey{:nothere, Any}())
    @test (@inferred is_extra_declared(e, NodeDataExtraKey{:weight, Float64}())) === true
end
