## `%*` construction, expanded by the jot NIF plugin.
##
## Use it for a document whose shape is fixed in the source: small payloads,
## test data and fixtures. Values may be runtime expressions; object keys must
## be string literals and duplicate keys are compile errors. When the shape
## depends on loops or runtime branches, use `jot/build` instead.
##
## The expansion builds a `JsonNode` through `JsonBuilder`; it does not parse
## JSON at runtime.

import std/json
import jot/build

export json
export build

template `%*`*(x: untyped): JsonNode {.plugin: "deps/jotplugin".}