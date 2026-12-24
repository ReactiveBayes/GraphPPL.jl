@testitem "The picture shows the clusters of the constraints" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, visualize, view_areas, is_mixed
    @model function walk(y)
        τ ~ Gamma(1.0, 1.0)
        γ ~ Gamma(1.0, 1.0)
        x[1] ~ Normal(0.0, 10.0)
        y[1] ~ Normal(x[1], γ)
        for t in 2:length(y)
            x[t] ~ Normal(x[t - 1], τ)
            y[t] ~ Normal(x[t], γ)
        end
    end
    text(view) = repr(MIME"text/plain"(), view)
    svg(view) = repr(MIME"image/svg+xml"(), view)
    # The titles of the nodes of each area
    function areas(view)
        area, _ = view_areas(view)
        return Set(Set(GraphPPL.title(view.nodes[i]) for i in eachindex(area) if area[i] == a) for a in unique(area) if a != 0)
    end
    data = (y = rand(6),)

    # Without constraints, and if the constraints split nothing, the picture is the same as before
    plain = visualize(walk(); data...)
    @test isempty(plain.clusters) && !occursin("data-constraints", svg(plain))
    bethe = visualize(walk(); constraints = BetheFactorization(), data...)
    @test isempty(bethe.clusters) && svg(bethe) == svg(plain)

    structured = @constraints begin
        q(x, τ, γ) = q(x)q(τ)q(γ)
    end
    view = visualize(walk(); constraints = structured, data...)
    @test areas(view) == Set([Set(["x[1]", "x[t - 1]", "x[t]"]), Set(["τ"]), Set(["γ"])])
    @test occursin("{x[t], x[t - 1]} {τ}", text(view)) && occursin("{x[t]} {γ}", text(view))
    @test occursin("data-constraints=\"areas\"", svg(view)) && occursin("data-constraints=\"clusters\"", svg(view))
    @test isempty(view.marks)

    view = visualize(walk(); constraints = MeanField(), data...)
    @test areas(view) == Set([Set(["x[1]"]), Set(["x[t - 1]"]), Set(["x[t]"]), Set(["τ"]), Set(["γ"])])
    @test occursin("{x[t]} {x[t - 1]} {τ}", text(view))
    # The steps of `x` are apart, and have one color
    area, colors = view_areas(view)
    @test length(unique(colors)) == 3

    joint = @constraints begin
        q(x, τ, γ) = q(x, τ)q(γ)
    end
    view = visualize(walk(); constraints = joint, data...)
    @test areas(view) == Set([Set(["x[1]", "x[t - 1]", "x[t]", "τ"]), Set(["γ"])])
    @test occursin("{x[t], x[t - 1], τ}", text(view))
end

@testitem "Constraints that differ between the steps have no areas, and the text lists each case" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, visualize, view_areas, is_mixed
    @model function walk(y)
        τ ~ Gamma(1.0, 1.0)
        x[1] ~ Normal(0.0, 10.0)
        for t in 2:length(y)
            x[t] ~ Normal(x[t - 1], τ)
            y[t] ~ Normal(x[t], 1.0)
        end
    end
    halves = @constraints begin
        q(x, τ) = q(x[1:3])q(x[4:6])q(τ)
    end
    view = visualize(walk(); constraints = halves, y = rand(6))
    text = repr(MIME"text/plain"(), view)
    @test count(is_mixed, values(view.clusters)) == 1
    @test occursin("× 4 [2, 3, 5, 6]   {x[t], x[t - 1]} {τ}", text)
    @test occursin("× 1 [4]   {x[t]} {x[t - 1]} {τ}", text)
    @test occursin("does not support this yet", last(only(view.marks)).text)
    # `x` has no area, and `τ` is apart in each step, so it keeps its area
    area, _ = view_areas(view)
    @test [GraphPPL.title(view.nodes[i]) for i in eachindex(area) if area[i] != 0] == ["τ"]
end

@testitem "Another input in the first step is not another constraint" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, visualize, view_areas, is_mixed
    @model function walk(y)
        τ ~ Gamma(1.0, 1.0)
        x0 ~ Normal(0.0, 10.0)
        previous = x0
        for t in eachindex(y)
            x[t] ~ Normal(previous, τ)
            y[t] ~ Normal(x[t], 1.0)
            previous = x[t]
        end
    end
    structured = @constraints begin
        q(x0, x, τ) = q(x0, x)q(τ)
    end
    for (constraints, expected, n) in ((structured, "{x[t], x[t - 1] or x0} {τ}", 2), (MeanField(), "{x[t]} {x[t - 1] or x0} {τ}", 4))
        view = visualize(walk(); constraints, y = rand(5))
        @test !any(is_mixed, values(view.clusters)) && isempty(view.marks)
        @test occursin(expected, repr(MIME"text/plain"(), view))
        @test length(last(view_areas(view))) == n
    end

    # The first state can be apart from the others. The picture has different nodes for `x0` and `x[t - 1]`, so it can show this.
    first_apart = @constraints begin
        q(x0, x, τ) = q(x0)q(x)q(τ)
    end
    view = visualize(walk(); constraints = first_apart, y = rand(5))
    @test !any(is_mixed, values(view.clusters)) && isempty(view.marks)
    @test occursin("{x[t], x[t - 1]} {τ} {x0}", repr(MIME"text/plain"(), view))
    area, colors = view_areas(view)
    of(name) = area[findfirst(node -> GraphPPL.title(node) == name, view.nodes)]
    @test of("x[t]") == of("x[t - 1]") != of("x0") && length(colors) == 3

    # The first input can also be data
    @model function known_start(y, start)
        τ ~ Gamma(1.0, 1.0)
        previous = start
        for t in eachindex(y)
            x[t] ~ Normal(previous, τ)
            y[t] ~ Normal(x[t], 1.0)
            previous = x[t]
        end
    end
    view = visualize(known_start(); constraints = MeanField(), y = rand(5), start = 1.0)
    @test !any(is_mixed, values(view.clusters)) && isempty(view.marks)
end

@testitem "The areas agree with the clusters of each factor of the model" setup = [TestUtils] begin
    import GraphPPL: VariationalConstraintsFactorizationIndicesKey as Key, get_factors, get_factor_data, get_extra, variable_neighbors, get_variable_data, is_random, view_node, view_areas, is_mixed
    # Brute force: two variables of one cluster are in one area, for all test models with the mean-field and the default constraints
    for modelfn in TestUtils.ModelsInTheZooWithoutArguments, constraints in (MeanField(), GraphPPL.NoConstraints())
        plugins = GraphPPL.PluginsCollection(GraphPPL.VariationalConstraintsPlugin(constraints))
        model = GraphPPL.create_model(GraphPPL.with_statements(GraphPPL.with_plugins(modelfn(), plugins)))
        view = GraphPPL.model_view(model)
        @test !isempty(repr(MIME"image/svg+xml"(), view)) && !isempty(repr(MIME"text/plain"(), view))
        area, _ = view_areas(view)
        for factor in get_factors(model)
            g = view_node(view, factor)
            haskey(view.clusters, g) && !is_mixed(view.clusters[g]) || continue
            neighbors = variable_neighbors(model, factor)
            for cluster in get_extra(get_factor_data(model, factor), Key)
                random = [v for v in neighbors[cluster] if is_random(get_variable_data(model, v))]
                @test length(unique(area[view_node(view, v)] for v in random)) <= 1
            end
        end
    end
end
