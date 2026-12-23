@testitem "StatementInfo: the macro records the statement, the line, and the loops" begin
    using Distributions
    import GraphPPL: @model, create_model, with_plugins, PluginsCollection, NodeStatementPlugin, NodeCreatedByPlugin, get_factors, get_factor_data, get_extra

    @model function statement_model(n)
        x[1] ~ Normal(0, 1)
        for i in 2:n
            for j in 1:1
                x[i] ~ Normal(x[i - 1] + 1, 1) where {created = true}
            end
        end
    end

    model = create_model(with_plugins(statement_model(n = 3), PluginsCollection(NodeStatementPlugin(), NodeCreatedByPlugin())))
    data = [get_factor_data(model, f) for f in get_factors(model)]
    statements = [get_extra(d, :statement) for d in data]
    @test statements[1].id == 1 && isempty(statements[1].loops)
    # The node `+` of the nested call and the node `Normal` have the same statement, in each iteration
    @test length(statements) == 5
    @test allequal(statements[2:end])
    @test statements[2].loops == ["i in 2:n", "j in 1:1"]
    @test statements[2].line == statements[1].line + 3
    @test statements[2].model === :statement_model
    # The option is not part of the code that the user sees
    @test repr(get_extra(data[1], :created_by)) == "x[1] ~ Normal(0, 1)"
    @test !any(d -> occursin("statement", repr(get_extra(d, :created_by))), data)
end

@testitem "model_view puts repeated nodes together" begin
    using Distributions
    import GraphPPL: @model, create_model, with_plugins, PluginsCollection, NodeStatementPlugin, model_view, mermaid, title, caption, subtitle

    @model function noisy(y, x)
        s ~ Gamma(1.0, 1.0)
        y ~ Normal(x, s)
    end
    @model function view_chain(n)
        x[1] ~ Normal(0.0, 1.0)
        for i in 2:n
            x[i] ~ Normal(x[i - 1], 2.0)
        end
        for i in 1:n
            y[i] ~ noisy(x = x[i])
        end
    end

    view_of(n) = model_view(create_model(with_plugins(view_chain(n = n), PluginsCollection(NodeStatementPlugin()))))
    view = view_of(10)
    # The first step, the step of the loop, and the variable of the earlier step are different nodes
    @test issetequal(filter(!=("Normal"), map(title, view.nodes)), ["x[1]", "x[i]", "x[i - 1]", "Gamma", "s", "y[i]"])
    chain = only(filter(n -> occursin("x[i - 1]", n.code), view.nodes))
    @test chain.count == 9
    @test caption(chain) == "× 9  for i in 2:n"
    @test subtitle(chain) == "σ = 2.0"
    @test subtitle(only(filter(n -> n.label == "x[i]", view.nodes))) == "x[2:10]"
    @test only(filter(n -> n.label == "s", view.nodes)).submodel == "noisy"
    @test only(filter(n -> n.label == "Gamma", view.nodes)).loops == ["i in 1:n"]
    # The size of the view does not depend on the size of the model
    @test length(view_of(1000).nodes) == length(view.nodes)
    @test length(view_of(1000).edges) == length(view.edges)

    # Without the plugin the view still works, but it does not know the statements outside the submodels
    plain = model_view(create_model(view_chain(n = 10)))
    @test all(n -> isempty(n.code), plain.nodes)
    @test length(plain.nodes) <= length(view.nodes)

    text = mermaid(view)
    @test startswith(text, "flowchart TD")
    @test count("subgraph", text) == count(==("  end"), split(text, '\n')) == 2
    @test count("-.->", text) == 2 # from the first step, and from one step to the next
end

@testitem "model_view: time goes from the left to the right" begin
    using Distributions
    import GraphPPL: @model, create_model, with_plugins, PluginsCollection, NodeStatementPlugin, model_view, title, layout, time_rows, svg_node_size

    # The titles of the variables in the rows, and a check of the positions
    function rows_of(generator)
        view = model_view(create_model(with_plugins(generator, PluginsCollection(NodeStatementPlugin()))))
        plan = layout(view, svg_node_size)
        rows = time_rows(view)
        for row in rows
            @test allequal(plan.y[row])
            @test issorted(plan.x[row])
        end
        @test all(isfinite, plan.x) && all(isfinite, plan.y)
        for i in eachindex(view.nodes), j in 1:(i - 1) # no node is on another node
            dx, dy = abs(plan.x[i] - plan.x[j]), abs(plan.y[i] - plan.y[j])
            @test dx >= (plan.sizes[i][1] + plan.sizes[j][1]) / 2 || dy >= (plan.sizes[i][2] + plan.sizes[j][2]) / 2
        end
        return [[title(view.nodes[i]) for i in row if view.nodes[i].kind !== :factor] for row in rows]
    end

    @model function first_order(n)
        x[1] ~ Normal(0.0, 1.0)
        for t in 2:n
            x[t] ~ Normal(x[t - 1], 1.0)
        end
    end
    @test rows_of(first_order(n = 10)) == [["x[1]", "x[t - 1]", "x[t]"]]

    @model function shifted(n)
        x[1] ~ Normal(0.0, 1.0)
        for t in 1:n
            x[t + 1] ~ Normal(x[t], 1.0)
        end
    end
    @test rows_of(shifted(n = 10)) == [["x[1]", "x[t]", "x[t + 1]"]]

    @model function second_order(n)
        x[1] ~ Normal(0.0, 1.0)
        x[2] ~ Normal(x[1], 1.0)
        for t in 3:n
            x[t] ~ Normal(x[t - 1], x[t - 2])
        end
    end
    row = only(rows_of(second_order(n = 10)))
    @test issetequal(row, ["x[1]", "x[2]", "x[t - 2]", "x[t - 1]", "x[t]"])
    @test last(row) == "x[t]"

    # The two calls of `*` in one statement are different nodes
    @model function autoregressive(n)
        x[1] ~ Normal(0.0, 1.0)
        x[2] ~ Normal(x[1], 1.0)
        for t in 3:n
            x[t] ~ Normal(0.5 * x[t - 1] + 0.3 * x[t - 2], 1.0)
        end
    end
    row = only(rows_of(autoregressive(n = 10)))
    @test issubset(["x[1]", "x[2]", "x[t - 2]", "x[t - 1]", "x[t]"], row)
    @test last(row) == "x[t]"
    view = model_view(create_model(with_plugins(autoregressive(n = 10), PluginsCollection(NodeStatementPlugin()))))
    @test [n.count for n in view.nodes if n.label == "*"] == [8, 8]

    # Two variables in one recursion: only `z[t - 1]` is of an earlier step
    @model function coupled(n)
        z[1] ~ Normal(0.0, 1.0)
        for t in 2:n
            x[t] ~ Normal(z[t - 1], 1.0)
            z[t] ~ Normal(x[t], 1.0)
        end
    end
    @test rows_of(coupled(n = 10)) == [["z[1]", "z[t - 1]", "x[t]", "z[t]"]]

    # A loop without a recursion has no row
    @model function independent(n)
        m ~ Normal(0.0, 1.0)
        for i in 1:n
            y[i] ~ Normal(m, 1.0)
        end
    end
    @test isempty(rows_of(independent(n = 10)))

    @model function nested(n)
        for i in 1:n
            x[i, 1] ~ Normal(0.0, 1.0)
            for t in 2:n
                x[i, t] ~ Normal(x[i, t - 1], 1.0)
            end
        end
    end
    @test only(rows_of(nested(n = 5)))[(end - 1):end] == ["x[i, t - 1]", "x[i, t]"]
end

@testitem "A model shows as SVG and as text" begin
    using Distributions
    import GraphPPL: @model, create_model

    @model function shown_model()
        x ~ Normal(0.0, 1.0)
        y ~ Normal(x, 1.0)
    end
    @model function empty_model() end

    svg = MIME"image/svg+xml"()
    model = create_model(shown_model())
    @test showable(svg, model)
    picture = repr(svg, model)
    @test startswith(picture, "<svg") && endswith(picture, "</svg>")
    @test !occursin("NaN", picture) && !occursin("Inf", picture)
    @test occursin("random", repr(MIME"text/plain"(), model))
    @test repr(model) == "Model(5 variables, 2 factors, 6 edges)"
    @test startswith(repr(svg, create_model(empty_model())), "<svg")

    # The interactive picture has the same SVG. Two pictures on one page have different ids.
    html = MIME"text/html"()
    @test showable(html, model)
    window = repr(html, model)
    data = match(r"<img [^>]*src=\"data:image/svg\+xml;base64,([^\"]*)\">", window)
    @test String(GraphPPL.Base64.base64decode(data[1])) == picture
    # Without scripts, only the image is left: no text and no buttons
    rest = replace(window, r"<style>.*?</style>"s => "", r"<script>.*?</script>"s => "", r"<[^>]*>" => "")
    @test isempty(strip(rest))
    @test !occursin("\"ID\"", window)
    @test match(r"id=\"(gppl-view[^\"]*)", window)[1] != match(r"id=\"(gppl-view[^\"]*)", repr(html, model))[1]

    withenv("GRAPHPPL_DISPLAY_MODEL" => "false") do
        @test !showable(svg, model)
        @test !showable(html, model)
    end
end

@testitem "Pictures of the models of the test suite" setup = [TestUtils] begin
    import GraphPPL: create_model

    for modelfn in TestUtils.ModelsInTheZooWithoutArguments
        model = create_model(modelfn())
        picture = repr(MIME"image/svg+xml"(), GraphPPL.model_view(model))
        @test endswith(picture, "</svg>") && !occursin("NaN", picture)
        @test repr(MIME"text/plain"(), model) isa String
    end
end

@testitem "model_view: a function of data has an edge from the data, and a generator needs no plugin" begin
    import GraphPPL: @model, model_view, title, with_statements, with_plugins, PluginsCollection, NodeStatementPlugin

    using Distributions

    @model function scaled(y, z, w)
        for i in eachindex(y)
            y[i] ~ Normal(2 * z + w, 1.0)
        end
    end

    view = model_view(scaled(); y = rand(5), z = 1.0, w = 2.0)
    named(name) = findfirst(node -> title(node) == name, view.nodes)
    @test named("2 * z") !== nothing
    @test any(e -> e.from == named("z") && e.to == named("2 * z"), view.edges)
    @test any(e -> e.from == named("2 * z") && e.to == named("… + w"), view.edges)
    @test any(e -> e.from == named("w") && e.to == named("… + w"), view.edges)
    @test view.nodes[named("Normal")].count == 5
    @test only(view.nodes[named("Normal")].loops) == "i in eachindex(y)"
    # Each node with data has a connection
    @test all(i -> any(e -> e.from == i || e.to == i, view.edges), eachindex(view.nodes))

    generator = with_plugins(scaled(), PluginsCollection(NodeStatementPlugin()))
    @test with_statements(generator) === generator
    @test length(model_view(generator; y = rand(5), z = 1.0, w = 2.0).nodes) == length(view.nodes)
end

@testitem "add_link! and add_mark! show in all formats and do not change the graph" begin
    import GraphPPL: @model, visualize, model_view, add_link!, add_mark!, view_node, create_model, get_context, get_variable, mermaid, title

    using Distributions

    @model function streaming(y, a, b)
        θ ~ Beta(a, b)
        y ~ Bernoulli(θ)
    end
    view = visualize(streaming(); y = 1, a = 1.0, b = 1.0)
    plain = repr(MIME"image/svg+xml"(), view)
    edges = length(view.edges)
    @test add_link!(view, :θ, :a, "params(q(θ))") === view
    add_link!(view, :θ, :b, "params(q(θ))")
    add_link!(view, :θ, :b, "params(q(θ))") # the same link once
    @test add_mark!(view, :θ, "a <text>"; severity = :warning) === view
    @test length(view.links) == 2 && length(view.marks) == 1 && length(view.edges) == edges

    svg = repr(MIME"image/svg+xml"(), view)
    @test count("url(#gppl-link)", svg) == 2
    @test count("params(q(θ))", svg) == 1 # two links from one node with one text
    @test occursin("a &lt;text&gt;", svg) && !occursin("a <text>", svg)
    @test !occursin("url(#gppl-link)", plain)
    @test !occursin("<text>", repr(MIME"text/html"(), view))
    @test count("-.->|\"params(q(θ))\"|", mermaid(view)) == 2
    @test occursin("stroke-width:3px", mermaid(view))
    text = repr(MIME"text/plain"(), view)
    @test occursin("θ ⇢ a   params(q(θ))", text) && occursin("warning: θ   a <text>", text)

    @test_throws "no variable `w`" add_link!(view, :w, :a, "")
    @test_throws "the severity of a mark" add_mark!(view, :θ, ""; severity = :fatal)
    @test_throws BoundsError add_mark!(view, 1000, "")

    # Labels of a model: each variable and factor has its node, a constant has none
    @model function chain()
        x[1] ~ Normal(0.0, 1.0)
        for t in 2:10
            x[t] ~ Normal(x[t - 1], 1.0)
        end
    end
    model = create_model(chain())
    view = visualize(model)
    x = get_variable(get_context(model), :x)
    @test title(view.nodes[view_node(view, x[7])]) == "x[2:10]"
    for label in GraphPPL.get_factors(model)
        @test view.nodes[view_node(view, label)].kind === :factor
    end
    constant = first(l for l in GraphPPL.get_variables(model) if GraphPPL.is_constant(GraphPPL.get_variable_data(model, l)))
    @test view_node(view, constant) === nothing
    @test_throws "because it is a constant" add_mark!(view, constant, "")
end

@testitem "The picture has no empty space around the model" begin
    import GraphPPL: @model, model_view

    using Distributions

    @model function regression(inputs, outputs)
        a ~ Normal(0.0, 1.0)
        b ~ Normal(0.0, 100.0)
        s ~ InverseGamma(1.0, 1.0)
        for i in eachindex(outputs)
            outputs[i] ~ Normal(inputs[i] * b + a, s)
        end
    end
    @model function chain()
        x[1] ~ Normal(0.0, 1.0)
        for i in 2:5
            x[i] ~ Normal(x[i - 1], 1.0)
        end
    end
    number(text) = parse(Float64, text)
    for view in (model_view(regression(); inputs = ones(3), outputs = ones(3)), model_view(chain()))
        svg = repr(MIME"image/svg+xml"(), view)
        left, _, width, _ = number.(split(match(r"viewBox=\"([^\"]*)\"", svg)[1]))
        content = svg[last(findfirst("</defs>", svg)):end] # without the background
        rectangles = [(number(m[1]), number(m[2])) for m in eachmatch(r"<rect[^>]* x=\"([-\d.]+)\"[^>]* width=\"([-\d.]+)\"", content)]
        @test 0 <= minimum(first, rectangles) - left <= 60
        @test 0 <= left + width - maximum(sum, rectangles) <= 60
    end
end

@testitem "A statement with a different distribution object in each step is one node" begin
    import GraphPPL: @model, model_view

    using Distributions

    @model function with_priors(priors)
        for i in 1:length(priors)
            x[i] ~ priors[i]
        end
    end
    factors(view) = [node for node in view.nodes if node.kind === :factor]
    node = only(factors(model_view(with_priors(priors = [Normal(i, 1.0) for i in 1:20]))))
    @test node.count == 20 && node.label == "Normal"
    # The label is the type, not a part of the values
    @test only(factors(model_view(with_priors(priors = [Gamma(0.5, 1.0)])))).label == "Gamma"
    # Different types are different nodes
    @test length(factors(model_view(with_priors(priors = [Normal(0.0, 1.0), Gamma(1.0, 1.0)])))) == 2
end

@testitem "The parameters of a node are short, also for large arrays" begin
    import GraphPPL: @model, visualize, subtitle, value_text, mermaid
    import LinearAlgebra: Diagonal, I
    using Distributions

    @test value_text([0.0, 1.5]) == "[0.0, 1.5]"
    @test value_text([1, 2, 3]) == "[1, 2, 3]"
    @test value_text(rand(4)) == "4 vector"
    @test value_text(zeros(1000)) == "zeros(1000)"
    @test value_text([1.0 0.5; 0.5 2.0]) == "2×2 matrix"
    @test value_text(Matrix(1.0I, 1000, 1000)) == "1000×1000 identity matrix"
    @test value_text(Matrix(2.0I, 1000, 1000)) == "1000×1000 matrix"
    @test value_text(Diagonal(ones(1000))) == "1000×1000 diagonal matrix"
    @test value_text(rand(2, 2, 2)) == "2×2×2 array"
    @test value_text(Float64[]) == "[]"
    # The elements of these arrays are not numbers, or there are none that can be read
    @test value_text(Any[missing, 1, 2, 3]) == "4 vector"
    @test value_text(Matrix{Float64}[rand(2, 2)]) == "1 vector"

    @model function large(y, m, C)
        x ~ MvNormal(m, C)
        y ~ MvNormal(x, C)
    end
    C = rand(1000, 1000)
    view = visualize(large(m = rand(1000), C = C); y = rand(1000))
    @test "μ = 1000 vector, Σ = 1000×1000 matrix" in map(subtitle, view.nodes)
    @test occursin("\"save\"", repr(MIME"text/html"(), view)) # the button to download the picture
    for text in (repr(MIME"image/svg+xml"(), view), repr(MIME"text/html"(), view), repr(MIME"text/plain"(), view), mermaid(view))
        @test length(text) < 14_000
    end
end

@testitem "Each color of the picture has a color for the dark mode" begin
    import GraphPPL: HTML_VIEW_STYLE
    source = read(joinpath(pkgdir(GraphPPL), "src", "visualization", "svg.jl"), String)
    colors = unique(m.match for m in eachmatch(r"#[0-9a-f]{6}", source))
    # The colors of a mark are visible on both backgrounds
    for color in setdiff(colors, ["#cf222e", "#bf8700"])
        @test occursin("=\"$color\"]", HTML_VIEW_STYLE)
    end
end

@testitem "The parameter `I` and a long text are readable" begin
    import GraphPPL: value_text
    using LinearAlgebra
    @test value_text(I) == "I"
    @test value_text(2.0 * I) == "2.0 * I"
    @test value_text("a short text") == "a short text"
    @test value_text("a text that is too long") == "a text that is …"
    @test value_text(-1.5) == "-1.5"
end

@testitem "The texts of links do not overlap" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, visualize, add_link!, layout, svg_node_size, svg_links, svg_link_texts

    @model function streaming(y, m, v)
        x ~ Normal(m, v)
        z ~ Normal(x, 1.0)
        y ~ Normal(z, 1.0)
    end

    view = visualize(streaming(); y = 1.0, m = 0.0, v = 1.0)
    add_link!(view, :z, :m, "mean(q(z))")
    add_link!(view, :z, :v, "var(q(z))")
    add_link!(view, :x, :v, "std(q(x))")
    links = svg_links(view, layout(view, svg_node_size), 0.0, 300.0)
    heights = svg_link_texts(links)
    for side in (-1, 1)
        used = sort([h for (link, h) in zip(links, heights) if link.side == side])
        @test all(>=(15), diff(used))
    end
end

@testitem "The names of the inputs of a factor do not overlap" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, visualize, layout, svg_node_size

    mixture() = nothing
    GraphPPL.get_node_type(::GraphPPL.DefaultStrategy, ::typeof(mixture)) = GraphPPL.Atomic()
    GraphPPL.get_node_behaviour(::GraphPPL.DefaultStrategy, ::typeof(mixture)) = GraphPPL.Stochastic()
    GraphPPL.get_interfaces(::GraphPPL.DefaultStrategy, ::typeof(mixture), _) = GraphPPL.StaticInterfaces((:out, :switch, :first_input, :second_input))

    @model function names(y)
        a ~ Normal(0.0, 1.0)
        b ~ Normal(0.0, 1.0)
        c ~ Normal(0.0, 1.0)
        y ~ mixture(switch = a, first_input = b, second_input = c)
    end

    view = visualize(names(); y = 1.0)
    plan = layout(view, svg_node_size)
    target = only(i for (i, node) in enumerate(view.nodes) if node.label == "mixture")
    inputs = sort([(last(e.points)[1], textwidth(string(e.edge.interface))) for e in plan.edges if e.edge.to == target])
    @test length(inputs) == 3
    for ((x1, w1), (x2, w2)) in zip(inputs, inputs[2:end])
        @test x2 - x1 >= 6.0 * (w1 + w2) / 2
    end
    @test plan.sizes[target][1] >= last(inputs)[1] - first(inputs)[1]
end

@testitem "An input of another step has the reference of the code" begin
    using Distributions
    import GraphPPL: @model, model_view, title

    # The inputs of the variables on the left side of the statements, as the picture shows them
    function inputs(generator)
        view = model_view(generator)
        found = Set{Pair{String, String}}()
        for e in view.edges, o in view.edges
            view.nodes[e.to].kind === :factor && !e.earlier && o.from == e.to && view.nodes[o.to].kind !== :anonymous || continue
            view.nodes[e.from].kind === :anonymous || push!(found, title(view.nodes[e.from]) => title(view.nodes[o.to]))
        end
        return found
    end

    # The loop starts with another statement
    @model function condition(n)
        local x, z
        for t in 1:n
            if t == 1
                x[t] ~ Normal(0, 1)
            else
                x[t] ~ Normal(z[t - 1], 1)
            end
            z[t] ~ Normal(x[t], 1)
        end
    end
    @test ("z[t - 1]" => "x[t]") in inputs(condition(n = 6))
    # An observation of the previous step is not a recursion
    @model function delayed(n)
        x[1] ~ Normal(0, 1)
        for t in 2:n
            x[t] ~ Normal(x[t - 1], 1)
            w[t - 1] ~ Normal(x[t - 1], 1)
            y[t] ~ Normal(x[t - 1], 1)
        end
    end
    @test issubset(["x[t - 1]" => "x[t]", "x[t - 1]" => "y[t]"], inputs(delayed(n = 6)))
    @test !(("x[t]" => "y[t]") in inputs(delayed(n = 6)))
    @model function neighbors(n)
        local x
        for i in 1:n
            x[i] ~ Normal(0, 1)
        end
        for i in 1:(n - 1)
            y[i] ~ Normal(x[i], x[i + 1])
        end
    end
    @test inputs(neighbors(n = 6)) == Set(["x[i]" => "y[i]", "x[i + 1]" => "y[i]"])
    # A loop that goes back
    @model function reversed(n)
        local x
        for t in n:-1:1
            if t > n - 2
                x[t] ~ Normal(0, 1)
            else
                x[t] ~ Normal(x[t + 1], x[t + 2])
            end
        end
    end
    @test issubset(["x[t + 1]" => "x[t]", "x[t + 2]" => "x[t]"], inputs(reversed(n = 8)))
    # Two steps in one interface, and a loop with a larger step
    @model function same_interface(n)
        x[1] ~ Normal(0, 1)
        x[2] ~ Normal(0, 1)
        for t in 3:n
            x[t] ~ Normal(x[t - 1] + x[t - 2], 1)
        end
    end
    @test any(node -> title(node) == "x[t - 2]", model_view(same_interface(n = 8)).nodes)
    # Two dimensions
    @model function grid(n)
        local x
        for i in 1:n, j in 1:n
            if i == 1 || j == 1
                x[i, j] ~ Normal(0, 1)
            else
                x[i, j] ~ Normal(x[i - 1, j], x[i, j - 1])
            end
        end
    end
    @test issubset(["x[i - 1, j]" => "x[i, j]", "x[i, j - 1]" => "x[i, j]"], inputs(grid(n = 5)))
    # The previous variable in a Julia variable
    @model function previous(n)
        x[1] ~ Normal(0, 1)
        last = x[1]
        for t in 2:n
            x[t] ~ Normal(last, 1)
            last = x[t]
        end
    end
    @test ("x[t - 1]" => "x[t]") in inputs(previous(n = 6))
    # The elements of a mixture are not steps
    @model function mixture(n)
        local m
        for k in 1:3
            m[k] ~ Normal(0, 1)
        end
        for i in 1:n
            y[i] ~ Normal(m[1], m[2])
        end
    end
    @test all(edge -> !edge.earlier, model_view(mixture(n = 3)).edges)
end

@testitem "The headers of loops and the ranges of indices" begin
    using Distributions
    import GraphPPL: @model, model_view, loop_boxes, box_title, range_text

    titles(generator) = (view = model_view(generator); [box_title(view, box) for box in loop_boxes(view)])
    @model function loops(n)
        m ~ Normal(0, 1)
        for i in range(1, length = 3), j in 1:4
            a[i, j] ~ Normal(m, 1)
        end
        t = 1
        while t <= n
            b[t] ~ Normal(m, 1)
            t += 1
        end
        @inbounds for i in 1:5
            c[i] ~ Normal(m, 1)
        end
    end
    found = titles(loops(n = 2))
    @test "for i in range(1, length = 3), j in 1:4  × 12" in found
    @test "while t <= n  × 2" in found
    @test "for i in 1:5  × 5" in found

    @test range_text([1]) == "1" && range_text([3, 1, 2]) == "1:3" && range_text([1, 4]) == "1, 4"
    @test range_text([1, 4, 7, 10]) == "1:3:10" && range_text([1, 4, 9]) == "1, 4, 9" && range_text([1, 4, 9, 16, 25]) == "1, 4, …, 25"
end

@testitem "Text that XML does not allow, and deep submodels" begin
    using Distributions
    import GraphPPL: @model, model_view, svg_escape

    @test svg_escape("a\x01<b\xff") == "a�&lt;b�"

    @model function nested(out, in, depth)
        if depth == 0
            out ~ Normal(in, 1)
        else
            local z
            z ~ nested(in = in, depth = depth - 1)
            out ~ Normal(z, 1)
        end
    end
    @model function top(depth)
        a ~ Normal(0, 1)
        y ~ nested(in = a, depth = depth)
    end
    # The time does not include compilation for each depth
    model_view(top(depth = 3))
    model = GraphPPL.create_model(GraphPPL.with_statements(top(depth = 60)))
    @test (@elapsed model_view(model)) < 2
end
