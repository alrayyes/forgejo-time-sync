#!/usr/bin/env sh
# The coverage page is ReportGenerator's, not `go tool cover -html`'s, which
# opens on the first file with no total and a legend over its first line.
# The action stays pinned to a commit.
set -eu

cd "$(dirname "$0")/.."
workflow=.github/workflows/ci.yml
failed=0
fail() {
	echo "FAIL: $1"
	failed=1
}

if grep -q 'go tool cover -html' "$workflow"; then
	fail "$workflow still writes the stock go tool cover page"
fi
if ! grep -qE 'uses: danielpalme/ReportGenerator-GitHub-Action@[0-9a-f]{40} # ' "$workflow"; then
	fail "$workflow: want ReportGenerator-GitHub-Action pinned to a commit SHA"
fi
if ! grep -q 'reporttypes: Html_Light' "$workflow"; then
	fail "$workflow: want 'reporttypes: Html_Light'"
fi
if ! grep -qE "grep .*viewport.* [^ ]*/index.html" "$workflow"; then
	fail "$workflow: want a step that checks the page has a viewport tag"
fi

exit "$failed"
