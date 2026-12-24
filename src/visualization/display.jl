# How a `Model` shows itself: an interactive picture where HTML can be shown (Pluto, Jupyter, Documenter), a plain SVG picture
# in other places that show images, and text in the terminal.

"""
    display_enabled()

Whether a [`Model`](@ref) shows a picture in a notebook. Set the environment variable `GRAPHPPL_DISPLAY_MODEL` to `false` to show only text.
"""
display_enabled() = lowercase(get(ENV, "GRAPHPPL_DISPLAY_MODEL", "true")) != "false"

# Limits of the automatic picture. `model_view(model)` has no limit.
const MAX_DISPLAY_EDGES = 1_000_000
const MAX_DISPLAY_GROUPS = 80

const PictureMIME = Union{MIME"image/svg+xml", MIME"text/html"}

Base.showable(::PictureMIME, model::Model) = display_enabled() && num_edges(model) <= MAX_DISPLAY_EDGES && length(model_view(model).nodes) <= MAX_DISPLAY_GROUPS
# Two methods and not one for `PictureMIME`, because of the ambiguity with `show(::IO, ::MIME, x)` methods of other packages
Base.show(io::IO, mime::MIME"image/svg+xml", model::Model) = show(io, mime, model_view(model))
Base.show(io::IO, mime::MIME"text/html", model::Model) = show(io, mime, model_view(model))

function Base.show(io::IO, mime::MIME"text/plain", model::Model)
    print(io, model)
    (get(io, :compact, false) || num_edges(model) > MAX_DISPLAY_EDGES) && return nothing
    view = model_view(model)
    println(io, ":")
    return length(view.nodes) <= MAX_DISPLAY_GROUPS ? show(io, mime, view) : println(io, "  ", length(view.nodes), " groups of nodes, use `GraphPPL.model_view(model)`")
end
