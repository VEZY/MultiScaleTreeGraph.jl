"""
    deepcopy(node::Node)

Copy the branch rooted at `node` into an independent columnar tree. The new
root has no parent. The copy keeps the original node IDs, link encodings,
child order, column types, defaults and row-local absences. Traversal caches
start empty. Use `deepcopy(get_root(node))` to copy the entire tree.

This branch selection applies only to a direct call on a node. Deep-copying
a container such as `(root, leaf)` preserves the relationships between its
elements, including the path from the leaf back to the root.

Only descendants are followed through topology links. Attribute values and
defaults follow Julia's `deepcopy` rules, including shared values and explicit
references to other objects. A payload that points outside the subtree can
therefore bring additional data into the copy. The store's ID lookup arrays
are indexed up to the largest retained ID.

```julia
scene = Node(NodeMTG(:/, :Scene, 1, 0))
plant = Node(scene, NodeMTG(:/, :Plant, 1, 1))
leaf = Node(plant, NodeMTG(:/, :Leaf, 1, 2), (area=3.0,))
snapshot = deepcopy(plant)
only(children(snapshot))[:area] = 4.0
@assert leaf[:area] == 3.0
```
"""
function Base.deepcopy(node::N) where {N<:Node{<:AbstractNodeMTG,ColumnarAttrs}}
    # Readers and writers can still hold a staged, unbound node.
    source = _columnar_store(node)
    source === nothing && return invoke(Base.deepcopy, Tuple{Any}, node)
    store = MTGAttributeStore()
    descendants_strategy!(store, descendants_strategy(source))
    rows = [Int[] for _ in source.buckets]
    for bucket in source.buckets
        _get_or_create_bucket!(store, bucket.symbol)
    end
    # Allocate the new topology before copying values so an attribute pointing
    # at a descendant can resolve to its new node, even across sibling branches.
    memo = IdDict()
    root = _copy_branch_node!(store, rows, node, nothing, memo)
    pending = Tuple{N,N}[(node, root)]
    while !isempty(pending)
        original, dest = pop!(pending)
        for (i, child) in pairs(children(original))
            _node_store(child) === source ||
                throw(ArgumentError("All subtree nodes must share one attribute store."))
            copied = _copy_branch_node!(store, rows, child, dest, memo)
            children(dest)[i] = copied
            push!(pending, (child, copied))
        end
    end

    # Keep declared defaults even for symbols with no rows in this branch.
    for (bid, bucket) in enumerate(source.buckets)
        for column in bucket.columns
            _copy_branch_column!(store.buckets[bid], column, rows[bid], memo)
        end
    end
    return root
end

function _copy_branch_node!(store, rows, node::N, parent, memo) where {N<:Node}
    id = node_id(node)
    source, bid, row = _bucket_row(node_attributes(node).ref)
    # symbol! edits the encoding without moving the physical attribute row.
    _add_node_row!(store, id, source.buckets[bid].symbol)
    push!(rows[bid], row)
    attrs = ColumnarAttrs(NodeAttrRef(store, id), nothing)
    offspring = Vector{N}(undef, length(children(node)))
    copied = N(id, parent, offspring, Base.deepcopy_internal(node_mtg(node), memo), attrs, nothing)
    memo[node] = copied
    memo[children(node)] = offspring
    memo[node_attributes(node)] = attrs
    memo[node_attributes(node).ref] = attrs.ref
    return copied
end

function _copy_branch_column!(bucket, source::Column{T}, rows, memo) where {T}
    default = Base.deepcopy_internal(source.default, memo)
    _add_column_internal!(bucket, source.name, T, default, source.default_present)
    column = last(bucket.columns)::Column{T}
    for (row, old_row) in enumerate(rows)
        if source.present[old_row]
            column.data[row] = Base.deepcopy_internal(source.data[old_row], memo)
            _mark_row_present!(column, row)
        else
            _mark_row_absent!(column, row)
        end
    end
    return nothing
end

# select and transform accept callbacks that can read a node's ancestors.
# Copy the root and cursor together so both refer to the same copied tree.
function _copy_with_ancestors(node::Node)
    isroot(node) && return deepcopy(node)
    return last(deepcopy((get_root(node), node)))
end
