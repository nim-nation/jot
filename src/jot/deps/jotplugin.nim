## The jot NIF plugin. One binary serves every jot template; `pluginName`
## selects the transform.
##
## Input is the NIF tree of the template call. Output is the replacement tree
## that the compiler splices back in.
##
## Every transform is total: a problem in the argument becomes an `errorTree`
## with the offending node attached, so the compiler reports it at the source
## position instead of the plugin crashing.

import plugins, nimparser
import std/json
import std/[tables, strutils]

const
  JotPluginMaxBytes = 256 * 1024
    ## Largest JSON text `json"..."` will expand at compile time. Bigger
    ## literals are parsed at runtime instead; the plugin's job is to keep
    ## compile times and generated trees small.
  JotPluginMaxDepth = 128
    ## Deepest literal `json"..."` will expand. Deliberately below the runtime
    ## default: a compile-time expansion also has to survive sem and codegen.

type
  EmitCtx = object
    builder: SymId
    err: string

proc call0(dest: var NifBuilder; name: string; info: LineInfo; b: SymId) =
  dest.withTree CallX, info:
    dest.addIdent name
    dest.addSymUse b, info

proc call1(dest: var NifBuilder; name: string; info: LineInfo; b: SymId;
           arg: NifCursor) =
  var arg = arg
  dest.withTree CallX, info:
    dest.addIdent name
    dest.addSymUse b, info
    dest.takeTree arg

proc callStr(dest: var NifBuilder; name: string; b: SymId; s: string) =
  dest.withTree CallX, NoLineInfo:
    dest.addIdent name
    dest.addSymUse b, NoLineInfo
    dest.addStrLit s

proc callInt(dest: var NifBuilder; name: string; b: SymId; i: int64) =
  dest.withTree CallX, NoLineInfo:
    dest.addIdent name
    dest.addSymUse b, NoLineInfo
    dest.addIntLit i

proc callFloat(dest: var NifBuilder; name: string; b: SymId; f: float64) =
  dest.withTree CallX, NoLineInfo:
    dest.addIdent name
    dest.addSymUse b, NoLineInfo
    dest.addFloatLit f

proc callBool(dest: var NifBuilder; name: string; b: SymId; v: bool) =
  dest.withTree CallX, NoLineInfo:
    dest.addIdent name
    dest.addSymUse b, NoLineInfo
    if v:
      dest.withTree TrueX, NoLineInfo:
        discard
    else:
      dest.withTree FalseX, NoLineInfo:
        discard

proc setErr(ctx: var EmitCtx; msg: string) =
  if ctx.err.len == 0:
    ctx.err = msg

proc emitValue(dest: var NifBuilder; ctx: var EmitCtx; n: NifCursor) =
  var n = n
  case n.exprKind
  of TabconstrX, CurlyX:
    dest.call0("objectStart", n.info, ctx.builder)
    var seen: seq[string] = @[]
    var c = n
    c.into:
      while c.hasMore:
        var kv = c
        var k = firstChild(kv)
        var v = k
        v.skip
        if k.kind != StrLit:
          ctx.setErr("%* object keys must be string literals")
        else:
          let key = k.stringValue
          if key in seen:
            ctx.setErr("%* object key repeated: \"" & key & "\"")
          else:
            seen.add key
            dest.withTree CallX, k.info:
              dest.addIdent "keyStart"
              dest.addSymUse ctx.builder, k.info
              dest.takeTree k
            emitValue(dest, ctx, v)
            dest.call0("keyEnd", v.info, ctx.builder)
        c.skip
    dest.call0("objectEnd", n.info, ctx.builder)
  of BracketX, TupX:
    dest.call0("arrayStart", n.info, ctx.builder)
    var c = n
    c.into:
      while c.hasMore:
        emitValue(dest, ctx, c)
        c.skip
    dest.call0("arrayEnd", n.info, ctx.builder)
  of NilX:
    dest.call0("putNull", n.info, ctx.builder)
  else:
    dest.call1("put", n.info, ctx.builder, n)

proc transformPercent(input: NifCursor): NifBuilder =
  var arg = callArgs(input)
  var ctx = EmitCtx(builder: genSym(), err: "")
  var emit = createTree()
  emitValue(emit, ctx, arg)
  if ctx.err.len > 0:
    return errorTree(ctx.err, arg)
  result = createTree()
  result.withTree BlockS, input.info:
    result.addDotToken()
    result.withTree StmtsS, input.info:
      result.withTree LetS, input.info:
        result.addSymDef ctx.builder, input.info
        result.addEmptyNode3(input.info)
        result.withTree CallX, input.info:
          result.addIdent "initJsonBuilder"
      result.addTree emit
      result.withTree CallX, input.info:
        result.addIdent "finish"
        result.addSymUse ctx.builder, input.info

proc tooDeep(n: JsonNode; depth, maxDepth: int): bool =
  if depth > maxDepth: return true
  case kind(n)
  of JArray:
    for el in items(n):
      if tooDeep(el, depth + 1, maxDepth): return true
  of JObject:
    for k, v in pairs(n):
      if tooDeep(v, depth + 1, maxDepth): return true
  else:
    discard
  result = false

proc emitJsonNode(dest: var NifBuilder; b: SymId; n: JsonNode) =
  case kind(n)
  of JObject:
    dest.call0("objectStart", NoLineInfo, b)
    for k, v in pairs(n):
      dest.callStr("keyStart", b, k)
      emitJsonNode(dest, b, v)
      dest.call0("keyEnd", NoLineInfo, b)
    dest.call0("objectEnd", NoLineInfo, b)
  of JArray:
    dest.call0("arrayStart", NoLineInfo, b)
    for el in items(n):
      emitJsonNode(dest, b, el)
    dest.call0("arrayEnd", NoLineInfo, b)
  of JString:
    dest.callStr("put", b, getStr(n))
  of JInt:
    dest.callInt("put", b, getInt(n))
  of JFloat:
    dest.callFloat("put", b, getFloat(n))
  of JBool:
    dest.callBool("put", b, getBool(n))
  of JNull:
    dest.call0("putNull", NoLineInfo, b)

proc transformJsonLit(input: NifCursor): NifBuilder =
  var arg = callArgs(input)
  while arg.kind == TagLit and (arg.exprKind == StaticX or arg.exprKind == SufX):
    arg = firstChild(arg)
  if arg.kind != StrLit:
    return errorTree("json requires a string literal", arg)
  let text = arg.stringValue
  if text.len > JotPluginMaxBytes:
    return errorTree("json literal is too large (" & $text.len &
                     " bytes); parse it at runtime", arg)
  var t = parseJson(text)
  if hasError(t):
    return errorTree("invalid JSON: " & errorMsg(t), arg)
  if tooDeep(t.root, 0, JotPluginMaxDepth):
    return errorTree("json literal is nested too deeply; parse it at runtime", arg)
  let b = genSym()
  result = createTree()
  result.withTree BlockS, input.info:
    result.addDotToken()
    result.withTree StmtsS, input.info:
      result.withTree LetS, input.info:
        result.addSymDef b, input.info
        result.addEmptyNode3(input.info)
        result.withTree CallX, input.info:
          result.addIdent "initJsonBuilder"
      emitJsonNode(result, b, t.root)
      result.withTree CallX, input.info:
        result.addIdent "finish"
        result.addSymUse b, input.info

proc copySubst(dest: var NifBuilder; n: var NifCursor;
               reps: var Table[string, NifCursor]) =
  ## Copy a parsed code template, replacing placeholder identifiers with the
  ## corresponding NIF subtrees.
  if n.kind == Ident and reps.hasKey(n.identText):
    var r = reps.getOrDefault(n.identText)
    dest.takeTree r
    inc n
  elif n.kind == TagLit:
    dest.openTree(n.tagText, n.info)
    n.into:
      while n.hasMore:
        copySubst(dest, n, reps)
    dest.closeTree()
  else:
    dest.takeTree n

proc parseRename(arg: NifCursor; renames: var Table[string, string];
                 err: var string) =
  ## `{"nimField": "jsonKey", ...}` for the second `deriveJson` argument.
  if arg.exprKind notin {TabconstrX, CurlyX}:
    err = "deriveJson rename must be a table constructor"
    return
  var c = arg
  c.into:
    while c.hasMore:
      var kv = c
      var k = firstChild(kv)
      var v = k
      v.skip
      if k.kind != StrLit or v.kind != StrLit:
        err = "deriveJson rename needs string keys and values"
      else:
        renames[k.stringValue] = v.stringValue
      c.skip

proc parseSkip(arg: NifCursor; skips: var seq[string]; err: var string) =
  ## `["field", ...]` for the third `deriveJson` argument.
  if arg.exprKind notin {BracketX, TupX}:
    err = "deriveJson skip must be an array constructor"
    return
  var c = arg
  c.into:
    while c.hasMore:
      if c.kind != StrLit:
        err = "deriveJson skip needs string entries"
      else:
        skips.add c.stringValue
      c.skip

proc transformDerive(input: NifCursor): NifBuilder =
  var args = callArgs(input)
  var target = args
  args.skip
  var renames = initTable[string, string]()
  var skips: seq[string] = @[]
  var optErr = ""
  # Omitted default arguments arrive as `(nil)`; skip both instead of
  # rejecting them.
  if args.hasMore:
    if args.exprKind != NilX:
      parseRename(args, renames, optErr)
      if optErr.len > 0: return errorTree(optErr, args)
    args.skip
  if args.hasMore:
    if args.exprKind != NilX:
      parseSkip(args, skips, optErr)
      if optErr.len > 0: return errorTree(optErr, args)
    args.skip
  if args.hasMore:
    return errorTree("deriveJson takes at most 3 arguments", args)
  while target.kind == TagLit and target.typeKind == TypedescT:
    target = firstChild(target)
  if target.kind != Symbol:
    return errorTree("deriveJson expects a type name", target)
  let sym = target.symId
  let defs = loadTypeDefinitions()
  let decl = findTypeDecl(defs, sym)
  if not decl.hasMore:
    return needTypes(sym)
  if isTypevarDecl(decl):
    return deferExpansion()
  let td = asTypeDecl(decl)
  if isGeneric(td):
    return deferExpansion()
  if td.body.typeKind != ObjectT:
    return errorTree("deriveJson only supports object types", target)
  let od = asObjectDecl(td.body)
  let typeName = symBasename(sym)
  var names: seq[string] = @[]       # Nim field names
  var jsonKeys: seq[string] = @[]    # keys in the document
  var types: seq[NifCursor] = @[]
  var defaults: seq[NifCursor] = @[]
  var unknownSkip: seq[string] = @[]
  for s in skips: unknownSkip.add s
  for f in fields(od):
    let nimName = symBasename(f.name.symId)
    if nimName in skips:
      unknownSkip.del unknownSkip.find(nimName)
      continue
    names.add nimName
    if renames.hasKey(nimName):
      jsonKeys.add renames.getOrDefault(nimName)
    else:
      jsonKeys.add nimName
    types.add f.typ
    defaults.add f.val
  if unknownSkip.len > 0:
    return errorTree("deriveJson skip names no field: " & unknownSkip[0], target)
  # toJson over the flat buffer.
  var code = "proc toJson*(t: var JsonTree; x: " & typeName & "; opts: JsonOptions) =\n"
  code.add "  t.buf.openTag JKObject.tagId\n"
  code.add "  if opts.typeFieldName.len > 0:\n"
  code.add "    t.buf.buildTree JKKv.tagId:\n"
  code.add "      t.buf.addStrLit opts.typeFieldName\n"
  code.add "      t.buf.addStrLit \"" & typeName & "\"\n"
  for i in 0..<names.len:
    code.add "  t.buf.buildTree JKKv.tagId:\n"
    code.add "    t.buf.addStrLit \"" & jsonKeys[i] & "\"\n"
    code.add "    toJson(t, x." & names[i] & ", opts)\n"
  code.add "  t.buf.closeTag()\n\n"
  # writeJson straight to text.
  code.add "proc writeJson*(w: var JsonWriter; x: " & typeName & "; opts: JsonOptions) =\n"
  code.add "  objectStart(w)\n"
  code.add "  if opts.typeFieldName.len > 0:\n"
  code.add "    key(w, opts.typeFieldName)\n"
  code.add "    put(w, \"" & typeName & "\")\n"
  for i in 0..<names.len:
    code.add "  key(w, \"" & jsonKeys[i] & "\")\n"
    code.add "  writeJson(w, x." & names[i] & ", opts)\n"
  code.add "  objectEnd(w)\n\n"
  # fromJson by key, one branch per field.
  code.add "proc fromJson*(c: var JsonNode; tt: typedesc[" & typeName &
           "]; opts: var JsonOptions): " & typeName & " {.raises.} =\n"
  code.add "  if kind(c) != JObject: jsonExpect(opts, c, \"object\")\n"
  code.add "  result = default(" & typeName & ")\n"
  for i in 0..<names.len:
    if defaults[i].kind != DotToken:
      code.add "  result." & names[i] & " = JotDefault" & $i & "\n"
    code.add "  var JotSeen" & $i & " = false\n"
  code.add "  c.c.into:\n"
  code.add "    while hasMore(c.c):\n"
  code.add "      c.c.into:\n"
  for i in 0..<names.len:
    code.add (if i == 0: "        if jsonKeyIs(c, \"" else: "        elif jsonKeyIs(c, \"")
    code.add jsonKeys[i] & "\"):\n"
    code.add "          inc c.c\n"
    code.add "          result." & names[i] & " = fromJson(c, JotType" & $i & ", opts)\n"
    code.add "          JotSeen" & $i & " = true\n"
  code.add "        elif opts.typeFieldName.len > 0 and jsonKeyIs(c, opts.typeFieldName):\n"
  code.add "          inc c.c\n"
  code.add "          skip c.c\n"
  code.add "        else:\n"
  code.add "          inc c.c\n"
  code.add "          if not opts.allowExtraKeys: jsonFail(opts, \"extra member\")\n"
  code.add "          skip c.c\n"
  for i in 0..<names.len:
    if defaults[i].kind == DotToken:
      code.add "  if not JotSeen" & $i &
               " and not opts.allowMissingKeys: jsonFail(opts, \"missing member: " &
               jsonKeys[i] & "\")\n"
  var parsed = parseStmt(code, input.info)
  var reps = initTable[string, NifCursor]()
  for i in 0..<names.len:
    reps["JotType" & $i] = types[i]
    if defaults[i].kind != DotToken:
      reps["JotDefault" & $i] = defaults[i]
  result = createTree()
  copySubst(result, parsed, reps)
var inp = loadPluginInput()
case pluginName(inp)
of "%*":
  saveTree transformPercent(inp)
of "json":
  saveTree transformJsonLit(inp)
of "deriveJson":
  saveTree transformDerive(inp)
else:
  saveTree errorTree("unknown jot plugin: " & pluginName(inp))