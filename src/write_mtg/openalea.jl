# OpenAlea builds vertex 0 itself. Keep the scene in CLASSES even for input
# that starts directly with a plant, and validate the labels its reader parses.
function _openalea_classes(classes, nodes)
    symbols = String["\$"]
    scales = Int[0]
    decomposition = String["FREE"]
    indexation = String["FREE"]
    definition = String["IMPLICIT"]
    declared = Dict{Symbol,Int}()
    for i in eachindex(classes.SYMBOL)
        name = String(classes.SYMBOL[i])
        level = classes.SCALE[i]
        if level == 0 && name in ("Scene", "\$")
            continue
        end
        level > 0 && name != "Scene" && occursin(r"^[A-Za-z]+\z", name) ||
            throw(ArgumentError("OpenAlea cannot represent class $name at scale $level."))
        key = Symbol(name)
        haskey(declared, key) && throw(ArgumentError("Duplicate OpenAlea class $name."))
        declared[key] = level
        push!(symbols, name)
        push!(scales, level)
        push!(decomposition, string(classes.DECOMPOSITION[i]))
        push!(indexation, string(classes.INDEXATION[i]))
        push!(definition, string(classes.DEFINITION[i]))
    end

    for node in nodes
        get(declared, symbol(node), -1) == scale(node) ||
            throw(ArgumentError("Class $(symbol(node)) is not declared at scale $(scale(node))."))
        index(node) >= 0 || index(node) == -9999 ||
            throw(ArgumentError("OpenAlea cannot represent negative index $(index(node))."))
        source_scale = node === first(nodes) ? 0 : scale(parent(node))
        if source_scale == 0
            link(node) === :/ && scale(node) == 1 ||
                throw(ArgumentError("OpenAlea requires a / component at scale 1 for each plant."))
        elseif link(node) === :/
            scale(node) == source_scale + 1 ||
                throw(ArgumentError("Invalid decomposition at node $(node_id(node)) for OpenAlea."))
        elseif scale(node) > source_scale
            throw(ArgumentError("OpenAlea requires / to enter a finer scale at node $(node_id(node))."))
        end
    end
    return ColumnTable(
        SYMBOL=symbols, SCALE=scales, DECOMPOSITION=decomposition,
        INDEXATION=indexation, DEFINITION=definition,
    )
end

function _openalea_features(mtg, layout, features, overrides, omit_scene)
    columns = _mtg_write_feature_columns(mtg, features)
    length(columns.keys) == length(features.NAME) ||
        throw(ArgumentError("OpenAlea requires unique feature names."))
    prepared = _mtg_write_feature_overrides(layout, columns, overrides)
    projected = Dict{Symbol,AbstractVector}()
    types = String.(features.TYPE)
    rows = (omit_scene ? 2 : 1):length(layout.nodes)
    for (j, key) in pairs(columns.keys)
        name = columns.names[j]
        if key in (:mtg_print, :_line, :label, :index, :edge_type) ||
           occursin(r"[\s#,=()\[\]+</]", name) || isempty(name)
            throw(ArgumentError("Unsupported OpenAlea feature name $(repr(name))."))
        end
        # OpenAlea finds the first attribute by substring in the whole header.
        if j == 1 && occursin(name, "ENTITY-CODE") && occursin(name, "TOPO")
            throw(ArgumentError("Place a feature other than $key first to avoid matching ENTITY-CODE."))
        end
        typ = types[j]
        typ in ("BOOLEAN", "INT", "REAL", "ALPHA", "STRING", "DD/MM/YY") ||
            throw(ArgumentError("Unsupported OpenAlea type $typ for $key."))
        override = prepared === nothing ? nothing : prepared.columns[j]
        if override !== nothing && omit_scene && first(override) !== nothing
            throw(ArgumentError("OpenAlea needs nothing at the scene position of override $key."))
        end
        # The public override vectors use the full, unmodified preorder. Only
        # boolean columns need new storage. Other overrides can retain a view.
        booleans = typ == "BOOLEAN" ? Vector{Union{Int,Nothing}}(undef, length(rows)) : nothing
        for (out, i) in enumerate(rows)
            node = layout.nodes[i]
            value = override === nothing ?
                    unsafe_getindex(node, key, columns.plans[j]) : override[i]
            if booleans !== nothing
                if value === nothing
                    booleans[out] = nothing
                elseif value isa Integer && (iszero(value) || isone(value))
                    booleans[out] = Int(value)
                else
                    throw(ArgumentError("Expected a boolean for $key at node $(node_id(node))."))
                end
            elseif value !== nothing
                _check_openalea_value(typ, value, key, node)
            end
        end
        if booleans !== nothing
            types[j] = "INT"
            projected[key] = booleans
        elseif override !== nothing
            projected[key] = view(override, rows)
        end
    end
    return ColumnTable(NAME=columns.names, TYPE=types), isempty(projected) ? nothing : projected
end

function _check_openalea_value(typ, value, key, node)
    valid = if typ == "INT"
        value isa Integer && !(value isa Bool)
    elseif typ == "REAL"
        value isa Union{Integer,AbstractFloat} && !(value isa Bool)
    elseif typ == "DD/MM/YY"
        value isa Date
    else
        # OpenAlea tokenizes these characters as syntax, including inside text.
        value isa Union{Symbol,AbstractString} &&
            !isempty(strip(string(value))) && !occursin(r"[\t\r\n,=()\[\]+</]", string(value))
    end
    valid || throw(ArgumentError("Cannot encode $key as OpenAlea $typ at node $(node_id(node))."))
end

function _openalea_projection(mtg, classes, features, overrides)
    omit_scene = scale(mtg) == 0
    if omit_scene
        symbol(mtg) in (:Scene, Symbol("\$")) && link(mtg) === :/ ||
            throw(ArgumentError("OpenAlea expects a Scene root at scale 0."))
        isempty(children(mtg)) && throw(ArgumentError("OpenAlea needs at least one plant."))
        for (key, value) in pairs(node_attributes(mtg))
            key in (:symbols, :scales, :description) || value === nothing ||
                throw(ArgumentError("OpenAlea has no scene row to store attribute $key."))
        end
    end
    layout = _mtg_write_layout(mtg, omit_scene)
    output_features, projected = _openalea_features(mtg, layout, features, overrides, omit_scene)
    if omit_scene
        popfirst!(layout.nodes)
        popfirst!(layout.leads)
        popfirst!(layout.parent_refs)
    end
    output_classes = _openalea_classes(classes, layout.nodes)
    return layout, output_classes, output_features, projected
end
