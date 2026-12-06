## Shared limits and small helpers.
##
## Most applications import a higher layer. These symbols are public because
## the NIF plugin and hand-written codecs use them: a depth constant, a string
## escaper, real null nodes and the error-tree shape.

import std/json
import nifcore          # TokenBuf operations used through JsonTree.buf

const
  JotMaxDepth* = 256
    ## Default nesting limit for every tree jot builds or parses. std/json's
    ## parser caps at 1000; jot caps lower because every later walker recurses
    ## once per level. Pass `maxDepth` to raise or lower it per document.

proc escapeJson*(s: string; r: var string) =
  ## Append `s` as a JSON string literal.
  r.add '"'
  for c in s:
    case c
    of '\L': r.add "\\n"
    of '\b': r.add "\\b"
    of '\f': r.add "\\f"
    of '\t': r.add "\\t"
    of '\r': r.add "\\r"
    of '"':  r.add "\\\""
    of '\\': r.add "\\\\"
    of '\x00'..'\x07', '\v', '\x0E'..'\x1F':
      const HexDigits = "0123456789abcdef"
      r.add "\\u00"
      r.add HexDigits[ord(c) shr 4]
      r.add HexDigits[ord(c) and 15]
    else: r.add c
  r.add '"'

proc nullJson*(): JsonNode =
  ## A standalone `null` node. The cursor keeps its one-token buffer alive.
  var t = createJsonTree()
  t.buf.openTag JKNull.tagId
  t.buf.closeTag()
  result = t.root

proc errorTree*(msg: string): JsonTree =
  ## A well-formed document that is exactly one `(null "msg")` error node.
  result = createJsonTree()
  result.buf.openTag JKNull.tagId
  result.buf.addStrLit msg
  result.buf.closeTag()

proc errorNode*(msg: string): JsonNode =
  ## Same as `errorTree`, returned as a cursor.
  var t = errorTree(msg)
  result = t.root
