import std/syncio
import jot/codec

type NotAnObject = int

deriveJson(NotAnObject)

echo "unreachable"