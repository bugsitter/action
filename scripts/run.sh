#!/usr/bin/env bash
# Runs `bugsitter run`, then writes the job summary and the step's outputs.
# Always exits 0: the action's last step fails the job with the run's exit code,
# after the report has been kept.
set -u

args=(run --project "${PROJECT:-.}")
[ -n "${ENV_NAME:-}" ] && args+=(--env "$ENV_NAME")
[ -n "${URL:-}" ] && args+=(--url "$URL")
[ -n "${GREP:-}" ] && args+=(--grep "$GREP")
[ -n "${TAGS:-}" ] && args+=(--tags "$TAGS")
[ -n "${PARALLEL:-}" ] && args+=(--parallel "$PARALLEL")
[ "${AI:-false}" = true ] || args+=(--no-ai)
[ "${STRICT:-true}" = true ] && args+=(--strict)
[ -n "${BUGSITTER_CLOUD_TOKEN:-}" ] && args+=(--upload)
if [ -n "${ARGS:-}" ]; then
  read -r -a extra <<< "$ARGS"
  args+=("${extra[@]}")
fi

runs=""
for d in "${PROJECT:-.}/bugsitter/runs" "${PROJECT:-.}/.bugsitter/runs"; do
  [ -d "$(dirname "$d")" ] && { runs="$d"; break; }
done
[ -n "$runs" ] || echo "::warning title=Bugsitter::No bugsitter/ folder in '${PROJECT:-.}'. Set 'project' to the folder that holds it."
marker="${RUNNER_TEMP:-/tmp}/bugsitter-run-start"
touch "$marker"

echo "bugsitter ${args[*]}"
bugsitter "${args[@]}"
code=$?
echo "exit=$code" >> "$GITHUB_OUTPUT"

# The run this step made: the newest folder under runs/ with a summary newer than the marker.
folder=""
if [ -n "$runs" ] && [ -d "$runs" ]; then
  while IFS= read -r d; do
    if [ -f "$d/summary.json" ] && [ "$d/summary.json" -nt "$marker" ]; then folder="${d%/}"; break; fi
  done < <(ls -1td "$runs"/*/ 2>/dev/null)
fi
if [ -z "$folder" ]; then
  {
    echo "### Bugsitter"
    echo
    if [ "$code" = 0 ]; then echo "No checks ran: none matched (check \`grep\`, \`tags\` and \`args\`), or the site has none yet."
    else echo "The run ended before it had results (exit code $code). Its log is in the step **Run the checks**."; fi
  } >> "$GITHUB_STEP_SUMMARY"
  exit 0
fi
echo "folder=$folder" >> "$GITHUB_OUTPUT"

count() { jq -r ".counts.$1 // 0" "$folder/summary.json"; }
pass=$(count pass); fail=$(count fail); blocked=$(count blocked); inconclusive=$(count inconclusive)
unfinished=$((blocked + inconclusive)); total=$((pass + fail + unfinished))
cloud=""
[ -f "$folder/cloud.json" ] && cloud=$(jq -r '.url // empty' "$folder/cloud.json")
{
  echo "passed=$pass"
  echo "failed=$fail"
  echo "unfinished=$unfinished"
  echo "total=$total"
  echo "cloud-url=$cloud"
} >> "$GITHUB_OUTPUT"

base=$(jq -r '.baseUrl // empty' "$folder/summary.json")
if [ "$fail" -gt 0 ]; then head="❌ $fail of $total checks look broken"
elif [ "$unfinished" -gt 0 ]; then head="⚠️ $pass of $total checks work; $unfinished couldn't be finished"
else head="✅ All $total checks work"; fi
{
  echo "### Bugsitter: $head"
  echo
  [ -n "$base" ] && echo "Site: $base"
  echo
  echo "| Works | Looks broken | Couldn't finish | Not sure |"
  echo "|---:|---:|---:|---:|"
  echo "| $pass | $fail | $blocked | $inconclusive |"
  echo
  if [ $((fail + unfinished)) -gt 0 ]; then
    echo "| Check | Result | Why |"
    echo "|---|---|---|"
    jq -r '
      def cell: tostring | gsub("[\r\n]+"; " ") | gsub("\\|"; "\\|") | if length > 300 then .[0:300] + "…" else . end;
      .scenarios[] | select(.verdict != "pass") |
      "| \(.feature) › \(.name | cell) | \({"fail":"looks broken","blocked":"couldn’t finish","inconclusive":"not sure"}[.verdict] // .verdict) | \(.reason // "" | cell) |"
    ' "$folder/summary.json"
    echo
  fi
  [ -n "$cloud" ] && echo "**[Open this run on Bugsitter Cloud]($cloud)**" && echo
  echo "The full report is in the run's artifact (report.html)."
} >> "$GITHUB_STEP_SUMMARY"
exit 0
