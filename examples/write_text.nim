## Writing JSON text without building a tree.
##
## `JsonWriter` keeps one string and a stack of container states. It is the
## cheap path for logs, responses and files; commas and escaping are decided
## by the writer, never by the caller.

import std/[json, opt, syncio]
import jot/write

type
  Event = object
    id: int
    kind: string
    ok: bool
    latencyMs: float
    tags: seq[string]
    note: Opt[string]

let event = Event(
  id: 7,
  kind: "job.done",
  ok: true,
  latencyMs: 12.5,
  tags: @["nightly", "eu-west"],
  note: none[string](),
)

# writeJson(value) creates a JsonWriter, walks the object field by field and
# returns the text. Field order is declaration order; seqs become arrays and
# none becomes null.
echo writeJson(event)

# The manual form is for shapes assembled incrementally. The writer owns the
# punctuation: key() adds the comma between members, put() adds commas between
# array elements, and put() escapes strings. Never write { } [ ] , : or escapes
# by hand.
var w = initJsonWriter()
objectStart(w)
key(w, "service")                   # starts one member: "service":
put(w, "billing")                   # value for that member
key(w, "quote")
put(w, "line \"one\"\nline two")    # escaping is the writer's job
key(w, "attempts")
arrayStart(w)                       # the array is the value of "attempts"
put(w, 1)
put(w, 2)
arrayEnd(w)
objectEnd(w)
echo finish(w)                      # asserts every container is closed