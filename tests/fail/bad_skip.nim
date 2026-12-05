import std/syncio
import jot/codec

type T = object
  a: int

deriveJson(T, nil, ["nope"])

echo "unreachable"