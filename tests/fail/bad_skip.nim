import std/syncio
import jot

type T = object
  a: int

deriveJson(T, nil, ["nope"])

echo "unreachable"