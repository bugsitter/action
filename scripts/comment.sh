#!/usr/bin/env bash
# Writes the run's result as a comment on the pull request, and edits that same comment on later
# runs (found by a hidden marker). A token that can't comment (a pull request from a fork, or a
# workflow without `pull-requests: write`) leaves a notice instead of failing the job.
#   FOLDER, KEY, ARTIFACT_URL, GITHUB_TOKEN, and GitHub's own GITHUB_* variables.
set -u
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

pr=$(jq -r '.pull_request.number // empty' "$GITHUB_EVENT_PATH")
[ -n "$pr" ] || exit 0
sha=$(jq -r '.pull_request.head.sha // empty' "$GITHUB_EVENT_PATH")
sha=${sha:-$GITHUB_SHA}
summary="$FOLDER/summary.json"
api="${GITHUB_API_URL:-https://api.github.com}/repos/$GITHUB_REPOSITORY"
server="${GITHUB_SERVER_URL:-https://github.com}"
marker="<!-- bugsitter-action: $KEY -->"
cloud=""
[ -f "$FOLDER/cloud.json" ] && cloud=$(jq -r '.url // empty' "$FOLDER/cloud.json")
base=$(jq -r '.baseUrl // empty' "$summary")
env=$(jq -r '.env // empty' "$summary")
took=$(took "$summary")
run="$server/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"

body=$(
  echo "$marker"
  echo "### $(headline "$summary")"
  echo
  echo "| Bugsitter | |"
  echo "|---|---|"
  echo "| 🔨 Commit | $sha |"
  echo "| 🌐 Tested | ${base:-the site}${env:+ ($env)}${took:+ in $took} |"
  echo "| 📊 Checks | $(counts "$summary") |"
  reqs=$(requirements "$summary")
  [ -n "$reqs" ] && echo "| 📌 Requirements | $reqs |"
  [ -n "$cloud" ] && echo "| ☁️ Bugsitter Cloud | [Open this run]($cloud): each check's steps and screenshots |"
  if [ -n "${ARTIFACT_URL:-}" ]; then
    echo "| 📋 Report | [Run summary]($run) · [report.html (zip)]($ARTIFACT_URL) |"
  else
    echo "| 📋 Report | [Run summary]($run) |"
  fi
  list=$(unproven "$summary")
  [ -n "$list" ] && echo && echo "$list"
  table=$(problems "$summary")
  [ -n "$table" ] && echo && echo "$table"
  echo
  echo "<sub>[Bugsitter](https://bugsitter.com) replays the checks recorded on a Mac, without AI. Updated $(date -u '+%Y-%m-%d %H:%M') UTC by [bugsitter/action](https://github.com/bugsitter/action).</sub>"
)

call() { # method url [json] → prints the body, returns 0 on 2xx
  local out code
  out=$(mktemp)
  code=$(curl -sS -o "$out" -w '%{http_code}' -X "$1" "$2" \
    -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28" ${3:+-H "Content-Type: application/json" --data "$3"})
  cat "$out"; rm -f "$out"
  [ "${code:0:1}" = 2 ]
}

existing=""
for page in 1 2 3 4 5 6 7 8 9 10; do
  list=$(call GET "$api/issues/$pr/comments?per_page=100&page=$page") || break
  existing=$(jq -r --arg m "$marker" '[.[] | select(.body | startswith($m))][0].id // empty' <<< "$list")
  [ -n "$existing" ] && break
  [ "$(jq length <<< "$list")" -lt 100 ] && break
done

json=$(jq -n --arg b "$body" '{body: $b}')
if [ -n "$existing" ]; then
  result=$(call PATCH "$api/issues/comments/$existing" "$json") && { echo "Updated the comment on pull request #$pr."; exit 0; }
else
  result=$(call POST "$api/issues/$pr/comments" "$json") && { echo "Commented on pull request #$pr."; exit 0; }
fi
why=$(jq -r '.message // empty' <<< "$result" 2>/dev/null)
echo "::notice title=Bugsitter::Couldn't comment on pull request #$pr (${why:-no access}). Give the workflow \`permissions: pull-requests: write\`; a pull request from a fork can't be commented on. The run's summary has the results."
exit 0
