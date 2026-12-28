#!/bin/bash
# Shared by check_batch.sh and commit_batch.sh: puts the reason a line was not
# saved on the run's own page on GitHub, which otherwise shows only "Process
# completed with exit code 1" (decisions.md D460). GitHub reads an annotation
# from a line of output that starts with "::", and the page's summary from the
# file named in $GITHUB_STEP_SUMMARY.

# One line of plain printing characters: a message can hold something a request
# chose, and a new line in it could start a workflow command (D358).
one_line() { # text
	printf '%s' "$1" | tr '\n\r\t' '   ' | tr -cd '[:print:]'
}

annotate() { # error or warning, message
	printf '::%s title=News not saved::%s\n' "$1" "$(one_line "$2" | sed 's/%/%25/g')"
}

# Every line of the batch and what happened to it, as a code block, so nothing
# in a message is read as formatting.
summarize() { # message, file holding the lines as a JSON array
	local lines
	lines=$(jq -r '.[] | (if .ok then "Passed" else "Not saved" end) + ": " + .key + ": " + (.message | gsub("[\n\r`]"; " "))' "$2")
	printf '%s\n\n```\n%s\n```\n' "$(one_line "$1" | tr -d '`')" "$lines" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
}
