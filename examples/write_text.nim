## Writing JSON text without building a tree.
##
## `JsonWriter` keeps one string and a stack of container states. It is the
## cheap path for logs, responses and files; commas and escaping are decided
## by the writer, never by the caller.

import std/[json, opt, syncio]
import jot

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

# The generic writer covers objects, enums, seqs, Opt and JsonNode.
echo writeJson(event)

# Hand-written output: useful when the shape is assembled incrementally.
var w = initJsonWriter()
objectStart(w)
key(w, "service")
put(w, "billing")
key(w, "quote")
put(w, "line \"one\"\nline two")     # escaping is the writer's job
key(w, "attempts")
arrayStart(w)
put(w, 1)
put(w, 2)
arrayEnd(w)
objectEnd(w)
echo finish(w)