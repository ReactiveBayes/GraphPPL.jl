# main: test/graph_engine_tests.jl, with the reads of decision 0013.

@testitem "is_constant" setup = [TestUtils] begin
    import GraphPPL: create_model, is_constant, get_variables, get_name, get_variable_data, get_factor_data

    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(model_fn())
        for label in get_variables(model)
            props = get_variable_data(model, label)
            if occursin("constvar", string(get_name(props)))
                @test is_constant(props)
            else
                @test !is_constant(props)
            end
        end
    end
end

@testitem "is_data" setup = [TestUtils] begin
    import GraphPPL: is_data, create_model, get_context, get_or_create!, get_variables, VariableNodeCreationOptions, FactorNodeCreationOptions, get_variable_data, get_factor_data

    m = TestUtils.create_test_model()
    ctx = get_context(m)
    xref = get_or_create!(m, ctx, VariableNodeCreationOptions(kind = :data), :x, nothing)
    @test is_data(get_variable_data(m, xref))

    # Since the models here are without top arguments they cannot create `data` labels
    for model_fn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(model_fn())
        for label in get_variables(model)
            @test !is_data(get_variable_data(model, label))
        end
    end
end

@testitem "Predefined kinds of variable nodes" setup = [TestUtils] begin
    import GraphPPL: VariableKindRandom, VariableKindData, VariableKindConstant
    import GraphPPL: get_context, get_or_create!, VariableNodeCreationOptions, FactorNodeCreationOptions, get_variable_data, get_factor_data

    model = TestUtils.create_test_model()
    context = get_context(model)
    xref = get_or_create!(model, context, VariableNodeCreationOptions(kind = VariableKindRandom), :x, nothing)
    y = get_or_create!(model, context, VariableNodeCreationOptions(kind = VariableKindData), :y, nothing)
    zref = get_or_create!(model, context, VariableNodeCreationOptions(kind = VariableKindConstant), :z, nothing)

    import GraphPPL: is_random, is_data, is_constant, is_kind

    xprops = get_variable_data(model, xref)
    yprops = get_variable_data(model, y)
    zprops = get_variable_data(model, zref)

    @test is_random(xprops) && is_kind(xprops, VariableKindRandom)
    @test is_data(yprops) && is_kind(yprops, VariableKindData)
    @test is_constant(zprops) && is_kind(zprops, VariableKindConstant)
end
@testitem "The kind of a variable must be :random, :data, :constant, or :unknown" setup = [TestUtils] begin
    import GraphPPL: get_context, new_variable_data, get_kind, get_name, new_factor_data

    model = TestUtils.create_test_model()
    ctx = get_context(model)
    for kind in (:random, :data, :constant, :unknown)
        @test get_kind(new_variable_data(model, ctx; name = :x, kind = kind)) === kind
    end
    @test_throws ArgumentError new_variable_data(model, ctx; name = :x, kind = :observed)
    @test_throws "`:observed`" new_variable_data(model, ctx; name = :x, kind = :observed)

    # The name of a factor node is a String
    @test get_name(new_factor_data(model, ctx, sum)) == "sum"
end
