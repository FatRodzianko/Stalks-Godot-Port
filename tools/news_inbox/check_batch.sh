#!/bin/bash
# Runs on GitHub's Linux machine, in the News inbox workflow's `check` job,
# never by hand. That job can read the repository and nothing more: it is the
# one that runs Godot on what the request asked for (decisions.md D356-D358).
#
# Writes every line of the batch in $REQUEST and checks each one, on top of the
# lines before it that passed (git's index holds those). A line that fails is
# undone and reported, and the rest go on. Only news and chat books are looked at
# and handed on: anything else that differs from main, such as the files Godot's
# import makes, is left behind when this machine is thrown away (D460).
# Commits nothing: it leaves, in /tmp/work/out, for the `commit` job:
# - batch.patch: the change the passing lines make, as a git patch;
# - base.txt: the commit of main it was checked on;
# - batch_result.json: what happened to each line.
#
# $REQUEST is {"lines": [{"key": "<the page's name for it>", "request": {...}}]},
# each request as tools/news_inbox/news_request.gd reads it.

set -u
. "$(dirname "$0")/run_page.sh"
GODOT="$HOME/godot/$GODOT_BIN"
WORK="${NEWS_WORK:-/tmp/work}"  # NEWS_WORK: only for test_check_batch.sh
OUT="$WORK/out"
LINES="$WORK/lines.json"
MAX_LINES=60
# The page's keys: add:<row>:<subject>:<cell>:<random> or edit:<id>, and for a
# chat reply chat:<strategy>:<topic>:<case>:<random> or chatedit:<id>.
KEY_PATTERN='^[a-z0-9:_-]{1,160}$'
mkdir -p "$OUT"
echo '[]' > "$LINES"
git rev-parse HEAD > "$OUT/base.txt"
: > "$OUT/batch.patch"

finish() { # message, and "error" when the run fails
	local refused
	jq -n --arg id "$REQUEST_ID" --arg message "$1" --slurpfile lines "$LINES" \
		'{request_id: $id, ok: false, commit: "", message: $message, lines: $lines[0]}' > "$OUT/batch_result.json"
	echo "$1"
	summarize "$1" "$LINES"
	refused=$(jq '[.[] | select(.ok | not)] | length' "$LINES")
	if [ "$refused" -gt 0 ]; then
		annotate "${2:-warning}" "$refused of $(jq length "$LINES") line(s) not saved. First reason: $(jq -r '[.[] | select(.ok | not)][0].message' "$LINES")"
	elif [ -n "${2:-}" ]; then
		annotate "$2" "$1"
	fi
}

fail() { # message
	finish "$1" error
	exit 1
}

record() { # key, ok (true/false), news id, book, message
	jq --arg key "$1" --argjson ok "$2" --arg id "$3" --arg book "$4" --arg message "$5" \
		'. + [{key: $key, ok: $ok, id: $id, book: $book, message: $message}]' "$LINES" > "$LINES.tmp" && mv "$LINES.tmp" "$LINES"
	# On one line, after a prefix: nothing a request chose can start a line of
	# the log, where "::" would be read as a workflow command (D358).
	printf 'line %s: %s\n' "$1" "$(one_line "$5")"
}

# The line's own result from apply_request.gd / verify_request.gd.
record_result() { # key, ok
	if [ -f "$WORK/result.json" ]; then
		record "$1" "$2" "$(jq -r '.id // ""' "$WORK/result.json")" "$(jq -r '.book // ""' "$WORK/result.json")" "$(jq -r '.message // ""' "$WORK/result.json")"
	else
		record "$1" false "" "" "Godot stopped before it reported on this line."
	fi
}

# Every section header the change adds to a book must be a plain news or chat
# block or a script from src/data/. Checked here as well as in NewsBookTextWriter, before the
# check step loads the book: Godot runs a GDScript section's code on load.
unsafe_headers() {
	git diff -U0 -- src/data/news src/data/chat | grep -E '^\+\[' | grep -vE \
		-e '^\+\[sub_resource type="Resource" id="[A-Za-z0-9_-]+"\]$' \
		-e '^\+\[ext_resource type="Script" uid="uid://[a-z0-9]+" path="res://src/data/[a-z_]+\.gd" id="[A-Za-z0-9_]+"\]$'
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

passed=0
for ((i = 0; i < count; i++)); do
	key=$(jq -r --argjson i "$i" '.lines[$i].key // "" | tostring' "$WORK/batch.json")
	if [[ ! "$key" =~ $KEY_PATTERN ]]; then
		record "invalid" false "" "" "This line's key is not one the page makes."
		continue
	fi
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
	if [ -n "$(unsafe_headers)" ]; then
		git checkout --quiet -- .
		record "$key" false "" "" "Refused: writing this line added a section that is not news or chat."
		continue
	fi
	if ! "$GODOT" --headless --path . --script res://tools/news_inbox/verify_request.gd -- "$WORK"; then
		git checkout --quiet -- .
		record_result "$key" false
		continue
	fi
	# Hand on the one book the line belongs in, and nothing else.
	book=$(jq -r '.book // ""' "$WORK/state.json")
	book="${book#res://}"
	if [[ ! "$book" =~ ^src/data/(news|chat)/[a-z_]+\.tres$ ]]; then
		git checkout --quiet -- .
		record "$key" false "" "" "The news tool did not say which news or chat book it wrote."
		continue
	fi
	if git diff --quiet -- "$book"; then
		record "$key" false "" "" "Nothing to save: this matches what is already in the game."
		continue
	fi
	git add -- "$book"
	record_result "$key" true
	passed=$((passed + 1))
done

git diff --cached --binary > "$OUT/batch.patch"
if [ "$passed" -eq 0 ]; then
	fail "No line passed its checks; nothing was committed."
fi
finish "$passed of $count line(s) passed their checks."
