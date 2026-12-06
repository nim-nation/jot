## Codecs for application types.
##
## `deriveJson` generates `toJson` / `fromJson` / `writeJson` overloads
## specialised to the object. It must run where the fields are visible.

import std/[json, opt, syncio]
import jot/codec
import jot/parse

type
  Role = enum user, admin
  User = object
    id: int
    name: string
    email: Opt[string]
    role: Role = Role.user

# No arguments: Nim field names become JSON keys.
deriveJson(User)

type
  Account = object
    id: int
    name: string
    email: Opt[string]

# Optional rename map and skip list, both checked against declared fields.
deriveJson(Account, {"name": "full_name"}, ["email"])

proc main() {.raises.} =
  let u = User(id: 1, name: "Ada", email: some("ada@example.com"),
               role: Role.admin)
  let text = writeJson(u)
  echo text
  var t = toJson(u)
  echo $t

  let back = parseJsonAs[User](text)
  echo "round trip: ", back.id, " ", back.name, " ", back.role, " ",
       back.email.get("none")

  let account = Account(id: 5, name: "ACME", email: some("x@acme.test"))
  echo writeJson(account)                  # email is not serialised
  let acc = parseJsonAs[Account]("""{"id":5,"full_name":"ACME"}""")
  echo "account: ", acc.id, " ", acc.name, " ", acc.email.isNone

  # Missing keys are an error by default. Nimony's ErrorCode carries no
  # message, so the codec reports the error kind only.
  var tree = parseJsonLimited("""{"id":2,"name":"Bob"}""")
  var opts = JsonOptions()
  try:
    discard fromJson(tree, User, opts)
    echo "missing: no error"
  except ErrorCode as e:
    echo "missing: ", e

  # Both relaxations can be enabled for a loose producer.
  var loose = parseJsonLimited("""{"id":2,"name":"Bob","tmux":true}""")
  var lc = loose.root
  var lo = JsonOptions(allowMissingKeys: true, allowExtraKeys: true)
  let relaxed = fromJson(lc, User, lo)
  echo "relaxed: ", relaxed.id, " ", relaxed.role, " ", relaxed.email.isNone

try: main()
except ErrorCode as e: echo "unexpected ", e