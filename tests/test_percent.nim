import std/[json, syncio]
import jot

let id = 7
let doc = %*{"a": 1, "b": [true, nil, "x"], "c": {"d": id}}
echo $doc

let inner = json"""{"k": 1}"""
let tags = @["x", "y"]
let nested = %*{"inner": inner, "tags": tags}
echo $nested
echo nested{"inner"}{"k"}.getInt