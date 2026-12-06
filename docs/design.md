# jot design

How the pieces are built. For when and how to use them, see
[`guide.md`](guide.md).

## Module layout

`jot.nim` is intentionally small: it re-exports `percent`, `literal` and
`render` (the `$` for a `JsonNode`). `parse`, `dom`, `write` and `codec` are
opt-in modules, so importing `jot` does not bring the parser, the writer or the
codecs into a module that only builds a document. `percent` and `literal`
re-export `build`, because the code they expand to calls the builder at the use
site.

`jot` is a layer on top of `std/json`, not a replacement. `std/json` owns the
DOM model (`JsonTree` over a flat `nifcore.TokenBuf`, `JsonNode` as a cursor)
and the JSON lexer (`std/parsejson`: literal scanning, escape decoding, number
parsing, diagnostics). jot adds what an application needs around that:

1. **A depth limit that is configurable.** `std/json` caps nesting at a
   private constant of 1000. jot drives `std/parsejson`'s token API itself and
   applies `maxDepth` (default `JotMaxDepth = 256`).
2. **Depth-bounded construction.** `JsonBuilder` appends to the same flat
   buffer and counts open containers; `finish` refuses an unbalanced tree.
3. **Compile-time construction.** One NIF plugin expands `%*` and
   `json"..."` into builder calls.
4. **Derived codecs.** `deriveJson(T)` generates specialised `toJson`,
   `fromJson` and `writeJson` overloads.
5. **Direct output.** `JsonWriter` emits text without building a DOM.

## Parsing

`parseJsonLimited` walks the token stream from `std/parsejson`'s `getTok` API:
the same `TokKind`s, the same `p.a` literal text, the same `errorMsgFor`
diagnostics. jot owns only the container state machine, because that is the
part the depth limit sits in.

Failure policy: the first structural error stops the walk, the partially built
buffer is abandoned, and the result is one `(null "message")` document.
Duplicate object member names are a structural error by default: `parseObject`
keeps the decoded member names of the object it is parsing and rejects a repeat
before the value is read. Escape spellings are compared after decoding, so
`"a"` and `"\u0061"` collide.
Consequences:

- A malformed document is never readable as a shorter valid one.
- The result is always a well-formed tree, so readers and walkers need no
  error channel of their own.
- `errorMsg(tree)` returns the diagnostic; `hasError(tree)` reports whether
  there is one.

Depth is checked before recursing, so the parser's own stack is bounded by
`maxDepth`. There is no path where a container is opened without consuming at
least one token, and no path where a loop iterates without advancing `p.tok`.

## Plugin pipeline

One plugin binary, `src/jot/deps/jotplugin.nim`. `pluginName` selects the
transform; each returns a `NifBuilder`.

**`%*`** walks the untyped AST:

- `tabconstr` / `curly` become `objectStart`, one `keyStart` + value +
  `keyEnd` per member, `objectEnd`.
- `bracket` / `tup` become `arrayStart` / `arrayEnd`.
- `nil` becomes `putNull`; every other leaf becomes `put`, which resolves to a
  scalar overload or to `std/json`'s typed `toJson`.
- Keys must be string literals, and duplicate keys are a compile error. Both
  are checked in the plugin and reported at the offending member with
  `errorTree`.

**`json"..."`** parses the literal with `std/json` inside the plugin, rejects
invalid JSON with the parser's own message and position, rejects documents over
`JotPluginMaxBytes` (256 KiB) or `JotPluginMaxDepth` (128), and otherwise emits
the same builder calls `%*` would. No JSON parser is linked into that path at
runtime.

**`deriveJson(T)`** resolves `T` through `needTypes`, defers inside a generic
body (`deferExpansion`), and requires an object type. For each field it emits:

- `toJson`: `t.buf.buildTree JKKv.tagId` with the field name and
  `toJson(t, x.field, opts)`.
- `writeJson`: `key(w, "field")` + `writeJson(w, x.field, opts)`.
- `fromJson`: one `elif jsonKeyIs(c, "field")` branch per member, in place key
  comparison, direct assignment, and a `JotSeen` flag driving the
  `allowMissingKeys` check. Declared field defaults are assigned before the
  member loop.

Optional arguments map a Nim field to a document key (`{"name":
"full_name"}`) and drop fields from the codec (`["email"]`). Rename keys are
applied to declared fields; `skip` also validates that every name exists, so a
typo there is a compile error instead of a silent mismatch. A repeated
`deriveJson` for the same type would generate duplicate overloads, so one type
has exactly one codec.
The generated Nim text is parsed with `nimparser` and the concrete field types
and default expressions are substituted as NIF subtrees, so nothing depends on
re-parsing type names.

## Depth and termination

- Parser: `depth >= maxDepth` before opening a container; duplicate object
  member names are rejected per object unless `rejectDuplicateKeys = false`.
- Builder and writer: `stack.len >= maxDepth` in `openContainer`.
- Renderers (`$`, `pretty`): `depth > JotMaxDepth` aborts with an assertion
  instead of growing the stack. `==` and `elem` trust the same invariant: every
  tree that crosses the public API was bounded when parsed or built.
- `JsonNode` is a cursor into a finite token buffer with no cycles, so the only
  way to loop forever is to stop advancing a cursor. The parser's loop is the
  only hand-written loop over external input, and it advances on every
  iteration (`getTok` / `next`).

## Upstream dependency

The package uses `nifcore` through `std/json`'s re-export and writes
`JsonOptions.readError` for reader diagnostics. Both are small upstream
changes: `export nifcore` and `readError*` public (nim-lang/nimony#3345).
Everything else is package-local, including the depth limit.

## Cross-format codecs (lattice)

`lattice` is a sibling package with a NIF-backed value model and a
format-neutral codec. TOML (`tome`) and YAML (`yurt`) parse into its
`ValueNode`; the JSON-compatible subset can be viewed as a `JsonNode`
without a copy through `lattice/json.asJson`. `lattice.deriveCodec(T)` is a
NIF plugin that generates a default-aware `decode` overload for an object,
and `lattice/json.toJson` copies dates and bytes into the JSON conventions.

jot's DOM and public API stay unchanged. The bridge is the only dependency
direction: a program that imports both can convert at the edge and keep using
`jot/dom` and `jot/codec`. In a later revision `jot/codec` can delegate
`deriveJson` to `deriveCodec`, and `jot/dom` can accept `ValueNode`, so one
codec serves JSON, TOML, YAML and TOON.
