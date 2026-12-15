#!/bin/sh
# Waits until WAIT_FOR answers (any HTTP status), for up to TIMEOUT seconds.
set -u
[ -n "${WAIT_FOR:-}" ] || { echo "::error title=Bugsitter::'start' needs 'url' or 'wait-for': the address to wait for."; exit 1; }
deadline=$(( $(date +%s) + ${TIMEOUT:-120} ))
while :; do
  if curl -s -o /dev/null --max-time 5 "$WAIT_FOR"; then
    echo "$WAIT_FOR answers."
    exit 0
  fi
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "::error title=Bugsitter::$WAIT_FOR didn't answer within ${TIMEOUT:-120} seconds."
    [ -f "${RUNNER_TEMP:-/tmp}/bugsitter-start.log" ] && tail -n 50 "${RUNNER_TEMP:-/tmp}/bugsitter-start.log"
    exit 1
  fi
  sleep 1
done
