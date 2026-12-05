## jot umbrella.
##
## `import jot` gives you the two compile-time constructors:
##
## - `%*{"a": 1}` / `%*[...]`
## - `json"""..."""`
##
## `$` on the resulting `JsonNode` is included, so a built document can be
## printed without another import. Use this module when the document has a
## fixed shape and its keys are known at compile time.
##
## Everything else is opt-in, so the import does not drag the parser, the
## writer or the codecs into a module that only builds a small document:
##
## - `import jot/parse`  -> parseJsonLimited, parseFileLimited
## - `import jot/build`  -> JsonBuilder
## - `import jot/dom`    -> $, {}, ==, at, pretty, elem
## - `import jot/write`  -> JsonWriter, writeJson
## - `import jot/codec`  -> deriveJson, parseJsonAs

import jot/percent
import jot/literal
import jot/render

export percent
export literal
export render