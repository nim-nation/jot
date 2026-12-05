## Reading a document that comes from the network.
##
## Parsing is the only place that has to trust the input. Once
## `parseJsonLimited` returns without an error the tree is bounded, so every
## walker below can recurse without a guard of its own.

import std/[json, syncio]
import jot/parse
import jot/dom

proc describe(label: string; t: var JsonTree) =
  if hasError(t):
    echo label, ": rejected: ", errorMsg(t)
  else:
    echo label, ": ", $t.root

proc main() {.raises.} =
  let body = """{"user":{"name":"Ada","roles":["admin","dev"]},"active":true}"""
  var doc = parseJsonLimited(body)
  describe("document", doc)

  let root = doc.root
  echo "name:  ", root{"user"}{"name"}.getStr
  echo "role:  ", root{"user"}{"roles"}.elem(1).getStr
  echo "point: ", at(root, "/user/roles/1").getStr

  # A missing member and a missing pointer path are both plain null.
  echo "missing key: ", kind(root{"user"}{"team"})
  echo "missing at:  ", kind(at(root, "/user/team/0"))

  # A smaller budget protects recursive readers. This document is five
  # arrays deep; three levels are allowed.
  var deep = ""
  for i in 0..<5: deep.add '['
  for i in 0..<5: deep.add ']'
  var denied = parseJsonLimited(deep, maxDepth = 3)
  describe("too deep", denied)
  echo "after failure: ", kind(denied.root)

  var broken = parseJsonLimited("""{"a":1,""")
  describe("truncated", broken)

try: main()
except ErrorCode as e: echo "unexpected ", e