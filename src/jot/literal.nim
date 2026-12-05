## Compile-time JSON string literals.
##
## Use it for JSON text that is fixed at compile time: schemas, default
## configurations, canned responses and test fixtures. Do not use it for
## runtime or untrusted input; use `jot/parse` for that.
##
## The literal is parsed and validated during compilation and emitted as
## builder calls. Invalid JSON fails the build. Inputs over 256 KiB or 128
## levels deep are rejected with a request to parse at runtime.

import std/json
import jot/build

export json
export build

template json*(s: static string): JsonNode {.plugin: "deps/jotplugin".}