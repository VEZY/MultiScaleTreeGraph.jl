# Compatibility and deprecations

Historical MTG files can be read directly into the current in-memory model.
Use the replacement calls below when migrating older Julia code.

## Copying a node inside a tree

In 0.16.x, `deepcopy(node)` could reach the parent and copy an entire scene.
In 0.17, a direct copy starts a new tree at the supplied node. To keep access to
ancestors and siblings, copy `whole, selected = deepcopy((get_root(node), node))`.
Deep-copying a model or a collection continues to preserve relationships between
the objects it contains. The non-mutating `select` and `transform` functions
also retain the ancestor context for callbacks.

## Deprecated calls retained in 0.17

These calls still work in the 0.17 series and may emit a deprecation warning.
No removal date has been set.

| Deprecated call | Recommended replacement |
|:--|:--|
| `Node(name, id, ...)` | Use `Node(id, ...)`. The MTG symbol identifies the node class. |
| `insert_node!(node, template, maxid)` | Use `insert_parent!(node, template)` or the explicit counter form below. |
| `type=` when collecting attribute values with `descendants`, `descendants!`, `ancestors`, or `ancestors!` | Omit `type=` or pass a typed output buffer. Use `ignore_nothing=true` to skip absent values. |

### Migration details

- The named-node family includes root constructors for `NamedTuple` and
  `MutableNamedTuple`, attached-node constructors for those and other attribute
  backends, plus the low-level
  parent/children/cache form. For the ordinary constructors, remove the leading string name
  and keep the ID, MTG metadata, parent (when present), and attributes. Code using the
  low-level form should use the current constructor shape and pass an actual children vector
  instead of the historical `nothing` placeholder.
- `insert_node!` historically inserted a parent. If you manage the ID counter yourself,
  use `insert_parent!(node, template, _ -> typeof(node_attributes(node))(), maxid)`.
- For single-key `descendants` and `ancestors` calls, remove `type=`. Columnar attributes
  provide an inferred result type; without enough type information, a result may use a
  broader element type. Multi-key calls retain their heterogeneous result representation.
  When an exact element type is required, encode it in the reusable output buffer, for
  example `values = Union{Nothing,Float64}[]` followed by
  `descendants!(values, node, :Width)`. The dict-backed cache-producing
  `descendants!(node, key)` form can also drop `type=`; callers that require a typed result
  should use the explicit-buffer form.

The `type=` keyword remains supported on `traverse`.

!!! compat "Base function exports"
    MultiScaleTreeGraph defines methods of Base functions such as `show`, `length`,
    `iterate`, `append!`, `names`, and `==`, but no longer re-exports those names. They
    remain available normally because Base owns them; callers do not need to qualify or
    import them from MultiScaleTreeGraph.

## Compatibility that remains intentional

| Boundary | Producer | Category | Normalization | Test/behavior | Exit |
|:--|:--|:--|:--|:--|:--|
| String forms of MTG symbols and links | User code and historical files | Public input normalization | Convert once to `Symbol` | Node and MTG reader tests; no warning | Retain while these public input forms are documented |
| Historical MTG text files | External MTG datasets | External format | `read_mtg` parses into the canonical node and columnar representation | `test/test-read_mtg.jl` and `test/test-write_mtg.jl`; no warning | Indefinite external-format boundary |

These input formats do not require ordinary runtime code to maintain a second writable
representation.

### Private traversal fallback

The public contract is the result of `get_features`. The private
`_get_features_legacy` helper is an internal traversal fallback used when the optimized
columnar path cannot safely handle a backing store. Its name describes the implementation
path, not a legacy MTG file format. It is neither exported nor versioned as a compatibility
API and may be changed or removed without a deprecation cycle, provided `get_features`
retains its public behavior. The equivalence checks in `test/test-summary.jl` protect that
behavior; they do not make the helper public.

Support for external MTG text files is independent of this helper and remains the permanent
reader/writer boundary described above.

If a deprecated Julia call still appears in maintained code, migrate that caller instead of
adding another compatibility branch.
