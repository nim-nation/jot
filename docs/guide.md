# jot usage guide

This is the practical guide: which import to use, when to use each layer, and
how the pieces fit together. For the implementation, see
[`design.md`](design.md). For runnable code, see [`../examples/`](../examples/).

## Choosing an import

`jot` is split so a module only pays for what it uses.

```nim
import jot
```

gives you:

- `%*{"key": value}` and `%*[value, ...]`
- `json"""..."""`
- `$` for a `JsonNode`
- `JsonBuilder`, because `%*` and `json"..."` expand to builder calls
- everything `std/json` exports, through the builder re-export

Add a layer only when the task needs it:

| Task | Import | Adds |
|------|--------|------|
| Build a small document with a fixed shape | `import jot` | `%*`, `json"..."` |
| Compile a JSON string known at compile time | `import jot` | `json"..."` |
| Parse text, a stream or a file | `import jot/parse` | `parseJsonLimited`, `parseFileLimited` |
| Look up members, arrays, pointers, pretty print | `import jot/dom` | `{}`, `elem`, `at`, `pretty`, `==` |
| Assemble a dynamic document with loops | `import jot/build` | `JsonBuilder` |
| Stream JSON text without a tree | `import jot/write` | `JsonWriter`, `writeJson` |
| Convert to/from a Nim object type | `import jot/codec` | `deriveJson`, `parseJsonAs` |

There is no `import jot/all`. If a module needs several layers, import them
explicitly. That keeps the default namespace small.

## The three representations

```text
text  <--parseJsonLimited-->  JsonTree  <--fromJson-->  Nim object
text  <--writeJson---------                         <--toJson--
```

- **Text** is what crosses the program boundary: files, requests, logs.
- **`JsonTree`** is one flat `nifcore.TokenBuf`. It is move-only.
- **`JsonNode`** is a copyable cursor into a `JsonTree`; `nifcore`'s reference
  counting keeps the buffer alive, so a stored cursor stays valid even after
  the tree value goes out of scope.
- **A Nim object** is your application type, reached through a codec.

The normal rule is:

- never parse the same text twice;
- never build a tree just to print it once;
- never walk an untrusted document without a depth limit.

## Constructors

**Use it when** the document's structure is fixed in the source and the keys
are known while compiling: API payloads, test data, small configs, fixtures.

**Do not use it when** the shape depends on runtime branches or loops, the
document is large, or the keys come from data. Use `JsonBuilder` for that.

```nim
import std/syncio
import jot

let id = 7
let tags = @["a", "b"]

let doc = %*{
  "id": id,
  "tags": tags,
  "flags": {"async": true, "trace": nil},
}
echo $doc
# {"id":7,"tags":["a","b"],"flags":{"async":true,"trace":null}}
```

How it works:

- Objects and arrays become builder calls, not runtime parsing.
- Values may be any expression.
- `nil` becomes `null`.
- Values that are already `JsonNode`, sequences, options or objects fall back
  to `std/json`'s typed `toJson`.
- Object keys must be string literals.
- A repeated key is a compile error, not "last one wins".
- The compiler reports the offending member, not an unrelated line.

Limitations:

- Keys cannot be computed at runtime. Use `keyStart`/`keyEnd` on the builder or
  a `JsonWriter` for that.
- The whole constructor is one expression. For many branches, the builder is
  easier to read.
- It is still a compile-time expansion, so a very large constructor produces a
  large amount of generated code. Use the builder for big documents.

## Compile-time literals

**Use it when** the JSON text is a constant: a schema, a test fixture, a
default configuration, a canned response.

**Do not use it when** the JSON comes from a request, a file or any runtime
source. Use `parseJsonLimited` instead.

```nim
import std/syncio
import jot

let schema = json"""{"type":"object","required":["id"]}"""
echo $schema
```

The literal is parsed during compilation. Invalid JSON fails the build with the
parser's message and position. The result is emitted as builder calls, so there
is no JSON parser in that runtime path.

Compile-time limits:

- 256 KiB per literal (`JotPluginMaxBytes`);
- 128 levels of nesting (`JotPluginMaxDepth`).

If a literal exceeds either limit, the compiler tells you to parse at runtime.
Those limits exist so one literal cannot blow up compile time or generated code.

## Parsing untrusted input

**Use it for every input that crosses a trust boundary**: HTTP bodies, files,
queue messages, command output.

```nim
import std/[json, syncio]
import jot/parse

var tree = parseJsonLimited(body, maxDepth = 64)

if hasError(tree):
  echo "rejected: ", errorMsg(tree)
else:
  let root = tree.root
  echo len(root)
```

Three entry points:

| Call | Use |
|------|-----|
| `parseJsonLimited(text)` | a string already in memory |
| `parseJsonLimited(stream, filename)` | a stream you already own |
| `parseFileLimited(path)` | a file, including open errors |

All three reject duplicate object member names by default. Pass
`rejectDuplicateKeys = false` only for JSON produced by a system you control.

`maxDepth` defaults to `JotMaxDepth = 256`. Lower it for request handlers and
other narrow formats. Raise it only when the document really needs it: every
later walker recurses once per level.

The parser drives `std/parsejson`'s token API, so the grammar and diagnostics
are the same as `std/json`. Only the container stack is jot's, because that is
where the depth limit lives.

Failure behaviour:

- A syntax error, an empty input, trailing text, too much nesting or a
  duplicate object member name returns one `(null "message")` document.
- A partial document is never returned.
- `hasError(tree)` says whether it failed; `errorMsg(tree)` says why.
- The result is still a well-formed tree, so every reader can walk it safely.

```nim
var bad = parseJsonLimited("""{"a": 1,""")
if hasError(bad):
  echo errorMsg(bad)       # input(1, 10) Error: '}' expected
  echo kind(bad.root)      # JNull
```

`parseFileLimited` on an unreadable path behaves the same way: an error tree,
never an exception.

`jot/parse` also re-exports `std/parsejson`, so token-level code is possible.
Most applications should stay at `parseJsonLimited`.

## Reading documents

**Use it when** you need a few values, want to validate a shape, or the keys
are dynamic. It is the exploratory/read side of the DOM.

```nim
import std/[json, syncio]
import jot/parse
import jot/dom

var tree = parseJsonLimited("""{"user":{"roles":["admin","dev"]}}""")
let root = tree.root

echo root{"user"}{"roles"}.elem(1).getStr   # dev
echo at(root, "/user/roles/0").getStr       # admin
echo pretty(root)
```

| Helper | Meaning |
|--------|---------|
| `node{key}` | object member by key; missing or non-object gives `null` |
| `node.elem(i)` | array element by index; out of range gives `null` |
| `at(node, "/a/b")` | RFC 6901 JSON Pointer; missing gives `null` |
| `pretty(node)` | indented JSON, default 2 spaces |
| `node == other` | structural equality; objects ignore member order |
| `$node` | compact JSON (already available from `import jot`) |

Missing values are real `null` nodes, not exceptions. That keeps validation
code short:

```nim
if kind(root{"id"}) != JInt:
  echo "id is required"
```

Costs:

- `{}` scans the object; `at` scans at every path segment.
- `==` on objects is O(members²) because the buffer has no index.
- `elem` scans from the start for the requested index.

For repeated lookups in a hot path, decode into a Nim object with `jot/codec`
or walk the document once.

`pretty` and `$` assert if the tree is deeper than `JotMaxDepth`. Trees from
`parseJsonLimited` and `JsonBuilder` already respect the limit.

## Building dynamic documents

**Use it when** the shape depends on data or control flow: lists from a query,
optional sections, objects assembled in several steps.

`%*` is a convenience over this API. The builder is the general form.

```nim
import std/[json, syncio]
import jot/build
import jot/dom

let b = initJsonBuilder()

objectStart(b)
field(b, "ok"): put(b, true)
field(b, "items"):
  arrayStart(b)
  for i in 0..<3:
    objectStart(b)
    field(b, "id"): put(b, i)
    field(b, "name"): put(b, "item " & $i)
    objectEnd(b)
  arrayEnd(b)
objectEnd(b)

let doc = finish(b)
echo $doc
```

API:

| Call | Meaning |
|------|---------|
| `initJsonBuilder(maxDepth = JotMaxDepth)` | new builder |
| `objectStart` / `objectEnd` | open/close an object |
| `arrayStart` / `arrayEnd` | open/close an array |
| `keyStart(b, key)` / `keyEnd(b)` | one object member around a value |
| `field(b, key): body` | shorthand for `keyStart` + body + `keyEnd` |
| `put(b, x)` | scalar: string, int, float, bool |
| `putNull(b)` | null |
| `put(b, node)` | copy a `JsonNode` subtree |
| `put(b, x)` for other `x` | fall back to `std/json`'s typed encoder |
| `finish(b)` | close, verify balance, return the root `JsonNode` |

Rules:

- Containers must be balanced. `finish` asserts if they are not.
- Depth is bounded at construction time; exceeding `maxDepth` asserts.
- The builder is a single-threaded value; use one per thread.
- `finish` returns a cursor that keeps the underlying buffer alive.

`keyStart`/`keyEnd` are what `%*` emits. Prefer `field` for hand-written code;
it is harder to leave a member unclosed.

## Writing text directly

**Use it when** you only need the JSON text: a log line, an HTTP response, a
file, or an incremental stream. It avoids allocating a tree.

**Use the builder instead** when you need to inspect, modify or retain the tree.
**Use `deriveJson`** when you need rename/skip rules for an object; the codec
also generates a specialised writer.

For a whole value:

```nim
import std/[opt, syncio]
import jot/write

type Event = object
  id: int
  ok: bool
  tags: seq[string]
  note: Opt[string]

let e = Event(id: 7, ok: true, tags: @["nightly"], note: none[string]())
echo writeJson(e)
# {"id":7,"ok":true,"tags":["nightly"],"note":null}
```

`writeJson(value)` creates a `JsonWriter`, walks the value and returns the
string. Objects use `fieldPairs`, so fields keep declaration order and arrays,
options, enums and tables are handled recursively.

For an incremental shape:

```nim
import std/syncio
import jot/write

var w = initJsonWriter()
objectStart(w)
key(w, "service")
put(w, "billing")
key(w, "attempts")
arrayStart(w)
put(w, 1)
put(w, 2)
arrayEnd(w)
objectEnd(w)
echo finish(w)
# {"service":"billing","attempts":[1,2]}
```

Rules:

- Call `key` before every object value; `put` after every key.
- Arrays do not use keys: `arrayStart`, values, `arrayEnd`.
- The writer inserts commas, colons and escapes. Do not add punctuation.
- Strings are escaped by `put`; quotes and control characters are handled.
- `finish` asserts if a container is still open.
- Malformed sequences assert with a specific message:
  - key outside an object;
  - two keys without a value;
  - a value in an object without a key;
  - closing the wrong container type.
- Depth is bounded by `maxDepth` (default `JotMaxDepth`).

The writer is a single-threaded value; use one per thread.

## Typed codecs

**Use it when** JSON maps to an application type and the mapping is stable:
requests, responses, config, records.

**Do not use it when** you only need a couple of ad-hoc fields (`jot/dom`), or
the shape changes per document (builder/reader).

### Define once

```nim
import std/[json, opt, syncio]
import jot/codec
import jot/parse

type
  Role = enum user, admin
  User = object
    id: int
    name: string
    email: Opt[string]
    role: Role = Role.user

deriveJson(User)
```

`deriveJson` must run where the fields are visible, normally the defining
module. It generates three overloads:

- `toJson(t, user, opts)` for a `JsonTree`;
- `writeJson(w, user, opts)` for direct text;
- `fromJson(c, User, opts)` for decoding.

They are specialised overloads, so normal `toJson` / `writeJson` / `fromJson`
calls pick them automatically.

### Encode

```nim
let u = User(id: 1, name: "Ada", email: some("ada@example.com"),
             role: Role.admin)

echo writeJson(u)          # {"id":1,"name":"Ada","email":"ada@example.com","role":"admin"}
echo $toJson(u)            # same text, through a tree
```

`Opt[T]` becomes the value or `null`. Enums become their name. `seq[T]`
becomes an array. Nested objects use their own `toJson`/`writeJson` overload or
`std/json`'s generic encoder.

### Decode

```nim
let back = parseJsonAs[User](writeJson(u))
echo back.id, " ", back.name
```

`parseJsonAs[T](text, maxDepth = JotMaxDepth, opts = JsonOptions())` parses and
decodes in one call. It raises on either stage.

For full control, split the stages:

```nim
var tree = parseJsonLimited(text, maxDepth = 64)
if hasError(tree):
  echo errorMsg(tree)
else:
  var c = tree.root
  var opts = JsonOptions()
  try:
    let user = fromJson(c, User, opts)
    echo user.id
  except ErrorCode:
    echo opts.readError
```

Use the split form when you need the diagnostic text or separate handling for
parse and decode errors.

### Defaults, missing keys and extra keys

The generated reader applies declared defaults before reading members.

| Option | Default | Effect |
|--------|---------|--------|
| `allowMissingKeys` | `false` | missing field without a default becomes an error; with `true`, it keeps the default |
| `allowExtraKeys` | `false` | unknown member becomes an error; with `true`, it is skipped |
| `typeFieldName` | `""` | non-empty adds a discriminator on write and skips it on read |

Fields with a declared default are not required. Fields without one are required
unless `allowMissingKeys` is set. `Opt[T]` without a default is still required
by default; use `= none[T]()` or `allowMissingKeys` if absence is valid.

Strict is the default on purpose: a typo in the producer, or a missing required
field, fails instead of silently producing an empty value.

### Rename and skip

```nim
type Account = object
  id: int
  name: string
  email: Opt[string]

deriveJson(Account, {"name": "full_name"}, ["email"])
echo writeJson(Account(id: 5, name: "ACME"))
# {"id":5,"full_name":"ACME"}
```

- The second argument maps Nim field -> document key.
- The third argument lists fields that do not participate in the codec at all:
  they are not written, read or required.
- `skip` names are checked against declared fields, so a typo is a compile
  error.
- Rename keys are applied to declared fields; a key that names no field is
  unused.
- One type has exactly one codec. A second `deriveJson` for the same type would
  generate duplicate overloads.

### Type discriminator

```nim
var opts = JsonOptions(typeFieldName: "type")
echo writeJson(u, opts)
# {"type":"User", ...}
```

`toJson`, the derived `writeJson` and `fromJson` all agree on the option. The
reader skips the discriminator member; it does not validate its value.

### What the generated reader does

- Requires the value to be an object.
- Applies defaults.
- Walks the members once, comparing each key in place (no key allocation).
- Assigns matching fields directly.
- Skips the type field.
- Rejects unknown members unless `allowExtraKeys`.
- After the loop, reports missing required members unless `allowMissingKeys`.

`std/json` also has a generic `fromJson` for objects. The generated overload is
more specific and wins. It adds declared defaults, rename/skip, a single member
pass and an exact error location.

### Advanced: custom codecs

`jsonExpect`, `jsonFail` and `jsonKeyIs` are the helpers the plugin-generated
reader uses. They are public for hand-written codecs:

- `jsonExpect(opts, c, "int")` records `expected int, found ...` and raises.
- `jsonFail(opts, "message")` records a message and raises.
- `jsonKeyIs(c, "key")` compares the current object key in place.

Most code should use `deriveJson` instead.

## Choosing between the layers

| Situation | Use |
|-----------|-----|
| Known shape, few fields, keys literal | `%*` |
| Whole JSON text fixed at compile time | `json"..."` |
| Shape depends on loops or conditions | `JsonBuilder` |
| You only need to emit text | `JsonWriter` / `writeJson` |
| You need to inspect or modify the document | parse or builder, then `jot/dom` |
| Input from outside the program | `parseJsonLimited` |
| Stable mapping to a Nim type | `deriveJson` + `parseJsonAs`/`fromJson` |
| One-off decode, no type | `jot/dom` |
| Need parse and decode error details separately | `parseJsonLimited` + `fromJson` |

## Failure modes

| Failure | Result |
|---------|--------|
| Invalid JSON, empty input, trailing input | one `(null "message")` tree; `errorMsg` has the text |
| Nesting over `maxDepth` while parsing | same error tree |
| Nesting over `maxDepth` in builder/writer | assertion |
| Unbalanced builder or writer | assertion |
| `key`/`put` sequence invalid | assertion |
| `finish` with open containers | assertion |
| `fromJson` type mismatch or missing/extra key | `ValueError`; `opts.readError` has the reason |
| Unreadable file in `parseFileLimited` | error tree |

`parseJsonAs` copies `JsonOptions` internally, so the caller does not receive
the `readError` from the parse or decode stage. If you need the message, use the
two-step form with your own `opts`.

## Limits and threading

- `JotMaxDepth = 256` is the default for parser, builder, writer and renderers.
- Parse depth is per document: `parseJsonLimited(text, maxDepth = N)`.
- Builder and writer depth is per instance:
  `initJsonBuilder(N)`, `initJsonWriter(N)`.
- Compile-time literals: 256 KiB and 128 levels.
- `JsonBuilder` and `JsonWriter` are single-threaded values. Each thread gets
  its own; do not share one across threads.
- A `JsonTree` is move-only. A `JsonNode` is copyable and keeps its buffer
  alive through `nifcore`'s reference counting, so storing a cursor is safe
  even after the tree value goes out of scope.

## API index

### `jot`

- `%*` object/array constructor
- `json"..."` compile-time literal
- `$` compact rendering of a `JsonNode`
- re-exports `JsonBuilder` and `std/json`

### `jot/parse`

- `parseJsonLimited(string; filename = "input"; maxDepth = JotMaxDepth; rejectDuplicateKeys = true)`
- `parseJsonLimited(Stream; filename = ""; maxDepth = JotMaxDepth; rejectDuplicateKeys = true)`
- `parseFileLimited(filename; maxDepth = JotMaxDepth)`
- re-exports `std/parsejson`

### `jot/build`

- `JsonBuilder`, `initJsonBuilder`
- `objectStart`, `objectEnd`, `arrayStart`, `arrayEnd`
- `keyStart`, `keyEnd`, `field`
- `put` (string/int/float/bool/JsonNode/typed), `putNull`
- `finish`

### `jot/dom`

- `{}` member lookup, `elem` array element
- `at` JSON Pointer (RFC 6901)
- `pretty` indented output, `==` structural equality
- re-exports `std/json` and `jot/render`

### `jot/write`

- `JsonWriter`, `initJsonWriter`
- `objectStart`, `objectEnd`, `arrayStart`, `arrayEnd`
- `key`, `put`, `putNull`, `finish`
- `writeJson(value; opts = JsonOptions())` and the recursive overloads

### `jot/codec`

- `deriveJson(T; rename = nil; skip = nil)`
- `parseJsonAs[T](text; maxDepth = JotMaxDepth; opts = JsonOptions())`
- `jsonExpect`, `jsonFail`, `jsonKeyIs`
- re-exports `std/json` and `jot/write`

### `jot/common`

- `JotMaxDepth`
- `escapeJson`, `nullJson`, `errorTree`, `errorNode`

These are mostly for custom codecs and extensions; applications can ignore
them.

## Running examples and tests

```sh
NIMONY=~/Development/projects/nimony-src/bin/nimony
$NIMONY c -r examples/parse_and_read.nim
$NIMONY c -r examples/build_document.nim
$NIMONY c -r examples/literals.nim
$NIMONY c -r examples/write_text.nim
$NIMONY c -r examples/codec.nim
$NIMONY c -r examples/request_handler.nim

./examples/run-all.sh
./ci/check.sh
```

The examples import only the layers they demonstrate, so they double as small
integration checks for the import boundaries.