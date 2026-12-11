"""
    VariableNodeLabel(label::Int)

The label of a variable node. The graph storage gives it (`architecture/05-building-blocks/graph-storage.md`).
"""
struct VariableNodeLabel
    label::Int
end

"""
    FactorNodeLabel(label::Int)

The label of a factor node. The graph storage gives it (`architecture/05-building-blocks/graph-storage.md`).
"""
struct FactorNodeLabel
    label::Int
end

# A label is a scalar in broadcast and iteration, as the 4.9 `NodeLabel`.
for L in (:VariableNodeLabel, :FactorNodeLabel)
    @eval begin
        Base.length(::$L) = 1
        Base.size(::$L) = ()
        Base.broadcastable(label::$L) = Ref(label)
        Base.iterate(label::$L) = (label, nothing)
        Base.iterate(::$L, ::Any) = nothing
        Base.isless(left::$L, right::$L) = isless(left.label, right.label)
    end
end

"""
    node_number(label::Union{VariableNodeLabel, FactorNodeLabel})

The number of a node. The storage numbers the variable and the factor nodes from one shared counter, from 1, in the
sequence of creation (storage invariants S12 and S13). Thus the number of a node is unique in the model, and sorting
nodes by their numbers gives the sequence of creation.
"""
node_number(label::VariableNodeLabel) = label.label
node_number(label::FactorNodeLabel) = label.label

# The storage gives labels from 1. Label 0 marks an empty slot of a `ResizableArray` (a label is `isbits`).
unassigned_value(::Type{VariableNodeLabel}) = VariableNodeLabel(0)
unassigned_value(::Type{FactorNodeLabel}) = FactorNodeLabel(0)
