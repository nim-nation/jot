import std/[json, syncio]
import jot

let doc = json"""{"a": [1, 2.5, true, null], "b": "x"}"""
echo $doc