#!/bin/bash
# Runs on GitHub's Linux machine, from .github/workflows/news-inbox.yml, never
# by hand. Publishes what the remote news editor's page reads (decisions.md
# D356) on the `news-data` branch, which holds nothing else:
# - coverage.json, from tools/news_inbox/export_page_data.gd;
# - results/<request id>.json, for a batch, what happened to each line.
# The result goes first, so the page hears about a batch even if the export
# then fails.

set -u
GODOT="$HOME/godot/$GODOT_BIN"
WORK=/tmp/work
DATA=/tmp/news-data

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

if git fetch --quiet origin "+refs/heads/$DATA_BRANCH:refs/remotes/origin/$DATA_BRANCH" 2> /dev/null; then
	git worktree add --quiet "$DATA" "origin/$DATA_BRANCH"
	git -C "$DATA" checkout --quiet -B "$DATA_BRANCH"
else
	git worktree add --quiet --detach "$DATA"
	git -C "$DATA" checkout --quiet --orphan "$DATA_BRANCH"
	git -C "$DATA" rm -rf --quiet .
fi

if [ -n "${REQUEST_ID:-}" ] && [[ "$REQUEST_ID" =~ ^[A-Za-z0-9-]{1,64}$ ]]; then
	mkdir -p "$DATA/results"
	if [ -f "$WORK/batch_result.json" ]; then
		cp "$WORK/batch_result.json" "$DATA/results/$REQUEST_ID.json"
	else
		jq -n --arg id "$REQUEST_ID" \
			'{request_id: $id, ok: false, commit: "", message: "The batch stopped before it began. See the run on GitHub.", lines: []}' \
			> "$DATA/results/$REQUEST_ID.json"
	fi
fi

# The checkout of main, as committed: lines that failed left nothing behind.
git reset --quiet --hard HEAD
"$GODOT" --headless --path . --script res://tools/news_inbox/export_page_data.gd -- "$DATA/coverage.json"

git -C "$DATA" add -A
if git -C "$DATA" diff --cached --quiet; then
	echo "Nothing new to publish."
	exit 0
fi
git -C "$DATA" commit --quiet -m "Page data for $(git rev-parse --short HEAD)"
git -C "$DATA" push --quiet origin "HEAD:$DATA_BRANCH"
echo "Published."
