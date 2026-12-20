# MultiScaleTreeGraph.jl functions

Here is a list of all exported functions from MultiScaleTreeGraph.jl. For more details, click on the link and you'll be directed to the function help.

Notable attribute APIs:

- `attribute`, `attribute!`, `attributes`, `attribute_names`, `attribute_type`
- `add_column!`, `drop_column!`, `rename_column!`
- `descendants_strategy`, `descendants_strategy!` (choose automatic/direct/indexed descendants retrieval)
- `to_table` (`Tables.jl` source/sink entry-point)

```@index
```

```@autodocs
Modules = [MultiScaleTreeGraph]
```

## Repeated edits on a growing tree

Prepare the tree once, then use the same plan for each birth. An organ can
start with just its place in the topology.

```julia
plant = Node(1, NodeMTG(:/, :Plant, 1, 1), (;))
plan = prepare_node_edits(plant)
leaf = addchild!(plan, plant, 2, NodeMTG(:+, :Leaf, 1, 2))
delete_node!(plan, leaf)
```

The optional final named tuple of `addchild!` supplies **tree attributes**.
In a coupled simulation, variables held by the simulation can stay in its
own status. Removing a node promotes its children according to the ordinary
`delete_node!` rules. It only changes the tree.

To inspect the types that future organs can inherit, call
`attribute_type(plant, :kind)`. For example, if a leaf declares an `Int`
and a flower declares a `Symbol` for `kind`, the result is
`Union{Int,Symbol}` even before the first leaf or flower has grown.

## Copying one plant from a scene

Use `deepcopy(plant)` to take an independent snapshot of a plant and its
descendants. Its parent and the other plants stay in the original scene.

```julia
scene = Node(NodeMTG(:/, :Scene, 1, 0))
plant = Node(scene, NodeMTG(:/, :Plant, 1, 1))
Node(plant, NodeMTG(:/, :Leaf, 1, 2), (area=3.0,))

snapshot = deepcopy(plant)
@assert parent(snapshot) === nothing
only(children(snapshot))[:area] = 4.0
@assert only(children(plant))[:area] == 3.0
```

If you need to move upward from the copied plant, copy both the scene and
the plant in a single call. Julia keeps their relationship intact.

```julia
new_scene, new_plant = deepcopy((scene, plant))
@assert parent(new_plant) === new_scene
```
