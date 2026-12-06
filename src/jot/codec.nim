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
## An `ErrorCode` carries no message of its own, so a reader error raises
## `ValueError` without detail. `fromJson(tree, T, opts)` additionally records
## std/json's own message in `errorMsg(tree)`; messages raised by jot's
## generated code would need the upstream `readError` export (issue #3346).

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
  ## Raise a type mismatch, mirroring std/json's reader errors.
  ##
  ## `opts` stays in the signature so generated code and std/json's dispatch
  ## keep one shape; an `ErrorCode` has no message to store in it.
  discard opts
  raise ValueError

proc jsonFail*(opts: var JsonOptions; msg: string) {.raises.} =
  ## Raise a reader error. See `jsonExpect` for why `opts` carries no message.
  discard opts
  discard msg
  raise ValueError

proc jsonKeyIs*(c: JsonNode; key: string): bool =
  ## Compare the current object key without allocating a string.
  strEquals(c.c, key)

proc parseJsonAs*[T](text: string; maxDepth = JotMaxDepth;
                     opts = JsonOptions()): T {.raises.} =
  ## Parse `text` and decode it straight into `T`. A parse error raises with
  ## the parser's diagnostic, so callers get one entry point for both stages.
  ##
  ## The function works on a copy of `opts`, so the caller's options are not
  ## updated. When the message is needed, use `parseJsonLimited` plus
  ## `fromJson(tree, T, opts)` and read `errorMsg(tree)`.
  var t = parseJsonLimited(text, maxDepth = maxDepth)
  var o = JsonOptions()
  o.allowMissingKeys = opts.allowMissingKeys
  o.allowExtraKeys = opts.allowExtraKeys
  o.typeFieldName = opts.typeFieldName
  if hasError(t):
    jsonFail(o, errorMsg(t))
  var c = t.root
  result = fromJson(c, T, o)