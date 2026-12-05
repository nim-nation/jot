## Direct JSON text writer: no DOM in the middle.
##
## The writer keeps one string and a stack of container states. Every value
## goes through `beforeValue`, so commas are decided by the enclosing
## container, never by the caller.

import std/[json, assertions, opt, tables, typetraits]
import jot/common
import jot/dom

when defined(nimony):
  {.feature: "untyped".}

type
  Frame = object
    isObject: bool
    first: bool
    expectsValue: bool

  JsonWriter* = object
    s: string
    stack: seq[Frame]
    maxDepth: int

proc initJsonWriter*(maxDepth = JotMaxDepth): JsonWriter =
  JsonWriter(s: "", stack: @[], maxDepth: maxDepth)

proc beforeValue(w: var JsonWriter) =
  if w.stack.len > 0:
    let top = w.stack.len - 1
    if w.stack[top].isObject:
      assert w.stack[top].expectsValue,
             "jot: object value without a preceding key"
      w.stack[top].expectsValue = false
    else:
      if not w.stack[top].first: w.s.add ','
      w.stack[top].first = false

proc openContainer(w: var JsonWriter; isObject: bool) =
  beforeValue(w)
  if w.stack.len >= w.maxDepth:
    raiseAssert "jot: JSON nesting exceeds JsonWriter.maxDepth"
  w.s.add (if isObject: '{' else: '[')
  w.stack.add Frame(isObject: isObject, first: true, expectsValue: false)

proc closeContainer(w: var JsonWriter; isObject: bool) =
  assert w.stack.len > 0, "jot: close without open"
  let top = w.stack.len - 1
  assert w.stack[top].isObject == isObject, "jot: container mismatch"
  assert not w.stack[top].expectsValue, "jot: object member without a value"
  w.stack.setLen(top)
  w.s.add (if isObject: '}' else: ']')

proc objectStart*(w: var JsonWriter) = w.openContainer(true)
proc objectEnd*(w: var JsonWriter) = w.closeContainer(true)
proc arrayStart*(w: var JsonWriter) = w.openContainer(false)
proc arrayEnd*(w: var JsonWriter) = w.closeContainer(false)

proc key*(w: var JsonWriter; k: string) =
  assert w.stack.len > 0 and w.stack[w.stack.len - 1].isObject, "jot: key outside object"
  let top = w.stack.len - 1
  assert not w.stack[top].expectsValue, "jot: two keys without a value"
  if not w.stack[top].first: w.s.add ','
  w.stack[top].first = false
  w.stack[top].expectsValue = true
  escapeJson(k, w.s)
  w.s.add ':'

proc put*(w: var JsonWriter; s: string) =
  beforeValue(w)
  escapeJson(s, w.s)

proc put*(w: var JsonWriter; i: int) =
  beforeValue(w)
  w.s.add $i

proc put*(w: var JsonWriter; f: float) =
  beforeValue(w)
  w.s.add $f

proc put*(w: var JsonWriter; v: bool) =
  beforeValue(w)
  w.s.add (if v: "true" else: "false")

proc putNull*(w: var JsonWriter) =
  beforeValue(w)
  w.s.add "null"

proc put*(w: var JsonWriter; n: JsonNode) =
  beforeValue(w)
  w.s.add $n

proc writeJson*(w: var JsonWriter; x: int; opts: JsonOptions) = put(w, x)
proc writeJson*(w: var JsonWriter; x: float; opts: JsonOptions) = put(w, x)
proc writeJson*(w: var JsonWriter; x: string; opts: JsonOptions) = put(w, x)
proc writeJson*(w: var JsonWriter; x: bool; opts: JsonOptions) = put(w, x)

proc writeJson*[E: enum](w: var JsonWriter; x: E; opts: JsonOptions) =
  put(w, $x)

proc writeJson*[T](w: var JsonWriter; x: seq[T]; opts: JsonOptions) =
  arrayStart(w)
  for it in x:
    writeJson(w, it, opts)
  arrayEnd(w)

proc writeJson*[T](w: var JsonWriter; x: Opt[T]; opts: JsonOptions) =
  if isSome(x):
    writeJson(w, getOrQuit(x), opts)
  else:
    putNull(w)

proc writeJson*[V; M: Table[string, V] | OrderedTable[string, V]](
    w: var JsonWriter; x: M; opts: JsonOptions) =
  objectStart(w)
  for k, v in pairs(x):
    key(w, k)
    writeJson(w, v, opts)
  objectEnd(w)

proc writeJson*[O: object](w: var JsonWriter; x: O; opts: JsonOptions) =
  objectStart(w)
  if opts.typeFieldName.len > 0:
    key(w, opts.typeFieldName)
    put(w, $O)
  for name, f in fieldPairs(x):
    key(w, name)
    writeJson(w, f, opts)
  objectEnd(w)

proc writeJson*(w: var JsonWriter; n: JsonNode; opts: JsonOptions) =
  put(w, n)

proc finish*(w: var JsonWriter): string =
  assert w.stack.len == 0, "jot: finish with open containers"
  result = move(w.s)

proc writeJson*[T](x: T; opts = JsonOptions()): string =
  ## Entry point: encode one value to JSON text.
  var w = initJsonWriter()
  writeJson(w, x, opts)
  finish(w)