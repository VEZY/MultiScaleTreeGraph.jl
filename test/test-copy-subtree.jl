# A value on another branch must never be reached via the parent or the store.
mutable struct OutsideBranch end
Base.deepcopy_internal(::OutsideBranch, ::IdDict) = error("copied an unrelated branch")

@testset "Detached branches preserve topology, data and schema" begin
    for M in (NodeMTG, MutableNodeMTG)
        scene = Node(M(:/, :Scene, 1, 0))
        other = Node(2, scene, M(:/, :Plant, 1, 1), (unused=OutsideBranch(),))
        plant = Node(7, scene, M(:+, :Plant, 2, 1))
        value = [4.0]
        left = Node(11, plant, M(:/, :Leaf, 1, 2), (value=value, empty=nothing))
        right = Node(19, plant, M(:+, :Leaf, 2, 2), (value=value, data=missing))
        left[:sibling] = right
        add_column!(scene, :Leaf, :temperature, Float64; default=21.0)
        add_column!(scene, :Fruit, :mass, Float64; default=0.0)
        delete!(node_attributes(left), :temperature)
        cache_nodes!(plant; symbol=:Leaf)

        branch = copy_subtree(plant)
        a, b = children(branch)
        @test MultiScaleTreeGraph.isroot(branch)
        @test get_root(left) === scene
        @test children(scene) == [other, plant]
        @test node_id.((branch, a, b)) == (7, 11, 19)
        @test link(branch) == link(plant)
        @test typeof(branch) === typeof(plant)
        @test get_root(a) === branch
        @test get_root(b) === branch
        @test getfield(branch, :traversal_cache) === nothing
        @test MultiScaleTreeGraph._node_store(branch) !== MultiScaleTreeGraph._node_store(scene)
        @test !haskey(branch, :unused)
        @test haskey(a, :empty) && a[:empty] === nothing
        @test !haskey(b, :empty)
        @test ismissing(b[:data])
        @test !haskey(a, :temperature)
        @test b[:temperature] == 21.0
        @test a[:sibling] === b
        @test a[:value] === b[:value]
        push!(a[:value], 5.0)
        @test value == [4.0]
        @test b[:value] == [4.0, 5.0]
        new_leaf = Node(branch, M(:+, :Leaf, 3, 2))
        @test node_id(new_leaf) == 20
        @test new_leaf[:temperature] == 21.0
        @test Node(branch, M(:+, :Fruit, 1, 2))[:mass] == 0.0
        @test length(children(plant)) == 2
        if M === MutableNodeMTG
            index!(branch, 42)
            @test index(plant) == 2
        end
        single = copy_subtree(right)
        @test MultiScaleTreeGraph.isroot(single) && MultiScaleTreeGraph.isleaf(single)
        @test node_id(single) == 19
    end
end

@testset "Copy uses the source row before scene ID rebinding" begin
    scene = Node(NodeMTG(:/, :Scene, 1, 0))
    plant = Node(2, scene, NodeMTG(:/, :Plant, 1, 1), (height=1.5,))
    # A scene builder may relabel nodes before merging their columnar stores.
    setfield!(plant, :id, 17)
    branch = copy_subtree(plant)
    @test node_id(branch) == 17
    @test branch[:height] == 1.5
end

@testset "Subtree copies preserve attributes after symbol! edits" begin
    for M in (NodeMTG, MutableNodeMTG)
        root = Node(M(:/, :Scene, 1, 0))
        leaf = Node(root, M(:/, :Leaf, 1, 1), (area=2.0,))
        stem = Node(root, M(:+, :Stem, 2, 1), (area=7.0,))

        # A new symbol has no rows in the physical attribute store.
        symbol!(leaf, :Blade)
        blade = copy_subtree(leaf)
        @test symbol(blade) === :Blade
        @test blade[:area] == 2.0

        # Swapping two symbols keeps the row counts equal but must not swap data.
        symbol!(leaf, :Stem)
        symbol!(stem, :Leaf)
        a, b = children(copy_subtree(root))
        @test (symbol(a), a[:area]) == (:Stem, 2.0)
        @test (symbol(b), b[:area]) == (:Leaf, 7.0)
        a[:area] = 4.0
        @test leaf[:area] == 2.0
    end
end
