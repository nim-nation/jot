## Derived JSON codecs.
##
## `deriveJson(T)` asks the jot NIF plugin to generate specialised
## `toJson` / `fromJson` overloads for the object `T`. The generated code
## plugs into std/json's existing dispatch.

import std/json
import jot/dom

template deriveJson*(T: typed; opts: untyped = nil): untyped {.plugin: "deps/jotplugin".}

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