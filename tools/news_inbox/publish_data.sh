#!/bin/bash
# Runs on GitHub's Linux machine, in the News inbox workflow's `publish` job,
# never by hand. Puts what the remote news editor's page reads (decisions.md
# D356-D358) on the `news-data` branch, which holds nothing else:
# - coverage.json, written by the step before from main as committed; the
#   page's Coverage tab is also the coverage report (D366);
# - results/<request id>.json, for a batch, what happened to each line.
#
# Runs no Godot. It is the only step that is given the push credential
# ($GH_TOKEN), and it uses it only for its own fetch and push.

set -u
PAGE_DATA=/tmp/page-data
DATA=/tmp/news-data

auth=$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 -w0)
git_auth() {
	git -c "http.https://github.com/.extraheader=AUTHORIZATION: basic $auth" "$@"
}

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

if git_auth fetch --quiet origin "+refs/heads/$DATA_BRANCH:refs/remotes/origin/$DATA_BRANCH" 2> /dev/null; then
	git worktree add --quiet "$DATA" "origin/$DATA_BRANCH"
	git -C "$DATA" checkout --quiet -B "$DATA_BRANCH"
else
	git worktree add --quiet --detach "$DATA"
	git -C "$DATA" checkout --quiet --orphan "$DATA_BRANCH"
	git -C "$DATA" rm -rf --quiet .
fi

if [ -n "${REQUEST_ID:-}" ] && [[ "$REQUEST_ID" =~ ^[A-Za-z0-9-]{1,64}$ ]]; then
	mkdir -p "$DATA/results"
	if [ -f "$PAGE_DATA/batch_result.json" ] && jq -e '.lines | type == "array"' "$PAGE_DATA/batch_result.json" > /dev/null 2>&1; then
		cp "$PAGE_DATA/batch_result.json" "$DATA/results/$REQUEST_ID.json"
	else
		jq -n --arg id "$REQUEST_ID" \
			'{request_id: $id, ok: false, commit: "", message: "The batch stopped before it finished. See the run on GitHub.", lines: []}' \
			> "$DATA/results/$REQUEST_ID.json"
	fi
fi
if [ -f "$PAGE_DATA/coverage.json" ] && jq -e '.companies' "$PAGE_DATA/coverage.json" > /dev/null 2>&1; then
	cp "$PAGE_DATA/coverage.json" "$DATA/coverage.json"
else
	echo "No page data was written; the old coverage.json stays."
fi

# The report is no longer a page of its own (D366): take away the copy
# D362 left here, so it is not mistaken for a current one.
rm -f "$DATA/content_coverage.html"

git -C "$DATA" add -A
if git -C "$DATA" diff --cached --quiet; then
	echo "Nothing new to publish."
	exit 0
fi
git -C "$DATA" commit --quiet -m "Page data for $(git rev-parse --short HEAD)"
git_auth -C "$DATA" push --quiet origin "HEAD:refs/heads/$DATA_BRANCH" || { echo "Could not push the page data."; exit 1; }
echo "Published."
