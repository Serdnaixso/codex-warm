#!/usr/bin/env bash
# Cloud half of codex-warm (the PC half is ~/.local/bin/codex-warm): keeps a Codex 5-hour usage window
# running while the PC is off. When the window in state/next ends, sends Codex one tiny message
# (lightest model, low effort) and records the new window end.
# GitHub starts scheduled runs late (often 30-40 min), so runs come every 10 min and a run that finds the
# window ending within the next 50 min waits for it and pings on time (+90 s, after the PC's own +30 s
# ping, re-reading state/next first so the two never both ping).
# The login copy in the CODEX_AUTH secret has NO refresh token: this job can't renew the login (so it
# can never log the PC out), and it simply stops pinging if the PC hasn't uploaded a fresh copy lately.
set -euo pipefail
next=$(cat state/next 2>/dev/null || echo 0)
wait=$(( next + 90 - $(date +%s) ))
if [ "$wait" -gt 3000 ]; then
  echo "A window is running until $(date -ud "@$next" '+%F %H:%M UTC'); nothing to do."
  exit 0
fi
if [ "$wait" -gt 0 ]; then
  echo "The window ends at $(date -ud "@$next" '+%H:%M UTC'); waiting ${wait}s to ping on time."
  sleep "$wait"
  git pull -q --ff-only
  next=$(cat state/next 2>/dev/null || echo 0)
  if [ "$(date +%s)" -lt "$next" ]; then
    echo "The PC already started a new window (until $(date -ud "@$next" '+%H:%M UTC'))."
    exit 0
  fi
fi
now=$(date +%s)
left=$(CODEX_AUTH="$CODEX_AUTH" python3 -I -c '
import base64, json, os, time
t = json.loads(os.environ["CODEX_AUTH"])["tokens"]["access_token"].split(".")[1]
print(int(json.loads(base64.urlsafe_b64decode(t + "=="))["exp"] - time.time()))')
if [ "$left" -lt 900 ]; then
  echo "The login copy has expired; it is renewed the next time the PC runs codex-warm. Skipping."
  exit 0
fi
ver=rust-v0.179.0
sum=8b465d21c85547983e2b4c789f5c05075b746fcff7cd67455b65481c78c93e74
curl -fsSL -o codex.tgz "https://github.com/openai/codex/releases/download/$ver/codex-x86_64-unknown-linux-musl.tar.gz"
echo "$sum  codex.tgz" | sha256sum -c --quiet
tar -xzf codex.tgz && mv codex-x86_64-unknown-linux-musl codex
export CODEX_HOME="$RUNNER_TEMP/codex-home"
mkdir -m 700 -p "$CODEX_HOME"
( umask 077; printf '%s' "$CODEX_AUTH" > "$CODEX_HOME/auth.json" )
work=$(mktemp -d)
if ./codex exec --ignore-user-config --ephemeral --skip-git-repo-check -s read-only -C "$work" \
     -c approval_policy='"never"' -c model_reasoning_effort='"low"' -m gpt-6-luna "Reply with only: hi" </dev/null >/dev/null 2>&1; then
  next=$(( now + 300 * 60 ))
  echo "$next" > state/next
  echo "Pinged; window runs until $(date -ud "@$next" '+%F %H:%M UTC')."
  git config user.name codex-warm
  git config user.email codex-warm@users.noreply.github.com
  git commit -qm "window until $(date -ud "@$next" '+%F %H:%M UTC')" state/next
  git pull -q --rebase && git push -q
else
  echo "Ping failed."
  exit 1
fi
rm -rf "$CODEX_HOME"
