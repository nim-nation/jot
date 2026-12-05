import std/syncio
import jot

type T = object
  a: int

deriveJson(T, ["a", "b"])

echo "unreachable"