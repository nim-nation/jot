# jot — agent notes

- jot extends std/json; it does not replace it. The DOM is still JsonTree/JsonNode.
- All trees crossing the public API are depth-limited: JotMaxDepth (256) by default.
- The parser drives std/parsejson's token API; do not add a second JSON grammar.
- On any parse error the result is one (null "msg") tree, never a partial document.
- Builder and writer must keep their stacks balanced; unbalanced is an assertion.
- NIF plugins live under src/jot/deps. They emit calls to the runtime API, not raw nifcore details.
- Plugin limits are compile-time: JotPluginMaxBytes (256 KiB), JotPluginMaxDepth (128).
- Run tests with: NIMONY=~/Development/projects/nimony-src/bin/nimony ./ci/check.sh
