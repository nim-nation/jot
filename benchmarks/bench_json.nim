## jot micro-benchmarks.
##
## Compares std/json and jot on the same work. Build with -d:release:
##
##   nimony c -d:release -r benchmarks/bench_json.nim
##
## Each case reports the median microseconds per operation over `Runs` rounds
## of `Iters` operations. The checksum is printed so the compiler cannot elide
## the work and so a silent correctness change is visible in the output.

import std/[json, monotimes, times, syncio, strutils]
import jot/[parse, build, write]

const
  Iters = 2000
  Runs = 7

proc median(xs: var seq[float]): float =
  for i in 1..<xs.len:
    var j = i
    while j > 0 and xs[j] < xs[j - 1]:
      let t = xs[j]
      xs[j] = xs[j - 1]
      xs[j - 1] = t
      dec j
  result = xs[xs.len div 2]

proc report(name: string; perOpMicros: float; sink: int) =
  echo name.alignLeft(30), perOpMicros.formatFloat(ffDecimal, 3),
       " us   checksum=", sink

proc runParse(doc: string; limited: bool): float =
  var samples: seq[float] = @[]
  var sink = 0
  for r in 0..<Runs:
    let t0 = getMonoTime()
    for i in 0..<Iters:
      if limited:
        var t = parseJsonLimited(doc)
        sink += len(t.root)
      else:
        var t = parseJson(doc)
        sink += len(t.root)
    let dt = getMonoTime() - t0
    samples.add float(dt.inNanoseconds) / (float(Iters) * 1000.0)
  report(if limited: "parse jot (limited)" else: "parse std/json",
         median(samples), sink)
  result = median(samples)

proc runBuild(): float =
  var samples: seq[float] = @[]
  var sink = 0
  for r in 0..<Runs:
    let t0 = getMonoTime()
    for i in 0..<Iters:
      let b = initJsonBuilder()
      objectStart(b)
      keyStart(b, "id"); put(b, i); keyEnd(b)
      keyStart(b, "name"); put(b, "user"); keyEnd(b)
      keyStart(b, "tags")
      arrayStart(b)
      put(b, "a")
      put(b, "b")
      arrayEnd(b)
      keyEnd(b)
      objectEnd(b)
      sink += len(finish(b))
    let dt = getMonoTime() - t0
    samples.add float(dt.inNanoseconds) / (float(Iters) * 1000.0)
  report("build (builder)", median(samples), sink)
  result = median(samples)

proc runWrite(): float =
  var samples: seq[float] = @[]
  var sink = 0
  for r in 0..<Runs:
    let t0 = getMonoTime()
    for i in 0..<Iters:
      let s = writeJson(i)
      sink += s.len
    let dt = getMonoTime() - t0
    samples.add float(dt.inNanoseconds) / (float(Iters) * 1000.0)
  report("writeJson(int)", median(samples), sink)
  result = median(samples)

proc buildDoc(): string =
  result = "{\"users\":["
  for i in 0..<50:
    if i > 0: result.add ','
    result.add "{\"id\":" & $i & ",\"name\":\"user" & $i &
               "\",\"tags\":[\"a\",\"b\"],\"active\":true}"
  result.add "]}"

proc main() =
  let doc = buildDoc()
  echo "jot benchmarks: ", Iters, " iterations x ", Runs, " runs"
  let std = runParse(doc, false)
  let jotP = runParse(doc, true)
  discard runBuild()
  discard runWrite()
  echo "parse overhead vs std/json: ",
       ((jotP / std - 1.0) * 100.0).formatFloat(ffDecimal, 1), "%"

main()