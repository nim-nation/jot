## `%*` construction, expanded by the jot NIF plugin.

import std/json
import jot/build

template `%*`*(x: untyped): JsonNode {.plugin: "deps/jotplugin".}