import std/[json, syncio, opt]
import jot/codec
import jot/parse

type Role = enum user, admin
type User = object
  id: int
  name: string
  email: Opt[string]
  role: Role = Role.user

type Account = object
  id: int
  name: string
  email: Opt[string]

deriveJson(User)
deriveJson(Account, {"name": "full_name"}, ["email"])

proc main() {.raises.} =
  let u = User(id: 1, name: "Ada", email: some("a@b"), role: Role.admin)
  var t = toJson(u)
  echo $t
  echo writeJson(u)

  var parsed = parseJsonLimited($t)
  var c = parsed.root
  var opts = JsonOptions()
  let back = fromJson(c, User, opts)
  echo back.id, " ", back.name, " ", back.role, " ", back.email.get("?")

  var typed = JsonOptions(typeFieldName: "type")
  var tagged = toJson(u, typed)
  echo $tagged
  echo writeJson(u, typed)
  var tp = parseJsonLimited($tagged)
  var tc = tp.root
  echo "tagged back: ", fromJson(tc, User, typed).id

  let acc = Account(id: 5, name: "ACME", email: some("x@y"))
  echo writeJson(acc)
  let accBack = parseJsonAs[Account]("""{"id":5,"full_name":"ACME"}""")
  echo "account: ", accBack.id, " ", accBack.name, " ", accBack.email.isNone

  var direct = parseJsonAs[User]("""{"id":9,"name":"Z","email":null,"role":"admin"}""")
  echo "parseJsonAs: ", direct.id, " ", direct.role

  var missing = parseJsonLimited("""{"id":2,"name":"Bob"}""")
  var mc = missing.root
  var mo = JsonOptions()
  try:
    discard fromJson(mc, User, mo)
    echo "missing: no error"
  except ErrorCode:
    echo "missing: ", mo.readError

  var relaxed = parseJsonLimited("""{"id":2,"name":"Bob"}""")
  var rc = relaxed.root
  var ro = JsonOptions(allowMissingKeys: true)
  let r = fromJson(rc, User, ro)
  echo "relaxed: ", r.id, " ", r.role, " ", r.email.isNone

  var extra = parseJsonLimited("""{"id":3,"name":"C","email":null,"role":"user","x":1}""")
  var ec = extra.root
  var eo = JsonOptions()
  try:
    discard fromJson(ec, User, eo)
    echo "extra: no error"
  except ErrorCode:
    echo "extra: ", eo.readError

  var extraOk = parseJsonLimited("""{"id":3,"name":"C","email":null,"role":"user","x":1}""")
  var xc = extraOk.root
  var xo = JsonOptions(allowExtraKeys: true)
  let x = fromJson(xc, User, xo)
  echo "extraOk: ", x.id, " ", x.role

try: main()
except ErrorCode as e: echo "unexpected ", e