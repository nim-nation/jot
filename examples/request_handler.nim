## A small handler: validate an untrusted request, decode it, build a reply.
##
## The pattern is parse with a small depth budget, read with DOM helpers, then
## encode the answer with the builder. No input shape is assumed.

import std/[json, opt, syncio]
import jot/build
import jot/parse
import jot/dom
import jot/codec

type
  NewOrder = object
    sku: string
    qty: int
    coupon: Opt[string]

deriveJson(NewOrder)

proc replyError(msg: string): string =
  let b = initJsonBuilder()
  objectStart(b)
  field(b, "ok"): put(b, false)
  field(b, "error"): put(b, msg)
  objectEnd(b)
  result = $finish(b)

proc handle(body: string): string {.raises.} =
  var tree = parseJsonLimited(body, maxDepth = 16)
  if hasError(tree):
    return replyError("invalid json: " & errorMsg(tree))

  let req = tree.root
  if kind(req) != JObject or kind(req{"sku"}) != JString:
    return replyError("sku is required")

  var c = tree.root
  var opts = JsonOptions(allowExtraKeys: true, allowMissingKeys: true)
  let order = fromJson(c, NewOrder, opts)
  if order.qty <= 0:
    return replyError("qty must be positive")

  let b = initJsonBuilder()
  objectStart(b)
  field(b, "ok"): put(b, true)
  field(b, "order"):
    objectStart(b)
    field(b, "sku"): put(b, order.sku)
    field(b, "qty"): put(b, order.qty)
    field(b, "coupon"):
      if isSome(order.coupon):
        put(b, getOrQuit(order.coupon))
      else:
        putNull(b)
    objectEnd(b)
  objectEnd(b)
  result = $finish(b)

proc main() {.raises.} =
  echo handle("""{"sku":"A-1","qty":2,"coupon":"WELCOME"}""")
  echo handle("""{"sku":"A-1","qty":-1}""")
  echo handle("""{"qty":2}""")
  echo handle("""{"sku": "A-1", """)
  echo handle("""not json""")

try: main()
except ErrorCode as e: echo "unexpected ", e