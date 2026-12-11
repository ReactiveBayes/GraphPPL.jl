module GraphPPLJLD2Ext

using GraphPPL, JLD2

import GraphPPL: Model
import GraphPPL.Graphs: savegraph, loadgraph

# Save and load a complete model with JLD2, as in 4.9 (decision 0008).
savegraph(file::AbstractString, model::Model) = JLD2.save(file, "__model__", model)
loadgraph(file::AbstractString, ::Type{Model}) = JLD2.load(file, "__model__")

end
