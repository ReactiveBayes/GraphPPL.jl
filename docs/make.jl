using Documenter, GraphPPL

DocMeta.setdocmeta!(GraphPPL, :DocTestSetup, :(using GraphPPL); recursive = true)

makedocs(
    modules  = [GraphPPL],
    clean    = true,
    sitename = "GraphPPL.jl",
    pages    = ["Home" => "index.md", "Getting Started" => "getting_started.md", "Syntax Guide" => "syntax_guide.md", "Nested Models" => "nested_models.md", "Visualization" => "visualization.md", "Errors in a model" => "model_errors.md", "Plugins" => ["Overview" => "plugins/overview.md", "Variational Inference & Constraints" => "plugins/constraint_specification.md", "Attaching metadata to nodes" => "plugins/meta_specification.md", "Tracking creation of nodes" => "plugins/created_by.md", "Setting tag of nodes" => "plugins/node_tag.md", "Setting ID of nodes" => "plugins/node_id.md"], "Migration Guide (from v4 to v5)" => "migration_4_to_5.md", "Migration Guide (from v3 to v4)" => "migration_3_to_4.md", "Developers Guide" => "developers_guide.md", "Custom strategy" => "custom_strategy.md"],
    # Documenter replaces an interactive picture larger than `example_size_threshold` (8 KiB by default) with an image
    format   = Documenter.HTML(assets = ["assets/favicon.ico"], prettyurls = get(ENV, "CI", nothing) == "true", example_size_threshold = 200 * 1024, size_threshold_warn = 500 * 1024, size_threshold = 1000 * 1024),
    warnonly = false
)

if get(ENV, "CI", nothing) == "true"
    deploydocs(repo = "github.com/ReactiveBayes/GraphPPL.jl.git", devbranch = "main", forcepush = true, push_preview = true)
end
