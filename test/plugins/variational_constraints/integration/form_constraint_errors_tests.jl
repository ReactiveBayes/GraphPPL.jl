@testitem "A form constraint that is not supported gives an error with an alternative" setup = [TestUtils] begin
    using Distributions
    import GraphPPL: @model, @constraints, visualize, short_notes, title, NotImplementedError

    struct Form end
    @model function chain(y)
        a ~ Normal(0.0, 1.0)
        for i in 1:4
            x[i] ~ Normal(a, 1.0)
            y[i] ~ Normal(x[i], 1.0)
        end
    end
    @model function matrix(y)
        for i in 1:2, j in 1:3
            x[i, j] ~ Normal(0.0, 1.0)
            y[i, j] ~ Normal(x[i, j], 1.0)
        end
    end
    draw(constraints) = visualize(chain(); constraints = constraints, y = rand(4))
    draw_matrix(constraints) = visualize(matrix(); constraints = constraints, y = rand(2, 3))
    notes(view, name) = [line for node in view.nodes if title(node) == name for (_, line) in short_notes(node)]
    function message(f, type)
        try
            f()
        catch err
            @test err isa type
            return sprint(showerror, err)
        end
        return "no error"
    end

    # A range of indices
    range = message(
        () -> draw(
            @constraints(
                begin
                    q(x[1:2])::Form()
                end
            )
        ), NotImplementedError
    )
    @test occursin("`q(x[1:2]) :: ...` uses a range of indices, which is not supported yet", range)
    @test occursin("`q(x) :: ...`", range) && occursin("`q(x[1]) :: ...`", range)
    @test occursin(
        "uses a range", message(
            () -> draw(
                @constraints(
                    begin
                        q(x[begin:end])::Form()
                    end
                )
            ), NotImplementedError
        )
    )
    @test occursin(
        "`μ(x[1:2]) :: ...` uses a range", message(
            () -> draw(
                @constraints(
                    begin
                        μ(x[1:2])::Form()
                    end
                )
            ), NotImplementedError
        )
    )
    @test occursin(
        "such as `q(x[2, 1]) :: ...`", message(
            () -> draw_matrix(
                @constraints(
                    begin
                        q(x[2, 1:2])::Form()
                    end
                )
            ), NotImplementedError
        )
    )

    # The alternatives of the error work
    @test notes(
        draw(
            @constraints(
                begin
                    q(x)::Form()
                end
            )
        ), "x[i]"
    ) == ["q(x) :: Form()"]
    @test notes(
        draw(
            @constraints(
                begin
                    q(x[1])::Form()
                    q(x[2])::Form()
                end
            )
        ), "x[i]"
    ) == ["q(x) :: Form() (2 of 4)"]
    @test length(
        notes(
            draw_matrix(
                @constraints(
                    begin
                        q(x[2, 1])::Form()
                    end
                )
            ), "x[i, j]"
        )
    ) == 1

    # More than one variable
    for text in (
            message(
                () -> draw(
                    @constraints(
                        begin
                            q(x, a)::Form()
                        end
                    )
                ), NotImplementedError
            ), message(
                () -> draw(
                    @constraints(
                        begin
                            μ(x, a)::Form()
                        end
                    )
                ), NotImplementedError
            ),
        )
        @test occursin("more than one variable, which is not supported yet", text)
        @test occursin("(x) :: ...`", text) && occursin("(a) :: ...`", text)
    end

    # A name that is not in the model
    unknown = message(
        () -> draw(
            @constraints(
                begin
                    q(aa)::Form()
                end
            )
        ), ArgumentError
    )
    @test occursin("`q(aa) :: ...` is for a variable that is not in the model", unknown) && occursin("Did you mean `a`", unknown)
end
