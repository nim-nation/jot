## Derived JSON codecs.
##
## `deriveJson(T)` asks the jot NIF plugin to generate specialised `toJson`,
## `writeJson` and `fromJson` overloads for the object `T`. They plug into
## std/json's existing dispatch.
##
## Use this module when JSON maps to a stable application type. It is not a
## replacement for ad-hoc reads (`jot/dom`) or for documents whose shape
## changes per call (builder/writer).
##
## `deriveJson` must run where the fields are visible, normally the defining
## module. It supports object types, applies declared defaults, and generates
## one codec per type: a second `deriveJson` for the same type would create
## duplicate overloads.
##
## Future: `lattice` (a sibling package) provides a format-neutral
## `deriveCodec(T)` over the same NIF substrate. When it stabilises, this
## module can delegate `deriveJson` to it; see docs/design.md.
##
## The generated reader is strict by default: a missing field without a
## default, or an unknown member, raises. `JsonOptions` relaxes either side.
## The error text is stored in `opts.readError`.

import std/json
import jot/common
import jot/dom
import jot/parse
import jot/write

export json
export write

when defined(nimony):
  {.feature: "untyped".}   # generic bodies are sem-checked at instantiation

template deriveJson*(T: typed; rename: untyped = nil; skip: untyped = nil): untyped {.plugin: "deps/jotplugin".}

proc jsonExpect*(opts: var JsonOptions; c: JsonNode; what: string) {.raises.} =
  ## Record a type mismatch and raise, mirroring std/json's reader errors.
  opts.readError = "expected " & what & ", found " & $kind(c)
  raise ValueError

proc jsonFail*(opts: var JsonOptions; msg: string) {.raises.} =
  ## Record a reader error and raise.
  opts.readError = msg
  raise ValueError

proc jsonKeyIs*(c: JsonNode; key: string): bool =
  ## Compare the current object key without allocating a string.
  strEquals(c.c, key)

proc parseJsonAs*[T](text: string; maxDepth = JotMaxDepth;
                     opts = JsonOptions()): T {.raises.} =
  ## Parse `text` and decode it straight into `T`. A parse error raises with
  ## the parser's diagnostic, so callers get one entry point for both stages.
  ##
  ## The function works on a copy of `opts`, so the caller's `readError` is
  ## not updated. When the message is needed, use `parseJsonLimited` plus
  ## `fromJson` with your own `var JsonOptions`.
  var t = parseJsonLimited(text, maxDepth = maxDepth)
  var o = JsonOptions()
  o.allowMissingKeys = opts.allowMissingKeys
  o.allowExtraKeys = opts.allowExtraKeys
  o.typeFieldName = opts.typeFieldName
  if hasError(t):
    jsonFail(o, errorMsg(t))
  var c = t.root
  result = fromJson(c, T, o)