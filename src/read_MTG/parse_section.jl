"""
Parse MTG section

# Arguments
- `f::IOStream`: A buffered IO stream to the mtg file, *e.g.* `f = open(file, "r")`.
- `header::Array{String,1}`: A string defining the expected header for the class.
- `section::String`: The section name.
- `line::Array{Int64,1}`: The line number at which f is at the start of the funtion (mutated).
- `l::Array{String,1}`: the current line

# Note

The buffered IO stream (`f`) should start at the line of the section.

# Returns

The parsed section of the MTG

# Examples

```julia
file = joinpath(dirname(dirname(pathof(MultiScaleTreeGraph))),"test","files","simple_plant.mtg")
f = open(file, "r")
line = [0] ; l = [""]; l[1] = MultiScaleTreeGraph.next_line!(f,line)

while MultiScaleTreeGraph.issection(l[1]) || MultiScaleTreeGraph.issection(l[1],"CLASSES")
    l[1] = MultiScaleTreeGraph.next_line!(f,line)
end

classes = MultiScaleTreeGraph.parse_section!(f,["SYMBOL","SCALE","DECOMPOSITION","INDEXATION","DEFINITION"],"CLASSES",line,l)

close(f)
```
"""
function parse_section!(f, header, section, line, l; allow_empty=false)

    # Optional sections can be empty, but blank lines or comments alone
    # do not terminate a section. Keep the next section in the caller's cursor.
    l[1] = next_line!(f, line)
    while allow_empty && isempty(l[1]) && !eof(f)
        l[1] = next_line!(f, line)
    end
    if allow_empty && (isempty(l[1]) || issection(l[1]))
        return nothing
    end
    isempty(l[1]) && error("Missing header for MTG section `$section` at line $(line[1]).")
    l_header = split(l[1], "\t")

    if l_header != header
        error("The header of the MTG `", section, "` section is different than:\n", join(header, "\t"))
    end

    ncols = length(header)
    cols = AbstractVector[String[] for _ in header]
    while !eof(f)
        l[1] = next_line!(f, line)
        isempty(l[1]) && continue
        issection(l[1]) && break

        fields = split(l[1], "\t")
        length(fields) == ncols || error(
            "Expected $ncols fields in MTG section `$section` at line $(line[1]), got $(length(fields))."
        )
        for j in eachindex(fields)
            push!(cols[j], strip(fields[j]))
        end
    end
    if isempty(first(cols))
        allow_empty && return nothing
        error("No data in MTG section `$section`.")
    end
    ColumnTable(Symbol.(l_header), cols)
end
