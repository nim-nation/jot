import std/[json, syncio, assertions]
import jot/[dom, build, parse, write]

template check(a, b) =
  let xx = a
  if xx != b:
    echo "test failed ", astToStr(a), ": got ", xx, " expected ", b
    quit 1

proc main() {.raises.} =
  block parse_and_read:
    var t = parseJsonLimited("""{"a":[1,2,{"b":true}],"c":null}""")
    check hasError(t), false
    let root = t.root
    check $root, """{"a":[1,2,{"b":true}],"c":null}"""
    check getBool(at(root, "/a/2/b")), true
    check kind(root{"c"}), JNull

  block parse_depth:
    var deep = ""
    for i in 0..<10: deep.add '['
    for i in 0..<10: deep.add ']'
    var t = parseJsonLimited(deep, maxDepth = 5)
    check hasError(t), true
    check errorMsg(t).len > 0, true
    check kind(t.root), JNull

  block parse_error:
    var t = parseJsonLimited("[1,")
    check hasError(t), true
    check kind(t.root), JNull

  block parse_empty:
    var t = parseJsonLimited("")
    check hasError(t), true
    check kind(t.root), JNull

  block build:
    let b = initJsonBuilder()
    objectStart(b)
    field(b, "id"): put(b, 42)
    field(b, "name"): put(b, "Ada")
    field(b, "tags"):
      arrayStart(b)
      put(b, "x")
      put(b, "y")
      arrayEnd(b)
    objectEnd(b)
    let n = finish(b)
    check $n, """{"id":42,"name":"Ada","tags":["x","y"]}"""

  block writer:
    var w = initJsonWriter()
    objectStart(w)
    key(w, "a"); put(w, 1)
    key(w, "b")
    arrayStart(w)
    put(w, true)
    putNull(w)
    arrayEnd(w)
    objectEnd(w)
    check finish(w), """{"a":1,"b":[true,null]}"""

  block pretty:
    var t = parseJsonLimited("""{"a":[1,2]}""")
    check pretty(t.root), "{\n  \"a\": [\n    1,\n    2\n  ]\n}"

  block typed_writer:
    type Point = object
      x, y: int
    check writeJson(Point(x: 1, y: 2)), """{"x":1,"y":2}"""

  block equality:
    var a = parseJsonLimited("""{"x":1,"y":[true,null]}""")
    var b = parseJsonLimited("""{"y":[true,null],"x":1}""")
    check a.root == b.root, true

  block pointer:
    var t = parseJsonLimited("""{"a":[10,20]}""")
    check getInt(at(t.root, "/a/1")), 20
    check kind(at(t.root, "/a/9")), JNull

  block duplicate_keys:
    var top = parseJsonLimited("""{"a":1,"a":2}""")
    check hasError(top), true
    check errorMsg(top), "duplicate object key"

    var nested = parseJsonLimited("""{"a":{"b":1,"b":2}}""")
    check hasError(nested), true

    var inArray = parseJsonLimited("""[{"a":1},{"a":1,"a":2}]""")
    check hasError(inArray), true

    var escaped = parseJsonLimited("""{"a":1,"\u0061":2}""")
    check hasError(escaped), true

    var caseDiff = parseJsonLimited("""{"a":1,"A":2}""")
    check hasError(caseDiff), false

    var optedOut = parseJsonLimited("""{"a":1,"a":2}""",
                                    rejectDuplicateKeys = false)
    check hasError(optedOut), false
    check len(optedOut.root), 2

  echo "jot core tests passed"

try: main()
except ErrorCode as e: echo "unexpected ", e