.DEFAULT_GOAL = help

.PHONY: help scripts_init scripts_update format check-format lint bench doc_init docs test

help: ## Show this list
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "%-16s %s\n", $$1, $$2}'

# `scripts_init` installs the versions of `scripts/Manifest.toml`, so everyone uses the same Runic.
scripts_init:
	julia --startup-file=no --project=scripts/ -e 'using Pkg; Pkg.instantiate(); Pkg.precompile();'

scripts_update: ## Update the pinned version of Runic; run `make format` in the same commit
	julia --startup-file=no --project=scripts/ -e 'using Pkg; Pkg.update(); Pkg.precompile();'

format: scripts_init ## Format the code with Runic; this overwrites files
	julia --startup-file=no --project=scripts/ scripts/formatter.jl --overwrite

check-format: scripts_init ## Check the format, without changes to files
	julia --startup-file=no --project=scripts/ scripts/formatter.jl

lint: check-format ## Same as `make check-format`

bench: ## Run the benchmarks; `make bench branch=...` compares with a branch
	julia --startup-file=no --project=benchmark/ -e 'using Pkg; Pkg.develop(path = "."); Pkg.instantiate();'
	julia --startup-file=no --project=benchmark/ benchmark/run.jl $(branch)

doc_init:
	julia --startup-file=no --project=docs -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate();'

docs: doc_init ## Build the documentation
	julia --startup-file=no --project=docs/ docs/make.jl

test: ## Run the tests; `make test test_args="folder1:test1 folder2:test2"` runs a part, `RUN_AQUA=false` skips Aqua, `TEST_WORKERS=2` uses fewer processes
	julia --startup-file=no -e 'import Pkg; Pkg.activate("."); Pkg.test(test_args = split("$(test_args)") .|> string)'
