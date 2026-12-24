@testitem "The picture shows the form constraints of the variables" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, visualize, mermaid
    struct Projection
        family::Any
    end
    @model function walk(y)
        τ ~ Gamma(1.0, 1.0)
        x[1] ~ Normal(0.0, 10.0)
        for t in 2:length(y)
            x[t] ~ Normal(x[t - 1], τ)
            y[t] ~ Normal(x[t], 1.0)
        end
    end
    text(view) = repr(MIME"text/plain"(), view)
    svg(view) = repr(MIME"image/svg+xml"(), view)
    notes(view, name) = [line for node in view.nodes if GraphPPL.title(node) == name for (_, line) in GraphPPL.short_notes(node)]

    plain = visualize(walk(); y = rand(5))
    @test all(node -> isempty(node.notes), plain.nodes)
    @test !occursin("data-tag", svg(plain)) && !occursin("tag", mermaid(plain))

    constraints = @constraints begin
        q(x) :: Projection(Normal)
        q(τ) :: Projection(Gamma) :: Dirac
        μ(τ) :: Projection(Gamma)
    end
    view = visualize(walk(); constraints, y = rand(5))
    @test notes(view, "x[t]") == ["q(x) :: Projection(Normal)"] == notes(view, "x[1]")
    @test isempty(notes(view, "x[t - 1]"))
    @test notes(view, "τ") == ["q(τ) :: Projection(Gamma) :: Dirac", "μ(τ) :: Projection(Gamma)"]
    for output in (text(view), svg(view), mermaid(view))
        @test occursin("q(x) :: Projection(Normal)", output) && occursin("μ(τ) :: Projection(Gamma)", output)
    end
    # The form constraints separate nothing
    @test isempty(view.clusters)
    @test occursin("form constraint", svg(view)) && occursin("form constraint", mermaid(view))

    # A form that only one step has
    constraints = @constraints begin
        q(x[3]) :: Projection(Normal)
    end
    view = visualize(walk(); constraints, y = rand(5))
    @test notes(view, "x[t]") == ["q(x) :: Projection(Normal) (1 of 4)"]
    @test isempty(notes(view, "x[1]"))
end

@testitem "add_note! puts a tag next to a node" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, visualize, add_note!, note_lines, layout, svg_node_size, svg_tag_size
    @model function coin(y)
        θ ~ Beta(1.0, 1.0)
        for i in eachindex(y)
            y[i] ~ Bernoulli(θ)
        end
    end
    view = visualize(coin(); y = rand(Bool, 6))
    node = view.nodes[GraphPPL.node_index(view, :θ)]
    @test add_note!(view, :θ, "a < b"; name = "prior", detail = "the complete text") === view
    @test note_lines(node) == ["a < b"]
    # The tag is next to the node, and the size of the node is the same
    θ, plan = GraphPPL.node_index(view, :θ), layout(view, svg_node_size, svg_tag_size)
    (tx, ty, width, height) = plan.tags[θ]
    @test (width, height) == svg_tag_size(node) && ty == plan.y[θ]
    @test tx - width / 2 > plan.x[θ] + plan.sizes[θ][1] / 2
    @test plan.sizes[θ] == layout(visualize(coin(); y = rand(Bool, 6)), svg_node_size).sizes[θ]
    @test count(tag -> tag[3] > 0, plan.tags) == 1
    text, svg = repr(MIME"text/plain"(), view), repr(MIME"image/svg+xml"(), view)
    @test occursin("a < b", text)
    @test occursin("a &lt; b", svg) && occursin("prior: the complete text", svg)

    # The name of a note of a factor is in the text of the terminal
    factor = findfirst(node -> node.kind === :factor && node.count == 6, view.nodes)
    add_note!(view, factor, "Exact()"; name = "algorithm")
    @test note_lines(view.nodes[factor]) == ["Exact()"]
    @test occursin("      algorithm: Exact()", repr(MIME"text/plain"(), view))

    # The same note again changes nothing
    add_note!(view, factor, "Exact()"; name = "algorithm")
    @test note_lines(view.nodes[factor]) == ["Exact()"]

    # Different details with the same short text are one line
    @model function steps(n)
        for i in 1:n
            z[i] ~ Normal(0.0, 1.0)
        end
    end
    model = GraphPPL.create_model(GraphPPL.with_statements(steps(n = 6)))
    tables, labels = GraphPPL.model_view(model), collect(GraphPPL.get_variables(model))
    z = [v for v in labels if GraphPPL.is_random(GraphPPL.get_variable_data(model, v))]
    foreach(k -> add_note!(tables, z[k], "Table(…)"; name = "algorithm", detail = "Table($k)"), 1:2)
    @test note_lines(tables.nodes[GraphPPL.view_node(tables, z[1])]) == ["Table(…) (2 of 6)"]
    @test occursin("Table(2)", repr(MIME"image/svg+xml"(), tables))
    @test count("Table(…)", repr(MIME"text/plain"(), tables)) == 1

    # Many different notes stay short
    foreach(k -> add_note!(view, :θ, "note $k"), 1:5)
    @test note_lines(node) == ["a < b", "note 1", "… 4 more"]
    @test_throws ArgumentError add_note!(view, :w, "text")
end

@testitem "note_text is a short text without type parameters" begin
    import GraphPPL: note_text, note_detail
    struct Method{T, F}
        value::T
        f::F
    end
    module Inner
        struct Rule end
    end
    @test note_text(Method(1.0, sin)) == "Method(1.0, sin)"
    @test note_text(Method(Method(1, 2), Inner.Rule())) == "Method(Method(1, 2), Rule())"
    @test note_text(Method(1, x -> x)) == "Method(1, f)"
    @test note_text(Method("a long text " ^ 10, 1)) == "Method(…)"
    @test length(note_detail(Method(rand(1000, 1000), 1))) <= 400
    @test note_text((Inner.Rule(), Method(1, 2))) == "Rule() :: Method(1, 2)"
end

@testitem "A tag does not overlap a node, an arrow, or another tag" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, visualize, add_note!, add_link!, layout, svg_node_size, svg_tag_size, svg_links, edge_samples
    @model function walk(y, a)
        τ ~ Gamma(a, 1.0)
        x[1] ~ Normal(0.0, 10.0)
        y[1] ~ Normal(x[1], 1.0)
        for t in 2:length(y)
            x[t] ~ Normal(x[t - 1], τ)
            y[t] ~ Normal(x[t], 1.0)
        end
    end
    @model function tree(y)
        a ~ Normal(0.0, 1.0)
        b ~ Normal(a, 1.0)
        c ~ Normal(a, b)
        for i in 1:3
            m[i] ~ Normal(b, 1.0)
            y[i] ~ Normal(m[i], c)
        end
        d ~ Normal(a, 1.0)
        e ~ Normal(d, c)
    end
    @model function pair(y)
        u[1] ~ Normal(0.0, 1.0)
        v[1] ~ Normal(0.0, 1.0)
        for t in 2:length(y)
            u[t] ~ Normal(u[t - 1], 1.0)
            v[t] ~ Normal(v[t - 1], u[t])
            y[t] ~ Normal(v[t], 1.0)
        end
    end
    overlap(a, b) = a[1] < b[3] && b[1] < a[3] && a[2] < b[4] && b[2] < a[4] # left, top, right, bottom
    around((x, y, w, h)) = (x - w / 2, y - h / 2, x + w / 2, y + h / 2)
    # Arrows go through the layers with a tag, on both sides
    @model function agent(y, T)
        a ~ Normal(0.0, 1.0)
        b ~ Normal(0.0, 1.0)
        c ~ Normal(a, 1.0)
        y ~ Normal(c, b)
        x[1] ~ Normal(c, 1.0)
        for t in 2:T
            u[t] ~ Normal(y, 1.0)
            x[t] ~ Normal(x[t - 1], u[t])
            x[t] ~ Normal(y, 1.0)
            x[t] ~ Normal(b, 1.0)
            o[t] ~ Normal(x[t], b)
        end
    end
    makers = (() -> visualize(agent(T = 4); y = 1.0), () -> visualize(walk(); y = rand(6), a = 1.0), () -> visualize(tree(); y = rand(3)), () -> visualize(pair(); y = rand(5)), () -> visualize(walk(); constraints = MeanField(), y = rand(6), a = 1.0))
    for make in makers, text in ("Short()", "A longer text for a tag, 40 characters")
        view = make()
        for (i, node) in enumerate(view.nodes)
            node.kind in (:factor, :random) && add_note!(view, i, text; name = "algorithm")
            isodd(i) && node.kind === :random && add_note!(view, i, "another text")
            startswith(text, "A") && node.kind === :factor && foreach(k -> add_note!(view, i, "line $k"), 1:2) # a tag that is higher than its node
        end
        plan = layout(view, svg_node_size, svg_tag_size)
        nodes = [around((plan.x[i], plan.y[i], plan.sizes[i]...)) for i in eachindex(plan.x)]
        tags = [i => around(tag) for (i, tag) in enumerate(plan.tags) if tag[3] > 0]
        @test length(tags) == count(node -> !isempty(node.notes), view.nodes)
        @test !any(overlap(last(tag), node) for tag in tags for node in nodes)
        @test !any(overlap(last(p), last(q)) for p in tags for q in tags if first(p) < first(q))
        inside((x, y), (l, t, r, b)) = l < x < r && t < y < b
        @test [first(tag) for tag in tags if any(point -> inside(point, last(tag)), Iterators.flatten(edge_samples(e) for e in plan.edges))] == Int[]
    end

    # A link from a node with a tag goes under the tag
    view = visualize(walk(); y = rand(6), a = 1.0)
    add_note!(view, :τ, "Text()"; name = "form constraint")
    add_link!(view, :τ, :a, "mean(q(τ))")
    plan = layout(view, svg_node_size, svg_tag_size)
    τ = GraphPPL.node_index(view, :τ)
    link = only(svg_links(view, plan, -300.0, 600.0))
    link.side == 1 && @test parse(Float64, match(r"V([0-9.-]+)Q", link.path)[1]) > plan.y[τ] + plan.tags[τ][4] / 2
    @test repr(MIME"image/svg+xml"(), view) isa String
end
