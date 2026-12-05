## Building a document from runtime values.
##
## The builder appends directly to std/json's token buffer: no text is parsed
## back and no intermediate DOM is allocated per level.

import std/[json, syncio]
import jot/build
import jot/dom

type
  Item = object
    sku: string
    qty: int
    price: float
    tags: seq[string]

let cart = @[
  Item(sku: "A-1", qty: 2, price: 9.5, tags: @["sale"]),
  Item(sku: "B-7", qty: 1, price: 42.0, tags: @[]),
]

proc main() =
  let b = initJsonBuilder()

  objectStart(b)
  field(b, "currency"): put(b, "EUR")
  field(b, "items"):
    arrayStart(b)
    for item in cart:
      objectStart(b)
      field(b, "sku"): put(b, item.sku)
      field(b, "qty"): put(b, item.qty)
      field(b, "price"): put(b, item.price)
      field(b, "tags"):
        arrayStart(b)
        for tag in item.tags: put(b, tag)
        arrayEnd(b)
      objectEnd(b)
    arrayEnd(b)
  field(b, "total"):
    var total = 0.0
    for item in cart: total += item.price * float(item.qty)
    put(b, total)
  objectEnd(b)

  let doc = finish(b)
  echo $doc
  echo pretty(doc)

main()