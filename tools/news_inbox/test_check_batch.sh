#!/bin/bash
# Tests check_batch.sh and commit_batch.sh (decisions.md D460). Run on GitHub's
# Linux machine by .github/workflows/news-tools-test.yml; needs git and jq.
#
# Makes its own small repository in a temporary folder, and uses a stand-in for
# Godot that writes what each test tells it to. So it tests what the scripts do
# with a change, not how the game writes a line: test_news_inbox.gd does that.

set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
TOP="$(mktemp -d)"
trap 'rm -rf "$TOP"' EXIT
export GIT_CONFIG_GLOBAL="$TOP/gitconfig" HOME="$TOP/home" GODOT_BIN=fake NEWS_WORK="$TOP/work" IN="$TOP/work/out"
export GITHUB_STEP_SUMMARY="$TOP/summary" REQUEST_ID=test-1
git config --global user.name test
git config --global user.email test@example.com
git config --global init.defaultBranch main
mkdir -p "$HOME/godot"

# The stand-in: runs the request's "write" when told to apply, and its "verify"
# when told to check.
cat > "$HOME/godot/fake" <<'GODOT'
#!/bin/bash
work="${!#}"
book=$(jq -r '.book' "$work/request.json")
result() { jq -n --argjson ok "$1" --arg message "$2" --arg book "$(basename "$book")" '{ok: $ok, id: "line_p1", book: $book, message: $message}' > "$work/result.json"; }
case "$*" in
	*apply_request*)
		jq -n --arg book "$book" '{book: $book}' > "$work/state.json"
		bash -c "$(jq -r '.write' "$work/request.json")"
		result true "Wrote." ;;
	*verify_request*)
		why=$(jq -r '.refuse // ""' "$work/request.json")
		if [ -n "$why" ]; then result false "$why"; exit 1; fi
		result true "Checked." ;;
esac
GODOT
chmod +x "$HOME/godot/fake"

failures=0
expect() { # what, wanted, got
	if [ "$2" = "$3" ]; then
		echo "  ok: $1"
	else
		echo "  FAILED: $1"; echo "    wanted: $2"; echo "    got:    $3"
		failures=$((failures + 1))
	fi
}
expect_has() { # what, wanted text, whole text
	case "$3" in *"$2"*) echo "  ok: $1" ;; *) expect "$1" "...$2..." "$3" ;; esac
}

start() { # test name: a fresh repository, as checked out
	echo "$1"
	rm -rf "$TOP/repo" "$TOP/origin" "$NEWS_WORK" "$GITHUB_STEP_SUMMARY"
	git init --quiet "$TOP/repo"
	cd "$TOP/repo" || exit 1
	mkdir -p src/data/news src/data/chat images
	for book in news/market news/news_inbox chat/value; do echo '[resource]' > "src/data/$book.tres"; done
	echo art > images/icon.png
	echo '[application]' > project.godot
	git add -A
	git commit --quiet -m start
	git clone --quiet --bare "$TOP/repo" "$TOP/origin"
	git remote add origin "$TOP/origin"
}
line() { # key, book, what to write, why the check refuses it
	jq -n --arg key "$1" --arg book "res://src/data/$2.tres" --arg write "$3" --arg refuse "${4:-}" \
		'{key: $key, request: {book: $book, write: $write, refuse: $refuse}}'
}
check() { # lines
	REQUEST=$(printf '%s\n' "$@" | jq -s '{lines: .}') bash "$HERE/check_batch.sh" > "$TOP/log" 2>&1
	code=$?
	LOG=$(cat "$TOP/log")
	HANDED=$(git apply --numstat "$IN/batch.patch" 2> /dev/null | cut -f3 | paste -sd' ')
	MESSAGE=$(jq -r '.lines[0].message // ""' "$IN/batch_result.json")
}
commit() { # as its own job: a clean checkout, and only the check job's files
	git reset --quiet --hard
	bash "$HERE/commit_batch.sh" > "$TOP/log" 2>&1
	code=$?
	LOG=$(cat "$TOP/log")
	ON_MAIN=$(git --git-dir="$TOP/origin" diff --name-only HEAD~1 HEAD 2> /dev/null | paste -sd' ')
}
INBOX='echo "text = \"new\"" >> src/data/news/news_inbox.tres'

start "Files Godot's import made or edited do not stop a line (the failure of 2026-12-28)"
echo made > images/icon.png.import
printf '\n[made_by_godot]\n' >> project.godot
check "$(line add:one news/news_inbox "$INBOX")"
expect "the line passes" 0 "$code"
expect "only its book is handed on" src/data/news/news_inbox.tres "$HANDED"
expect "nothing is reported on the run page" "" "$(grep '^::' "$TOP/log")"
commit
expect "it is committed" 0 "$code"
expect "only its book reaches main" src/data/news/news_inbox.tres "$ON_MAIN"

start "Anything else the tool touches is left behind"
check "$(line add:one news/news_inbox "$INBOX; echo x >> project.godot; echo x > stray.txt; echo x >> src/data/news/market.tres")"
expect "the line passes" 0 "$code"
expect "only its book is handed on" src/data/news/news_inbox.tres "$HANDED"

start "A script hidden in a news book is refused"
check "$(line add:one news/news_inbox "$INBOX; echo '[sub_resource type=\"GDScript\" id=\"x\"]' >> src/data/news/news_inbox.tres")"
expect "the run fails" 1 "$code"
expect "nothing is handed on" "" "$HANDED"
expect "it says why" "Refused: writing this line added a section that is not news or chat." "$MESSAGE"

start "A script hidden in a news book the line does not belong in is refused"
check "$(line add:one news/news_inbox "$INBOX; echo '[sub_resource type=\"GDScript\" id=\"x\"]' >> src/data/chat/value.tres")"
expect "the run fails" 1 "$code"
expect "nothing is handed on" "" "$HANDED"

start "A book outside the news and chat folders is refused"
check "$(line add:one companies/bank "$INBOX")"
expect "the run fails" 1 "$code"
expect "nothing is handed on" "" "$HANDED"

start "An edit that changes nothing says so"
check "$(line edit:one news/market true)"
expect "the run fails" 1 "$code"
expect "it says why" "Nothing to save: this matches what is already in the game." "$MESSAGE"

start "A refused line is named on the run page, and the rest are saved"
check "$(line add:one news/news_inbox "$INBOX" "100% wrong"$'\n'"::error::planted")" "$(line chat:two chat/value 'echo "text = \"hi\"" >> src/data/chat/value.tres')"
expect "the run passes" 0 "$code"
expect "only the good line's book is handed on" src/data/chat/value.tres "$HANDED"
expect "one warning, on one line, with the reason" "::warning title=News not saved::1 of 2 line(s) not saved. First reason: 100%25 wrong ::error::planted" "$(grep '^::warning' "$TOP/log")"
expect "nothing a request chose starts a line" "" "$(grep '^::error' "$TOP/log")"
expect_has "the summary lists the refused line" "Not saved: add:one: 100% wrong" "$(cat "$GITHUB_STEP_SUMMARY")"
expect_has "and the other" "Passed: chat:two: Checked." "$(cat "$GITHUB_STEP_SUMMARY")"

start "When nothing passes, the reason is given once"
check "$(line add:one news/news_inbox "$INBOX" "No good.")"
expect "the check fails" 1 "$code"
expect "the reason is an error on the run page" "::error title=News not saved::1 of 1 line(s) not saved. First reason: No good." "$(grep '^::' "$TOP/log")"
commit
expect "the commit step adds no second error" 0 "$code"
expect "nothing reaches main" "" "$ON_MAIN"

start "The commit step refuses any other file by itself"
check "$(line add:one news/news_inbox "$INBOX")"
git checkout --quiet HEAD -- .
echo x >> project.godot
git diff > "$IN/batch.patch"
git checkout --quiet -- .
commit
expect "it fails" 1 "$code"
expect "nothing reaches main" "" "$ON_MAIN"
expect "it says why on the run page" "::error title=News not saved::Refused: the change touches a file that is not a news or chat book." "$(grep '^::' "$TOP/log")"

echo
if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) FAILED."
	exit 1
fi
echo "All checks passed."
