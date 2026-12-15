#!/usr/bin/env bash
# Shared by run.sh and comment.sh: what a run's summary.json says, as Markdown.

# headline <summary.json>: "✅ All 25 checks work", "❌ 2 of 25 checks look broken", …
headline() {
  jq -r '
    (.counts.pass // 0) as $p | (.counts.fail // 0) as $f |
    ((.counts.blocked // 0) + (.counts.inconclusive // 0)) as $u | ($p + $f + $u) as $t |
    if $f > 0 and $t == 1 then "❌ The check looks broken"
    elif $f > 0 then "❌ \($f) of \($t) checks \(if $f == 1 then "looks" else "look" end) broken"
    elif $u > 0 and $t == 1 then "⚠️ The check couldn’t be finished"
    elif $u > 0 then "⚠️ \($p) of \($t) checks work; \($u) couldn’t be finished"
    elif $t == 1 then "✅ The check works"
    else "✅ All \($t) checks work" end
  ' "$1"
}

# counts <summary.json>: "25 work · 0 look broken · 0 couldn't finish · 0 not sure"
counts() {
  jq -r '
    (.counts.pass // 0) as $p | (.counts.fail // 0) as $f |
    "\($p) \(if $p == 1 then "works" else "work" end) · \($f) \(if $f == 1 then "looks" else "look" end) broken · \(.counts.blocked // 0) couldn’t finish · \(.counts.inconclusive // 0) not sure"
  ' "$1"
}

# took <summary.json>: "1m 12s"
took() {
  jq -r '
    def t: sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
    if .startedAt and .finishedAt then
      ((.finishedAt | t) - (.startedAt | t)) as $s |
      if $s >= 60 then "\($s / 60 | floor)m \($s % 60)s" else "\($s)s" end
    else "" end
  ' "$1" 2>/dev/null
}

# problems <summary.json>: a table of the checks that didn't work, or nothing.
problems() {
  jq -r '
    def cell: tostring | gsub("[\r\n]+"; " ") | gsub("\\|"; "\\|") | if length > 300 then .[0:300] + "…" else . end;
    [.scenarios[]? | select(.verdict != "pass")] as $bad |
    if ($bad | length) == 0 then empty else
      "| Check | Result | Why |", "|---|---|---|",
      ($bad[] | "| \(.feature | cell) › \(.name | cell) | \({"fail":"looks broken","blocked":"couldn’t finish","inconclusive":"not sure"}[.verdict] // .verdict) | \(.reason // "" | cell) |")
    end
  ' "$1"
}

# requirements <summary.json>: "6 of 7 proven · breaks R5", or nothing when no check claims a
# requirement (their @R tags).
requirements() {
  jq -r '
    .requirementResults // empty | .results as $r |
    ([$r[] | select(.verdict == "pass")] | length) as $p |
    [$r[] | select(.verdict == "fail") | .id] as $broken |
    [$r[] | select(.verdict != "pass" and .verdict != "fail") | .id] as $unsure |
    "\($p) of \($r | length) proven"
      + (if ($broken | length) > 0 then " · breaks \($broken | join(", "))" else "" end)
      + (if ($unsure | length) > 0 then " · not sure: \($unsure | join(", "))" else "" end)
  ' "$1"
}

# unproven <summary.json>: the requirements not proven, one per line, or nothing.
unproven() {
  jq -r '
    def cell: tostring | gsub("[\r\n]+"; " ") | if length > 200 then .[0:200] + "…" else . end;
    .requirementResults.results[]? | select(.verdict != "pass") |
    "- \(if .verdict == "fail" then "❌ Breaks" else "⚠️ Not proven:" end) **\(.id)** \(.text | cell)"
  ' "$1"
}
