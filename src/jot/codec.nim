## Derived JSON codecs.
##
## `deriveJson(T)` asks the jot NIF plugin to generate specialised
## `toJson` / `fromJson` overloads for the object `T`. The generated code
## plugs into std/json's existing dispatch.

import std/json
import jot/common
import jot/dom
import jot/parse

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
  var t = parseJsonLimited(text, maxDepth = maxDepth)
  var o = JsonOptions()
  o.allowMissingKeys = opts.allowMissingKeys
  o.allowExtraKeys = opts.allowExtraKeys
  o.typeFieldName = opts.typeFieldName
  if hasError(t):
    jsonFail(o, errorMsg(t))
  var c = t.root
  result = fromJson(c, T, o)