#!/usr/bin/env sh
set -eu

# Cases for scripts/check-image-pins.sh: one image pinned at two versions in the
# Dockerfiles, workflows, compose files and lefthook.yml. Each case builds a
# fixture tree. The last one reads the repository's own files, which is what
# fails when a bot has moved one copy and not the other.

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail=0
n=0

a="sha256:$(printf '%064d' 1)"
b="sha256:$(printf '%064d' 2)"

# case <name> <pass|fail> <Dockerfile line> <lefthook line> [workflow line]
case_() {
	n=$((n + 1))
	mkdir -p "$work/$n/.github/workflows"
	printf '%s\n' "$3" >"$work/$n/Dockerfile"
	printf '%s\n' "$4" >"$work/$n/lefthook.yml"
	printf '%s\n' "${5:-name: ci}" >"$work/$n/.github/workflows/ci.yml"
	if sh "$here/check-image-pins.sh" "$work/$n" >/dev/null 2>&1; then got=pass; else got=fail; fi
	if [ "$got" = "$2" ]; then
		echo "ok   $1"
	else
		echo "FAIL $1: expected $2, got $got"
		fail=1
	fi
}

case_ "the same pin twice" pass "FROM golang:1.27.4-bookworm@$a" "      golang:1.27.4-bookworm@$a"
case_ "a patch release behind" fail "FROM golang:1.27.4-bookworm@$a" "      golang:1.27.2-bookworm@$a"
case_ "a major version behind in a workflow" fail "FROM oven/bun:1.4.5-slim@$a" "name: x" "      image: oven/bun:1.3.14-alpine@$b"
case_ "another variant of the same release" pass "FROM golang:1.27.4-bookworm@$a" "      golang:1.27.4-alpine@$b"
case_ "a minor tag against a patch tag" pass "FROM golang:1.27.4-bookworm@$a" "      golang:1.27-bookworm@$b"
case_ "a minor tag behind" fail "FROM golang:1.27.4-bookworm@$a" "      golang:1.26-bookworm@$b"
case_ "one tag on two digests" fail "FROM hadolint/hadolint:v2.15.1@$a" "      hadolint/hadolint:v2.15.1@$b"
case_ "a digest on one side only" pass "FROM hadolint/hadolint:v2.15.1@$a" "      hadolint/hadolint:v2.15.1"
case_ "a v-prefixed tag behind" fail "FROM golangci/golangci-lint:v2.15.0@$a" "      golangci/golangci-lint:v2.14.0"
case_ "different images never compare" pass "FROM golang:1.27.4-bookworm@$a" "      node:24.19.0-alpine@$b"
case_ "setup-go behind the Go image" fail "FROM golang:1.27.4-bookworm@$a" "name: x" '        go-version: "1.27.2"'
case_ "setup-go on the Go image's release" pass "FROM golang:1.27.4-bookworm@$a" "name: x" '        go-version: "1.27.4"'
case_ "setup-go reading go.mod is not a pin" pass "FROM golang:1.27.4-bookworm@$a" "name: x" '        go-version-file: go.mod'
case_ "golangci-lint-action behind the hook's image" fail "FROM golang:1.27.4-bookworm@$a" "      golangci/golangci-lint:v2.15.0" "      - uses: golangci/golangci-lint-action@abc
        with:
          version: v2.14.0"
case_ "golangci-lint-action on the hook's image" pass "FROM golang:1.27.4-bookworm@$a" "      golangci/golangci-lint:v2.15.0" "      - uses: golangci/golangci-lint-action@abc
        with:
          version: v2.15.0"
case_ "a host and port is not an image" pass "FROM golang:1.27.4-bookworm@$a" "      url: localhost:8080 and 127.0.0.1:1314"

# Agent worktrees and other tools' trees hold older copies of the files. They are not this
# repository's pins.
mkdir -p "$work/wt/.claude/worktrees/old" "$work/wt/node_modules/pkg" "$work/wt/web/node_modules/pkg"
printf 'FROM golang:1.27.4-bookworm@%s\n' "$a" >"$work/wt/Dockerfile"
printf 'FROM golang:1.20.1-bookworm@%s\n' "$b" >"$work/wt/.claude/worktrees/old/Dockerfile"
printf 'FROM golang:1.20.1-bookworm@%s\n' "$b" >"$work/wt/web/node_modules/pkg/Dockerfile"
if sh "$here/check-image-pins.sh" "$work/wt" >/dev/null 2>&1; then
	echo "ok   .claude worktrees and nested node_modules are ignored"
else
	echo "FAIL .claude worktrees and nested node_modules are ignored"
	fail=1
fi

# The repository's own files.
if sh "$here/check-image-pins.sh" >/dev/null 2>&1; then
	echo "ok   the repository's own pins agree"
else
	echo "FAIL the repository's own pins disagree:"
	sh "$here/check-image-pins.sh" 2>&1 | sed 's/^/       /' || true
	fail=1
fi

exit "$fail"
