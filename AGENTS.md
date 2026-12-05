# jot — agent notes

- jot extends std/json; it does not replace it. The DOM is still JsonTree/JsonNode.
- jot.nim is the small umbrella: percent, literal and render only. Keep parse, dom, write and codec opt-in; do not re-export them from jot.
- All trees crossing the public API are depth-limited: JotMaxDepth (256) by default.
- `parseJsonLimited`/`parseFileLimited` reject duplicate object member names by
  default; the comparison is on the decoded key. `rejectDuplicateKeys = false`
  is only for trusted producers.
- The parser drives std/parsejson's token API; do not add a second JSON grammar.
- On any parse error the result is one (null "msg") tree, never a partial document.
- Builder and writer must keep their stacks balanced; unbalanced is an assertion.
- NIF plugins live under src/jot/deps. They emit calls to the runtime API, not raw nifcore details.
- Plugin limits are compile-time: JotPluginMaxBytes (256 KiB), JotPluginMaxDepth (128).
- Usage documentation lives in README.md and docs/guide.md; internals in docs/design.md. Update the guide when an API or an import boundary changes.
- Run tests with: NIMONY=~/Development/projects/nimony-src/bin/nimony ./ci/check.sh
