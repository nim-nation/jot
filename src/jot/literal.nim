## Compile-time JSON string literals.

import std/json
import jot/build

template json*(s: static string): JsonNode {.plugin: "deps/jotplugin".}