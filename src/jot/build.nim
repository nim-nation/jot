## Runtime JSON builder over std/json's flat token buffer.
##
## Use the builder when the shape depends on runtime data or control flow:
## loops that emit repeated members, optional sections, objects assembled in
## several steps. `%*` is a small convenience that expands to these calls.
##
## Containers must be opened and closed in order. `finish` asserts on an
## unbalanced tree, and every open container counts against `maxDepth`.

import std/[json, assertions]
import nifcore          # TokenBuf operations used through JsonTree.buf
import jot/common

export json

when defined(nimony):
  {.feature: "untyped".}   # generic put bodies are sem-checked at instantiation

type
  JsonBuilder* = ref object
    ## Append-only JSON writer. Every container is opened and closed in
    ## order; `finish` refuses to hand out a tree with unbalanced tags.
    tree: JsonTree
    depth: int
    maxDepth: int

proc initJsonBuilder*(maxDepth = JotMaxDepth): JsonBuilder =
  ## A fresh builder. `maxDepth` bounds nesting at build time.
  JsonBuilder(tree: createJsonTree(), depth: 0, maxDepth: maxDepth)

proc openContainer(b: JsonBuilder; tag: TagId) =
  if b.depth >= b.maxDepth:
    raiseAssert "jot: JSON nesting exceeds JsonBuilder.maxDepth"
  b.tree.buf.openTag tag
  inc b.depth

proc closeContainer(b: JsonBuilder) =
  assert b.depth > 0, "jot: close without open"
  b.tree.buf.closeTag()
  dec b.depth

proc objectStart*(b: JsonBuilder) =
  ## Open an object. Pair with `objectEnd`.
  b.openContainer JKObject.tagId
proc objectEnd*(b: JsonBuilder) =
  ## Close the object opened last.
  b.closeContainer()
proc arrayStart*(b: JsonBuilder) =
  ## Open an array. Pair with `arrayEnd`.
  b.openContainer JKArray.tagId
proc arrayEnd*(b: JsonBuilder) =
  ## Close the array opened last.
  b.closeContainer()

proc keyStart*(b: JsonBuilder; k: string) =
  ## Open one object member and write its key. Pair with `keyEnd` after the
  ## value. The plugin emits these two calls around every member.
  b.tree.buf.openTag JKKv.tagId
  b.tree.buf.addStrLit k

proc keyEnd*(b: JsonBuilder) =
  ## Close the member opened by `keyStart`.
  b.tree.buf.closeTag()

template field*(b: JsonBuilder; k: string; body: untyped) =
  ## One object member: the kv wrapper, the key, the value body, then the
  ## wrapper close. The body may be a scalar put or a whole container.
  keyStart(b, k)
  body
  keyEnd(b)

proc put*(b: JsonBuilder; s: string) =
  ## Append a string value.
  b.tree.buf.addStrLit s
proc put*(b: JsonBuilder; i: int) =
  ## Append an integer value.
  b.tree.buf.addIntLit int64(i)
proc put*(b: JsonBuilder; f: float) =
  ## Append a float value.
  b.tree.buf.addFloatLit f

proc put*(b: JsonBuilder; v: bool) =
  ## Append `true` or `false`.
  b.tree.buf.buildTree (if v: JKTrue.tagId else: JKFalse.tagId):
    discard

proc putNull*(b: JsonBuilder) =
  b.tree.buf.buildTree JKNull.tagId:
    discard

proc put*(b: JsonBuilder; n: JsonNode) =
  ## Copy a whole subtree. Cross-tree string pools are remapped by nifcore.
  b.tree.buf.addSubtree n.c

template put*[T](b: JsonBuilder; x: T) =
  ## Fall back to std/json's typed encoder for everything else.
  toJson(b.tree, x, JsonOptions())

proc finish*(b: JsonBuilder): JsonNode =
  ## Close the builder and return the root cursor. The cursor keeps the
  ## underlying buffer alive independently of `b`.
  assert b.depth == 0, "jot: finish with open containers"
  b.tree.root