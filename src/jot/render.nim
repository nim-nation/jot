## Compact rendering for a JsonNode.
##
## Kept apart from the rest of the DOM helpers so `import jot` can offer `$`
## on the result of `%*` without also pulling in lookup, equality and pretty
## printing.

import std/[json, assertions]
import jot/common

export json

proc emitJson(n: JsonNode; r: var string; depth: int) =
  if depth > JotMaxDepth:
    raiseAssert "jot: JSON nesting exceeds JotMaxDepth"
  case kind(n)
  of JNull:  r.add "null"
  of JBool:  r.add (if getBool(n): "true" else: "false")
  of JInt:   r.add $getInt(n)
  of JFloat: r.add $getFloat(n)
  of JString: escapeJson(getStr(n), r)
  of JArray:
    r.add '['
    var first = true
    for el in items(n):
      if not first: r.add ','
      first = false
      emitJson(el, r, depth + 1)
    r.add ']'
  of JObject:
    r.add '{'
    var first = true
    for k, v in pairs(n):
      if not first: r.add ','
      first = false
      escapeJson(k, r)
      r.add ':'
      emitJson(v, r, depth + 1)
    r.add '}'

proc `$`*(n: JsonNode): string =
  ## Compact JSON for a node. The tree is expected to respect JotMaxDepth;
  ## parseJsonLimited and JsonBuilder enforce that.
  result = ""
  emitJson(n, result, 0)