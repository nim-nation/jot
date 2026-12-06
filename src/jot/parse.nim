## Depth-limited JSON parsing.
##
## Tokenizing, escape decoding, number parsing and error messages come from
## `std/parsejson`; jot only owns the container stack, which is the part
## `maxDepth` bounds. `std/json`'s own parser hard-codes 1000 levels in a
## private constant, so a lower per-document limit has to sit above its token
## API rather than inside it.
##
## Use this module for any input that crosses a trust boundary. Every failure
## (syntax error, empty input, trailing text, too much nesting, duplicate
## object member names) produces one `(null "message")` tree instead of a
## partial document. Duplicate member names are rejected by default because a
## document with them has no single interoperable meaning; pass
## `rejectDuplicateKeys = false` only for a producer you control.

import std/[json, parsejson, streams, parseutils, assertions]
import nifcore          # TokenBuf operations used through JsonTree.buf
import jot/common

export parsejson

type
  ParseState = object
    ok: bool                  ## false once any structural error was seen
    msg: string               ## the first diagnostic
    rejectDuplicateKeys: bool ## object member names must be unique

proc fail(p: var JsonParser; s: var ParseState; err: JsonError) {.inline.} =
  ## Record the diagnostic of token `p` as the first error and stop.
  if s.ok:
    s.ok = false
    s.msg = errorMsgFor(p, err)

proc skipRest(p: var JsonParser) =
  ## After a structural error the parser cannot know where the broken
  ## container was meant to end, so the rest of the input is dropped. The
  ## document is abandoned as a whole (see `parseInto`).
  while p.tok != tkEof: discard getTok(p)

proc parseValue(p: var JsonParser; buf: var TokenBuf; depth, maxDepth: int;
                s: var ParseState)

proc parseObject(p: var JsonParser; buf: var TokenBuf; depth, maxDepth: int;
                 s: var ParseState) =
  buf.openTag JKObject.tagId
  discard getTok(p)
  var keys: seq[string] = @[]
  while p.tok != tkCurlyRi and p.tok != tkEof:
    if p.tok != tkString:
      fail(p, s, errStringExpected)
      break
    if s.rejectDuplicateKeys:
      var duplicate = false
      for k in keys:
        if k == p.a:
          duplicate = true
          break
      if duplicate:
        s.ok = false
        s.msg = "duplicate object key"
        break
      keys.add p.a
    buf.openTag JKKv.tagId
    buf.addStrLit p.a
    discard getTok(p)
    if p.tok != tkColon:
      fail(p, s, errColonExpected)
      break
    discard getTok(p)
    parseValue(p, buf, depth + 1, maxDepth, s)
    if not s.ok: break
    buf.closeTag()                    # close kv
    if p.tok != tkComma: break
    discard getTok(p)
  if s.ok:
    if p.tok == tkCurlyRi:
      discard getTok(p)
      buf.closeTag()
    elif p.tok == tkEof:
      fail(p, s, errCurlyRiExpected)
    else:
      fail(p, s, errCommaExpected)     # `{"a": 1 "b": 2}`
      skipRest(p)

proc parseArray(p: var JsonParser; buf: var TokenBuf; depth, maxDepth: int;
                s: var ParseState) =
  buf.openTag JKArray.tagId
  discard getTok(p)
  while p.tok != tkBracketRi and p.tok != tkEof:
    parseValue(p, buf, depth + 1, maxDepth, s)
    if not s.ok: break
    if p.tok != tkComma: break
    discard getTok(p)
  if s.ok:
    if p.tok == tkBracketRi:
      discard getTok(p)
      buf.closeTag()
    elif p.tok == tkEof:
      fail(p, s, errBracketRiExpected)
    else:
      fail(p, s, errCommaExpected)     # `[1 2]`
      skipRest(p)

proc parseValue(p: var JsonParser; buf: var TokenBuf; depth, maxDepth: int;
                s: var ParseState) =
  case p.tok
  of tkString:
    buf.addStrLit p.a
    discard getTok(p)
  of tkInt:
    var v: BiggestInt = 0
    if parseBiggestInt(p.a, v) > 0:
      buf.addIntLit int64(v)
    else:
      # Outside int64: the standard JSON fallback is a (lossy) float atom, so
      # one huge literal does not abort the whole document.
      var f: BiggestFloat = 0.0
      discard parseBiggestFloat(p.a, f)
      buf.addFloatLit float64(f)
    discard getTok(p)
  of tkFloat:
    var v: BiggestFloat = 0.0
    discard parseBiggestFloat(p.a, v)
    buf.addFloatLit float64(v)
    discard getTok(p)
  of tkTrue:
    buf.buildTree JKTrue.tagId:
      discard
    discard getTok(p)
  of tkFalse:
    buf.buildTree JKFalse.tagId:
      discard
    discard getTok(p)
  of tkNull:
    buf.buildTree JKNull.tagId:
      discard
    discard getTok(p)
  of tkCurlyLe, tkBracketLe:
    if depth >= maxDepth:
      # Do not recurse: the enclosing levels would each add a stack frame.
      # The whole document is abandoned instead (see `parseInto`).
      s.ok = false
      s.msg = "nesting too deep (maxDepth " & $maxDepth & ")"
      skipRest(p)
    elif p.tok == tkCurlyLe:
      parseObject(p, buf, depth, maxDepth, s)
    else:
      parseArray(p, buf, depth, maxDepth, s)
  else:
    fail(p, s, errExprExpected)
    discard getTok(p)

proc parseInto(stream: Stream; filename: string; maxDepth: int;
               rejectDuplicateKeys: bool): JsonTree =
  var p = default(JsonParser)
  open(p, stream, filename)
  discard getTok(p)
  var t = createJsonTree()
  var s = ParseState(ok: true, msg: "", rejectDuplicateKeys: rejectDuplicateKeys)
  parseValue(p, t.buf, 0, maxDepth, s)
  if s.ok and p.tok != tkEof:
    # Trailing input after the document (`[1] [2]`, `{} x`).
    fail(p, s, errEofExpected)
  if s.ok and t.buf.len == 0:
    s.ok = false
    s.msg = "unexpected end of input"
  close(p)
  if s.ok:
    result = move(t)
  else:
    result = errorTree(s.msg)

proc parseJsonLimited*(stream: Stream; filename = "";
                       maxDepth = JotMaxDepth;
                       rejectDuplicateKeys = true): JsonTree =
  ## Parse from a stream, refusing documents nested deeper than `maxDepth`.
  ## Duplicate object member names are rejected unless
  ## `rejectDuplicateKeys = false`. On any parse error the result is one
  ## `(null "message")` node; the diagnostic is available through
  ## `errorMsg(tree)`.
  result = parseInto(stream, filename, maxDepth, rejectDuplicateKeys)

proc parseJsonLimited*(buffer: string; filename = "input";
                       maxDepth = JotMaxDepth;
                       rejectDuplicateKeys = true): JsonTree =
  ## Parse a string. Duplicate object member names are rejected unless
  ## `rejectDuplicateKeys = false`. On failure the result is one
  ## `(null "message")` tree; use `hasError` and `errorMsg` to inspect it.
  result = parseInto(newStringStream(buffer), filename, maxDepth,
                     rejectDuplicateKeys)

proc parseFileLimited*(filename: string; maxDepth = JotMaxDepth;
                       rejectDuplicateKeys = true): JsonTree =
  ## Parse a file. An unreadable file gives a `(null "cannot open")` document.
  ## Duplicate object member names are rejected unless
  ## `rejectDuplicateKeys = false`.
  var fs = newFileStream(filename, fmRead)
  if fs == nil:
    result = errorTree(filename & " Error: cannot open file")
  else:
    result = parseInto(fs, filename, maxDepth, rejectDuplicateKeys)