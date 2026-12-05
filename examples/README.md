# jot examples

Each file is standalone, imports only the layers it needs, and focuses on one
layer. For the full decision guide, see [`../docs/guide.md`](../docs/guide.md). They are compiled and run by `ci/check.sh`, so they stay in sync with the
API.

| File | Imports | Shows |
|------|---------|-------|
| [`parse_and_read.nim`](parse_and_read.nim) | `jot/parse`, `jot/dom` | `parseJsonLimited`, `maxDepth`, `errorMsg`, `{}`, `elem`, `at`, null on missing |
| [`build_document.nim`](build_document.nim) | `jot/build`, `jot/dom` | `JsonBuilder`, `field`, arrays, `finish`, `pretty` |
| [`literals.nim`](literals.nim) | `jot`, `jot/dom` | `%*` and `json"..."`, runtime values inside literals |
| [`write_text.nim`](write_text.nim) | `jot/write` | generic `writeJson`, `JsonWriter`, escaping |
| [`codec.nim`](codec.nim) | `jot/codec`, `jot/parse` | `deriveJson`, rename/skip, `parseJsonAs`, `JsonOptions` |
| [`request_handler.nim`](request_handler.nim) | `jot/build`, `jot/parse`, `jot/dom`, `jot/codec` | end-to-end: validate input, decode, build a reply |

## Run one

```sh
NIMONY=~/Development/projects/nimony-src/bin/nimony
$NIMONY c -r examples/parse_and_read.nim
```

Until the `std/json` change lands upstream, point `NIMONY` at a checkout that
exports `nifcore` and makes `readError` public. Afterwards the installed
toolchain is enough:

```sh
nimony c -r examples/parse_and_read.nim
```

## Run all

```sh
./examples/run-all.sh
# or with a specific toolchain
NIMONY=~/Development/projects/nimony-src/bin/nimony ./examples/run-all.sh
```

Expected highlights:

```text
# parse_and_read
too deep: rejected: nesting too deep (maxDepth 3)
after failure: JNull

# literals
{"service":"billing","retries":4,...}

# codec
{"id":5,"full_name":"ACME"}
missing: missing member: email

# request_handler
{"ok":true,"order":{"sku":"A-1","qty":2,"coupon":"WELCOME"}}
{"ok":false,"error":"qty must be positive"}
```