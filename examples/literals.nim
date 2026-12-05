## Compile-time JSON: the shape is checked while the program is built.
##
## `%*` and `json"..."` are expanded by the jot NIF plugin. Values may be
## runtime expressions; object keys must be string literals and cannot repeat.

import std/[json, syncio]
import jot
import jot/dom

const DefaultRetries = 3

let service = "billing"
let retries = DefaultRetries + 1

let request = %*{
  "service": service,
  "retries": retries,
  "endpoints": ["/invoices", "/payments"],
  "flags": {"async": true, "trace": nil},
}

echo $request
echo request{"flags"}{"async"}.getBool

# A string literal is parsed and validated during compilation.
let schema = json"""{"type":"object","required":["id"]}"""
echo schema{"type"}.getStr
echo schema{"required"}.elem(0).getStr