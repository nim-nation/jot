import std/syncio
import jot

type NotAnObject = int

deriveJson(NotAnObject)

echo "unreachable"