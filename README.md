# jot

Efficient JSON handling for Nimony, built on `std/json`'s flat NIF token
buffer.

`jot` does not replace `std/json`. It keeps the same DOM (`JsonTree` over a
`nifcore.TokenBuf`, `JsonNode` as a cursor), the same parser front end
(`std/parsejson`), and the same `toJson` / `fromJson` dispatch. It adds the
pieces an application needs on top: a depth limit that is actually
configurable, a builder, compile-time literals, derived codecs, and a direct
text writer.

## What it gives you

| Layer | API | Notes |
|-------|-----|-------|
| Parsing | `parseJsonLimited`, `parseFileLimited` | `maxDepth` (default 256) enforced while parsing |
| Building | `JsonBuilder` | append-only, depth-limited, no intermediate text |
| Macro | `%*{"a": 1}` / `%*[...]` | expires to builder calls; keys checked at compile time |
| Literal | `json"""..."""` | parsed and validated during compilation |
| Codecs | `deriveJson(T)` | specialised `toJson` / `fromJson` / `writeJson` |
| Writing | `JsonWriter`, `writeJson` | text output without building a DOM |
| DOM | `$`, `{}`, `==`, `at`, `pretty`, `elem` | JSON Pointer is RFC 6901 |

## Example

```nim
import std/[json, syncio]
import jot

let doc = %*{"id": 42, "tags": ["math", "logic"], "active": true}
echo $doc

let cfg = json"""{"host": "localhost", "port": 8080}"""
echo cfg{"host"}.getStr

type User = object
  id: int
  name: string
  email: Opt[string]
  role: Role = Role.user

deriveJson(User)

let u = User(id: 1, name: "Ada")
echo writeJson(u)                  # {"id":1,"name":"Ada","email":null,"role":"user"}

var tree = parseJsonLimited(untrusted, maxDepth = 64)
```

Runnable examples, one per layer, live in [`examples/`](examples/);
`examples/run-all.sh` runs all of them.

## Codecs

`deriveJson(T)` generates specialised overloads. It must run where the fields
are visible (normally the defining module).

```nim
type User = object
  id: int
  name: string
  email: Opt[string]
  role: Role = Role.user

deriveJson(User)

# Optional second argument: document key per field.
# Optional third argument: fields that take no part in (de)serialisation.
type Account = object
  id: int
  name: string
  email: Opt[string]

deriveJson(Account, {"name": "full_name"}, ["email"])
echo writeJson(Account(id: 5, name: "ACME"))   # {"id":5,"full_name":"ACME"}
```

The generated reader compares keys in place (`strEquals`), assigns fields
directly, applies declared defaults before the member loop, and honours
`allowMissingKeys`, `allowExtraKeys` and `typeFieldName`. `parseJsonAs[T]`
combines parse and decode in one call.
## Depth and failure behaviour

Untrusted input is the reason this package exists:

- `parseJsonLimited` refuses a document nested deeper than `maxDepth` and
  returns a single `(null "message")` document. Every reader can still
  traverse it; `errorMsg(tree)` says what happened.
- A malformed document behaves the same way. A broken document is never
  accepted as a shorter valid one.
- `JsonBuilder`, `JsonWriter`, `$` and `pretty` all enforce the same limit, so
  a tree that exists is a tree that can be walked.
- Every loop in the parser consumes one token per iteration: there is no state
  in which progress stops without `maxDepth` or EOF ending it.

## Compile-time limits

`json"""..."""` and `%*` are expanded by one NIF plugin binary
(`src/jot/deps/jotplugin.nim`). The literal transform refuses inputs over
256 KiB or 128 levels deep and tells you to parse at runtime instead, so a
single literal cannot blow up compile time or generated code.

## Build and test

The package needs a Nimony toolchain whose `std/json` exports `nifcore`
(`export nifcore`) and makes `readError` public. Until that lands, point at a
checkout carrying the change:

```sh
NIMONY=~/Development/projects/nimony-src/bin/nimony ./ci/check.sh
```

`ci/check.sh` runs the runtime tests, the expected-failure fixtures and the
examples. Benchmarks:

```sh
NIMONY=~/Development/projects/nimony-src/bin/nimony
$NIMONY c -d:release -r benchmarks/bench_json.nim
```

## Notes

- `deriveJson` generates field accesses, so it must run in a module that can
  see the fields (normally the defining module).
- `%*` object keys must be string literals, and a repeated key is a compile
  error rather than "last one wins".
- `JsonWriter` and `JsonBuilder` are single-threaded values; each thread gets
  its own.