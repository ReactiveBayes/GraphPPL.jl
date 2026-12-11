# Conformance test for the graph storage contract.
# Specification: architecture/05-building-blocks/graph-storage.md
# Each test set is named after the invariant (S1 ... S13) that it checks.
#
# Usage, in a test item:
#     include(joinpath(pkgdir(GraphPPL), "test", "storage", "graph_storage_conformance.jl"))
#     test_graph_storage_conformance(BipartiteStorage)

using Test
import GraphPPL:
    AbstractGraphStorage,
    VariableNodeLabel,
    FactorNodeLabel,
    create_storage,
    variable_data_type,
    factor_data_type,
    edge_data_type,
    add_variable!,
    add_factor!,
    add_edge!,
    has_edge,
    get_variable_data,
    get_factor_data,
    get_edge_data,
    get_variables,
    get_factors,
    variable_neighbors,
    factor_neighbors,
    num_variables,
    num_factors,
    num_edges,
    unassigned_value,
    node_number

# Opaque data types for the test. The storage must not read them.
# The data types are mutable, to check that the storage shares the data and does not copy it (S7).
mutable struct ConformanceVariableData
    id::Int
    note::String
end
mutable struct ConformanceFactorData
    id::Int
    note::String
end
ConformanceFactorData(id::Int) = ConformanceFactorData(id, "")
mutable struct ConformanceEdgeData
    interface::Symbol
    note::String
end
ConformanceEdgeData(interface::Symbol) = ConformanceEdgeData(interface, "")

function conformance_storage(S)
    return create_storage(S, ConformanceVariableData, ConformanceFactorData, ConformanceEdgeData)
end

function test_graph_storage_conformance(S)
    V, F, E = ConformanceVariableData, ConformanceFactorData, ConformanceEdgeData

    @testset "graph storage conformance: $(S)" begin
        @testset "S1: empty start" begin
            s = conformance_storage(S)
            @test s isa AbstractGraphStorage
            @test variable_data_type(s) === V
            @test factor_data_type(s) === F
            @test edge_data_type(s) === E
            @test num_variables(s) == 0
            @test num_factors(s) == 0
            @test num_edges(s) == 0
            @test isempty(collect(get_variables(s)))
            @test isempty(collect(get_factors(s)))
        end

        @testset "S2: stable and distinct labels" begin
            s = conformance_storage(S)
            vs = [add_variable!(s, V(i, "")) for i in 1:5]
            fs = [add_factor!(s, F(i)) for i in 1:5]
            @test all(v -> v isa VariableNodeLabel, vs)
            @test all(f -> f isa FactorNodeLabel, fs)
            @test allunique(vs)
            @test allunique(fs)
            # More nodes and edges do not change the meaning of the old labels
            for i in 6:20
                add_variable!(s, V(i, ""))
                add_factor!(s, F(i))
            end
            add_edge!(s, vs[1], fs[1], E(:out))
            @test [get_variable_data(s, v).id for v in vs] == 1:5
            @test [get_factor_data(s, f).id for f in fs] == 1:5
        end

        @testset "S3: creation order" begin
            s = conformance_storage(S)
            # Interleave the two kinds of nodes, so that a storage with one shared ID space is also tested
            vs = VariableNodeLabel[]
            fs = FactorNodeLabel[]
            for i in 1:10
                push!(vs, add_variable!(s, V(i, "")))
                isodd(i) && push!(fs, add_factor!(s, F(i)))
            end
            @test collect(get_variables(s)) == vs
            @test collect(get_factors(s)) == fs
            @test [get_variable_data(s, v).id for v in get_variables(s)] == 1:10
        end

        @testset "S4: edge order is the insertion order" begin
            s = conformance_storage(S)
            vs = [add_variable!(s, V(i, "")) for i in 1:6]
            f1 = add_factor!(s, F(1))
            f2 = add_factor!(s, F(2))
            f3 = add_factor!(s, F(3))
            # Connect the variables to `f1` in an order that is not the creation order
            order = [vs[5], vs[2], vs[6], vs[1]]
            for (k, v) in enumerate(order)
                @test add_edge!(s, v, f1, E(Symbol(:in, k)))
            end
            @test collect(variable_neighbors(s, f1)) == order
            @test [get_edge_data(s, v, f1).interface for v in variable_neighbors(s, f1)] == [:in1, :in2, :in3, :in4]
            # Connect one variable to the factors in an order that is not the creation order
            add_edge!(s, vs[3], f3, E(:out))
            add_edge!(s, vs[3], f1, E(:in5))
            add_edge!(s, vs[3], f2, E(:out))
            @test collect(factor_neighbors(s, vs[3])) == [f3, f1, f2]
        end

        @testset "S5: one edge for each pair" begin
            s = conformance_storage(S)
            v = add_variable!(s, V(1, ""))
            f = add_factor!(s, F(1))
            @test add_edge!(s, v, f, E(:out)) === true
            @test add_edge!(s, v, f, E(:in)) === false
            @test num_edges(s) == 1
            @test get_edge_data(s, v, f).interface === :out
            @test collect(variable_neighbors(s, f)) == [v]
            @test collect(factor_neighbors(s, v)) == [f]
        end

        @testset "S6: unknown labels" begin
            s = conformance_storage(S)
            v = add_variable!(s, V(1, ""))
            f = add_factor!(s, F(1))
            other = conformance_storage(S)
            for _ in 1:10
                add_variable!(other, V(0, ""))
                add_factor!(other, F(0))
            end
            unknown_v = last(collect(get_variables(other)))
            unknown_f = last(collect(get_factors(other)))
            @test_throws Exception add_edge!(s, unknown_v, f, E(:out))
            @test_throws Exception add_edge!(s, v, unknown_f, E(:out))
            # A label of the other kind: the number of a factor in a `VariableNodeLabel`, and the reverse (S13: one counter)
            wrong_v = VariableNodeLabel(node_number(f))
            wrong_f = FactorNodeLabel(node_number(v))
            @test_throws Exception add_edge!(s, wrong_v, f, E(:out))
            @test_throws Exception add_edge!(s, v, wrong_f, E(:out))
            @test num_edges(s) == 0
            @test isempty(collect(factor_neighbors(s, v)))
            @test isempty(collect(variable_neighbors(s, f)))
        end

        @testset "S7: shared data" begin
            s = conformance_storage(S)
            data = V(1, "before")
            v = add_variable!(s, data)
            @test get_variable_data(s, v) === data
            get_variable_data(s, v).note = "after"
            @test get_variable_data(s, v).note == "after"
            @test data.note == "after"

            fdata = F(1)
            f = add_factor!(s, fdata)
            @test get_factor_data(s, f) === fdata
            get_factor_data(s, f).note = "after"
            @test fdata.note == "after"

            edata = E(:out)
            add_edge!(s, v, f, edata)
            @test get_edge_data(s, v, f) === edata
            get_edge_data(s, v, f).note = "after"
            @test edata.note == "after"
        end

        @testset "S8: consistent counts" begin
            s = conformance_storage(S)
            vs = [add_variable!(s, V(i, "")) for i in 1:7]
            fs = [add_factor!(s, F(i)) for i in 1:4]
            added = 0
            for (i, v) in enumerate(vs), (j, f) in enumerate(fs)
                if (i + j) % 3 == 0
                    added += add_edge!(s, v, f, E(:x))
                    add_edge!(s, v, f, E(:x)) # a duplicate, which must not count
                end
            end
            @test num_variables(s) == length(collect(get_variables(s))) == 7
            @test num_factors(s) == length(collect(get_factors(s))) == 4
            @test num_edges(s) == added
            @test num_edges(s) == sum(f -> length(collect(variable_neighbors(s, f))), fs)
            @test num_edges(s) == sum(v -> length(collect(factor_neighbors(s, v))), vs)
        end

        @testset "S9: symmetry" begin
            s = conformance_storage(S)
            vs = [add_variable!(s, V(i, "")) for i in 1:5]
            fs = [add_factor!(s, F(i)) for i in 1:5]
            for (i, v) in enumerate(vs), (j, f) in enumerate(fs)
                isodd(i * j) && add_edge!(s, v, f, E(:x))
            end
            for v in vs, f in fs
                in_f = f in collect(factor_neighbors(s, v))
                in_v = v in collect(variable_neighbors(s, f))
                @test in_f == in_v == has_edge(s, v, f)
            end
        end

        @testset "S10: type stability" begin
            s = @inferred create_storage(S, V, F, E)
            @test (@inferred variable_data_type(s)) === V
            @test (@inferred factor_data_type(s)) === F
            @test (@inferred edge_data_type(s)) === E
            v = @inferred add_variable!(s, V(1, ""))
            f = @inferred add_factor!(s, F(1))
            @test (@inferred add_edge!(s, v, f, E(:out))) === true
            @test (@inferred has_edge(s, v, f)) === true
            @test (@inferred get_variable_data(s, v)) isa V
            @test (@inferred get_factor_data(s, f)) isa F
            @test (@inferred get_edge_data(s, v, f)) isa E
            @test (@inferred num_variables(s)) isa Int
            @test (@inferred num_factors(s)) isa Int
            @test (@inferred num_edges(s)) isa Int
            @test eltype(collect(@inferred(get_variables(s)))) === VariableNodeLabel
            @test eltype(collect(@inferred(get_factors(s)))) === FactorNodeLabel
            @test eltype(collect(@inferred(variable_neighbors(s, f)))) === VariableNodeLabel
            @test eltype(collect(@inferred(factor_neighbors(s, v)))) === FactorNodeLabel
        end

        @testset "S11: read-only results" begin
            s = conformance_storage(S)
            vs = [add_variable!(s, V(i, "")) for i in 1:3]
            fs = [add_factor!(s, F(i)) for i in 1:2]
            add_edge!(s, vs[1], fs[1], E(:a))
            add_edge!(s, vs[2], fs[1], E(:b))
            add_edge!(s, vs[1], fs[2], E(:c))
            # Try to change each result. The storage must not change (the call throws, or it changes a copy).
            attempts = (r -> empty!(r), r -> sort!(r; rev = true), r -> push!(r, first(r)), r -> resize!(r, 0))
            for attempt in attempts
                for read in (() -> get_variables(s), () -> get_factors(s), () -> variable_neighbors(s, fs[1]), () -> factor_neighbors(s, vs[1]))
                    try
                        attempt(read())
                    catch
                    end
                end
            end
            @test collect(get_variables(s)) == vs
            @test collect(get_factors(s)) == fs
            @test collect(variable_neighbors(s, fs[1])) == vs[1:2]
            @test collect(factor_neighbors(s, vs[1])) == fs
            @test num_variables(s) == 3 && num_factors(s) == 2 && num_edges(s) == 3
        end

        @testset "S13: one counter in the sequence of creation" begin
            s = conformance_storage(S)
            labels = Union{VariableNodeLabel, FactorNodeLabel}[]
            for i in 1:6
                push!(labels, isodd(i) ? add_variable!(s, V(i, "")) : add_factor!(s, F(i)))
                i % 3 == 0 && push!(labels, add_factor!(s, F(10 + i)))
            end
            numbers = map(node_number, labels)
            @test allunique(numbers)
            @test issorted(numbers; lt = <)
        end

        @testset "S12: labels from 1" begin
            s = conformance_storage(S)
            for i in 1:5
                @test add_variable!(s, V(i, "")) !== unassigned_value(VariableNodeLabel)
                @test add_factor!(s, F(i)) !== unassigned_value(FactorNodeLabel)
            end
        end
    end
end
