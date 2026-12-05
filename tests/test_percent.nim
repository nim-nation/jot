import std/[json, syncio]
import jot
import jot/dom

let id = 7
let doc = %*{"a": 1, "b": [true, nil, "x"], "c": {"d": id}}
echo $doc

let inner = json"""{"k": 1}"""
let tags = @["x", "y"]
let nested = %*{"inner": inner, "tags": tags, "sub": %*{"deep": [1, 2]}}
echo $nested
echo nested{"inner"}{"k"}.getInt
echo nested{"sub"}{"deep"}.elem(1).getInt