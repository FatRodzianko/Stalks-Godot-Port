#!/bin/bash
# Runs on GitHub's Linux machine, in the News inbox workflow's `commit` job,
# never by hand. That job may push to main, so it runs no Godot and nothing the
# request chose: it reads the `check` job's patch as data, checks it again, and
# commits it (decisions.md D356-D358).
#
# Takes the `check` job's files in $IN (batch.patch, base.txt,
# batch_result.json) and always leaves /tmp/work/result/batch_result.json, the
# result the page reads, with the commit filled in when there is one.

set -u
. "$(dirname "$0")/run_page.sh"
IN="${IN:-/tmp/batch}"
WORK="${NEWS_WORK:-/tmp/work}"  # NEWS_WORK: only for test_check_batch.sh
OUT="$WORK/result"
RESULT="$OUT/batch_result.json"
mkdir -p "$OUT"

# Nothing committed: every line that passed its check is marked as not saved,
# with the reason, so the page puts it back on the ready list.
fail() { # message
	if [ -f "$RESULT" ]; then
		jq --arg message "$1" '.ok = false | .commit = "" | .message = $message
			| .lines |= map(if .ok then .ok = false | .message = $message else . end)' "$RESULT" > "$RESULT.tmp" \
			&& mv "$RESULT.tmp" "$RESULT"
	else
		jq -n --arg id "$REQUEST_ID" --arg message "$1" \
			'{request_id: $id, ok: false, commit: "", message: $message, lines: []}' > "$RESULT"
	fi
	echo "$1"
	annotate error "$1"
	exit 1
}

if [[ ! "$REQUEST_ID" =~ ^[A-Za-z0-9-]{1,64}$ ]]; then
	REQUEST_ID=""
	fail "The request id must be letters, digits and dashes."
fi
if [ ! -f "$IN/batch_result.json" ] || ! jq -e '.lines | type == "array"' "$IN/batch_result.json" > /dev/null 2>&1; then
	fail "The check stopped before it finished; nothing was committed. See the run on GitHub."
fi
jq --arg id "$REQUEST_ID" '.request_id = $id' "$IN/batch_result.json" > "$RESULT"
if [ ! -s "$IN/batch.patch" ]; then
	# The check job has already failed the run and said why.
	echo "Nothing passed; nothing to commit."
	exit 0
fi

# The patch must change existing news or chat books and nothing else: no new, deleted
# or renamed file, no mode change, no section that is not news.
if [ -n "$(git apply --summary "$IN/batch.patch")" ]; then
	fail "Refused: the change adds, removes or renames a file."
fi
if git apply --numstat "$IN/batch.patch" | cut -f3 | grep -vqE '^src/data/(news|chat)/[a-z_]+\.tres$'; then
	fail "Refused: the change touches a file that is not a news or chat book."
fi
if grep -E '^\+\[' "$IN/batch.patch" | grep -vE \
	-e '^\+\[sub_resource type="Resource" id="[A-Za-z0-9_-]+"\]$' \
	-e '^\+\[ext_resource type="Script" uid="uid://[a-z0-9]+" path="res://src/data/[a-z_]+\.gd" id="[A-Za-z0-9_]+"\]$' \
	| grep -q .; then
	fail "Refused: the change adds a section that is not news or chat."
fi

# Committed only on the main it was checked on, so what is committed is what
# was checked.
base=$(cat "$IN/base.txt")
if [[ ! "$base" =~ ^[0-9a-f]{40}$ ]]; then
	fail "The check did not say which commit it ran on."
fi
git fetch --quiet origin main || fail "Could not fetch main; nothing was committed."
if [ "$(git rev-parse origin/main)" != "$base" ]; then
	fail "main changed while the lines were checked; nothing was committed. Send again."
fi
git checkout --quiet --detach "$base" || fail "Could not check out the commit the lines were checked on."

git apply --index "$IN/batch.patch" || fail "The change did not apply; nothing was committed."
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
count=$(jq '[.lines[] | select(.ok)] | length' "$RESULT")
{
	printf 'News (phone): %d line(s)\n\n' "$count"
	jq -r '.lines[] | select(.ok) | "\(.id) (\(.book))"' "$RESULT"
} > "$WORK/message.txt"
git commit --quiet -F "$WORK/message.txt" || fail "The commit failed; nothing was committed."
commit=$(git rev-parse HEAD)
if [ "$commit" = "$base" ]; then
	fail "The commit failed; nothing was committed."
fi
git push --quiet origin "$commit:refs/heads/main" || fail "main changed while committing; nothing was committed. Send again."

total=$(jq '.lines | length' "$RESULT")
message="Committed $count of $total line(s)."
if [ "$count" -eq "$total" ]; then
	message="Committed all $total line(s)."
fi
jq --arg commit "$commit" --arg message "$message" '.ok = true | .commit = $commit | .message = $message' "$RESULT" > "$RESULT.tmp" \
	&& mv "$RESULT.tmp" "$RESULT"
echo "$message"
