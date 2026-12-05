## Read-side helpers on top of std/json.
##
## Use this module for ad-hoc reads, validation and dynamic keys. It is not a
## parser and does not build anything; pair it with `jot/parse` or
## `jot/build`. Lookups scan the flat buffer, so decode into a typed object
## when the same document is read repeatedly in a hot path.

import std/[json, strutils, assertions]
import jot/common
import jot/render

export json
export render

proc `{}`*(n: JsonNode; key: string): JsonNode =
  ## Object member lookup on a node. std/json only defines `{}` for JsonTree.
  ## A missing key (or a non-object node) gives a real `null` node.
  if kind(n) == JObject:
    for k, v in pairs(n):
      if k == key:
        return v
  result = nullJson()

proc elem*(n: JsonNode; i: int): JsonNode =
  ## The i-th array element, or a `null` node when out of range (or not an
  ## array). Walks the bounded cursor; no intermediate seq.
  result = nullJson()
  if kind(n) == JArray and i >= 0:
    var k = 0
    for el in items(n):
      if k == i:
        return el
      inc k

proc `==`*(a, b: JsonNode): bool =
  ## Structural equality. Objects compare by key, not member order; the object
  ## arm is O(members^2) because std/json indexes nothing.
  if kind(a) != kind(b): return false
  case kind(a)
  of JNull:   return true
  of JBool:   return getBool(a) == getBool(b)
  of JInt:    return getInt(a) == getInt(b)
  of JFloat:  return getFloat(a) == getFloat(b)
  of JString: return getStr(a) == getStr(b)
  of JArray:
    if len(a) != len(b): return false
    for i in 0..<len(a):
      if not (elem(a, i) == elem(b, i)): return false
    return true
  of JObject:
    if len(a) != len(b): return false
    for k, v in pairs(a):
      if not (v == b{k}): return false
    return true

proc emitPretty(n: JsonNode; r: var string; level, indent, depth: int) =
  if depth > JotMaxDepth:
    raiseAssert "jot: JSON nesting exceeds JotMaxDepth"
  case kind(n)
  of JArray:
    if len(n) == 0:
      r.add "[]"
    else:
      r.add "[\n"
      var first = true
      for el in items(n):
        if not first: r.add ",\n"
        first = false
        for i in 0..<level + indent: r.add ' '
        emitPretty(el, r, level + indent, indent, depth + 1)
      r.add "\n"
      for i in 0..<level: r.add ' '
      r.add ']'
  of JObject:
    if len(n) == 0:
      r.add "{}"
    else:
      r.add "{\n"
      var first = true
      for k, v in pairs(n):
        if not first: r.add ",\n"
        first = false
        for i in 0..<level + indent: r.add ' '
        escapeJson(k, r)
        r.add ": "
        emitPretty(v, r, level + indent, indent, depth + 1)
      r.add "\n"
      for i in 0..<level: r.add ' '
      r.add '}'
  else:
    r.add $n

proc pretty*(n: JsonNode; indent = 2): string =
  ## Indented JSON for a node, bounded by JotMaxDepth.
  result = ""
  emitPretty(n, result, 0, indent, 0)

proc pretty*(t: var JsonTree; indent = 2): string =
  ## Indented JSON for a whole document.
  result = pretty(t.root, indent)
proc at*(n: JsonNode; pointer: string): JsonNode =
  ## RFC 6901 JSON Pointer lookup. Missing paths give a `null` node.
  if pointer.len == 0: return n
  if pointer[0] != '/': return nullJson()
  result = n
  var i = 1
  while i <= pointer.len:
    var j = i
    while j < pointer.len and pointer[j] != '/': inc j
    var part = pointer[i ..< j]
    part = part.replace("~1", "/").replace("~0", "~")
    case kind(result)
    of JObject:
      result = result{part}
    of JArray:
      var idx = 0
      try:
        idx = parseInt(part)
      except ErrorCode:
        return nullJson()
      if idx < 0 or idx >= len(result):
        return nullJson()
      var found = nullJson()
      var k = 0
      for el in items(result):
        if k == idx:
          found = el
          break
        inc k
      result = found
    else:
      return nullJson()
    i = j + 1