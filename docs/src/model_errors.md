# [Errors in a model](@id model-errors)

If a model cannot be created, `GraphPPL` looks for the statement that caused the error, and throws a [`GraphPPL.ModelError`](@ref) that says what is wrong and what to try. The original error is in the field `cause`. An error that `GraphPPL` does not recognize stays as it is.

The examples below use this function to show the message:

```@example model-errors
using GraphPPL, Distributions
import GraphPPL: @model

function show_error(generator)
    try
        GraphPPL.create_model(generator)
    catch error
        showerror(stdout, error)
    end
end
nothing # hide
```

## Ordinary Julia code with a random variable

A random variable has no value while the model is created, so ordinary Julia code cannot use it:

```@example model-errors
@model function shifted()
    μ ~ Normal(0.0, 1.0)
    z = μ + 1
    x ~ Normal(z, 1.0)
end

show_error(shifted())
```

With `:=` the sum becomes a part of the model:

```@example model-errors
@model function shifted()
    μ ~ Normal(0.0, 1.0)
    z := μ + 1
    x ~ Normal(z, 1.0)
end

GraphPPL.model_view(shifted())
```

A condition such as `if μ > 0` has the same cause. Use only data and constants in a condition:

```@example model-errors
@model function conditional()
    μ ~ Normal(0.0, 1.0)
    if μ > 0
        x ~ Normal(μ, 1.0)
    end
end

show_error(conditional())
```

## An element that does not exist

```@example model-errors
@model function walk()
    for t in 1:3
        x[t] ~ Normal(x[t - 1], 1.0)
    end
end

show_error(walk())
```

The first element needs its own statement:

```@example model-errors
@model function walk()
    x[1] ~ Normal(0.0, 1.0)
    for t in 2:3
        x[t] ~ Normal(x[t - 1], 1.0)
    end
end

GraphPPL.model_view(walk())
```

## A variable from a loop

The body of a loop has its own scope in Julia, so a variable that is created in the loop does not exist after it:

```@example model-errors
@model function average()
    for i in 1:2
        m[i] ~ Normal(0.0, 1.0)
    end
    x ~ Normal(m[1] + m[2], 1.0)
end

show_error(average())
```

With `local` the variable belongs to the complete model:

```@example model-errors
@model function average()
    local m
    for i in 1:2
        m[i] ~ Normal(0.0, 1.0)
    end
    x ~ Normal(m[1] + m[2], 1.0)
end

GraphPPL.model_view(average())
```

## A misspelled name

The message gives the most similar name, from the variables of the model or from the names that Julia knows:

```@example model-errors
@model function measurement(y, sigma)
    temperature ~ Normal(0.0, 1.0)
    y ~ Normal(temprature, sigma)
end

show_error(measurement(y = 1.0, sigma = 1.0))
```

The same applies to the arguments of the model:

```@example model-errors
show_error(measurement(x = 1.0, sigma = 1.0))
```

A constraint with a name that is not in the model gives a warning, also with the most similar name.

## Reference

```@docs
GraphPPL.ModelError
```
