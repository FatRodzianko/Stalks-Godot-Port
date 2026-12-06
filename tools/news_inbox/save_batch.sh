#!/bin/bash
# Runs on GitHub's Linux machine, from .github/workflows/news-inbox.yml, never
# by hand. Writes every line in the batch in $REQUEST, checks each one, and
# commits the ones that pass to main in one commit (decisions.md D356, D357).
# Always leaves /tmp/work/batch_result.json for the page.
#
# $REQUEST is {"lines": [{"key": "<the page's name for it>", "request": {...}}]},
# each request as tools/news_inbox/news_request.gd reads it.
#
# Each line is written and checked on its own, on top of the lines before it
# that passed (git's index holds those). A line that fails is undone and
# reported, and the rest go on. If main moved while this ran (the owner
# pushed), the whole batch is written again on the new main and checked again,
# so what is committed is always what was checked.

set -u
GODOT="$HOME/godot/$GODOT_BIN"
WORK=/tmp/work
OUT="$WORK/batch_result.json"
LINES="$WORK/lines.json"
MAX_LINES=60
COMMIT=""
mkdir -p "$WORK"
echo '[]' > "$LINES"

finish() { # ok (true/false), message
	jq -n --arg id "$REQUEST_ID" --argjson ok "$1" --arg message "$2" --arg commit "$COMMIT" --slurpfile lines "$LINES" \
		'{request_id: $id, ok: $ok, commit: $commit, message: $message, lines: $lines[0]}' > "$OUT"
	echo "$2"
}

fail() { # message
	finish false "$1"
	exit 1
}

record() { # key, ok (true/false), news id, book, message
	jq --arg key "$1" --argjson ok "$2" --arg id "$3" --arg book "$4" --arg message "$5" \
		'. + [{key: $key, ok: $ok, id: $id, book: $book, message: $message}]' "$LINES" > "$LINES.tmp" && mv "$LINES.tmp" "$LINES"
	echo "$1: $5"
}

# The line's own result from apply_request.gd / verify_request.gd.
record_result() { # key, ok
	if [ -f "$WORK/result.json" ]; then
		record "$1" "$2" "$(jq -r '.id // ""' "$WORK/result.json")" "$(jq -r '.book // ""' "$WORK/result.json")" "$(jq -r '.message // ""' "$WORK/result.json")"
	else
		record "$1" false "" "" "Godot stopped before it reported on this line."
	fi
}

if [[ ! "$REQUEST_ID" =~ ^[A-Za-z0-9-]{1,64}$ ]]; then
	REQUEST_ID=""
	fail "The request id must be letters, digits and dashes."
fi
if ! printf '%s' "$REQUEST" | jq -e --argjson max "$MAX_LINES" \
	'.lines | type == "array" and length > 0 and length <= $max' > /dev/null 2>&1; then
	fail "The batch must be JSON holding 1 to $MAX_LINES lines."
fi
printf '%s' "$REQUEST" > "$WORK/batch.json"
count=$(jq '.lines | length' "$WORK/batch.json")

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

for attempt in 1 2 3; do
	echo '[]' > "$LINES"
	written=0
	ids=""
	for ((i = 0; i < count; i++)); do
		key=$(jq -r --argjson i "$i" '.lines[$i].key // "" | tostring' "$WORK/batch.json")
		rm -f "$WORK/result.json"
		if ! jq --argjson i "$i" --arg id "$REQUEST_ID" '.lines[$i].request + {request_id: $id}' \
			"$WORK/batch.json" > "$WORK/request.json" 2> /dev/null; then
			record "$key" false "" "" "This line is not a JSON object."
			continue
		fi
		if ! "$GODOT" --headless --path . --script res://tools/news_inbox/apply_request.gd -- "$WORK"; then
			git checkout --quiet -- .
			record_result "$key" false
			continue
		fi
		if ! "$GODOT" --headless --path . --script res://tools/news_inbox/verify_request.gd -- "$WORK"; then
			git checkout --quiet -- .
			record_result "$key" false
			continue
		fi
		# Exactly one news book may have changed since the lines before.
		changed=$(git diff --name-only)
		if [ "$(printf '%s\n' "$changed" | grep -c .)" -ne 1 ] || ! printf '%s' "$changed" | grep -qE '^src/data/news/[a-z_]+\.tres$'; then
			git checkout --quiet -- .
			record "$key" false "" "" "Writing this line changed something other than one news book."
			continue
		fi
		git add -- "$changed"
		record_result "$key" true
		written=$((written + 1))
		ids="$ids$(jq -r '.id' "$WORK/result.json")"$'\n'
	done

	if [ "$written" -eq 0 ]; then
		fail "No line passed its checks; nothing was committed."
	fi
	printf 'News (phone): %d line(s)\n\n%s' "$written" "$ids" > "$WORK/message.txt"
	git commit --quiet -F "$WORK/message.txt"
	if git push --quiet origin HEAD:main; then
		COMMIT=$(git rev-parse HEAD)
		if [ "$written" -eq "$count" ]; then
			finish true "Committed all $count line(s)."
			exit 0
		fi
		finish true "Committed $written of $count line(s). The others were not saved."
		exit 1
	fi
	echo "main moved while saving; writing the batch again on the new main."
	git fetch --quiet origin main
	git reset --quiet --hard origin/main
done
echo '[]' > "$LINES"
fail "main kept moving while saving; nothing was committed. Send again."
