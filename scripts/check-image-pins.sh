#!/usr/bin/env sh
set -eu

# Fails when one image is pinned at two different versions in the repository. A
# bot bumps the copy it recognises and leaves the rest (Dependabot reads a
# Dockerfile, not lefthook.yml; and it only reads the directories it is told
# to), so the hooks end up testing against another release than CI and the
# shipped image use.
#
# Reads every `name:tag[@sha256:digest]` reference in the Dockerfiles, the
# workflows, the compose files and lefthook.yml, setup-go's `go-version`
# as a reference to golang and golangci-lint-action's `version` as one to
# golangci-lint. Per image name:
#   - the versions have to agree, to the precision the shorter one writes, so
#     golang:1.27-bookworm and golang:1.27.4-alpine agree and 1.27.2 does not;
#   - the same tag has to carry the same digest.
# Variants of one release (-bookworm, -alpine) may differ, since a job can build
# on another one.
#
# Takes the repository root as an optional argument, for the test's fixtures.

cd "${1:-$(dirname "$0")/..}"

files=$(
	{
		find . \( -name .git -o -name node_modules -o -name vendor -o -path ./openspec -o -path ./.claude \) -prune -o \
			\( -name 'Dockerfile*' -o -name 'compose*.y*ml' -o -name 'docker-compose*.y*ml' \) -type f -print
		find .github/workflows .forgejo/workflows -type f \( -name '*.yml' -o -name '*.yaml' \) 2>/dev/null || true
		if [ -f lefthook.yml ]; then echo lefthook.yml; fi
	} | sort -u
)
[ -n "$files" ] || exit 0

# A setup-go `go-version: "1.27.2"` is the same Go as the golang image, so it
# counts as a reference to one.
# shellcheck disable=SC2086
{
	grep -ohE '[a-z][a-z0-9./_-]*:[0-9v][A-Za-z0-9._-]*(@sha256:[0-9a-f]{64})?' $files |
		grep -E ':[^@]*\.|@sha256:' || true
	grep -ohE 'go-version: *"?[0-9]+\.[0-9]+(\.[0-9]+)?' $files |
		sed 's/go-version: *"*/golang:/' || true
	grep -h -A4 'golangci-lint-action' $files |
		grep -oE 'version: *"?v[0-9]+\.[0-9]+(\.[0-9]+)?' |
		sed 's/version: *"*/golangci\/golangci-lint:/' || true
} |
	sort -u |
	awk '
	{
		ref = $0
		digest = ""
		if (index(ref, "@") > 0) {
			digest = substr(ref, index(ref, "@") + 1)
			ref = substr(ref, 1, index(ref, "@") - 1)
		}
		name = substr(ref, 1, index(ref, ":") - 1)
		tag = substr(ref, index(ref, ":") + 1)
		version = tag
		sub(/^v/, "", version)
		sub(/-.*/, "", version)
		n[name]++
		v[name, n[name]] = version
		t[name, n[name]] = tag
		d[name, n[name]] = digest
		r[name, n[name]] = $0
	}
	END {
		for (name in n) {
			for (i = 1; i <= n[name]; i++) {
				for (j = i + 1; j <= n[name]; j++) {
					a = v[name, i]; b = v[name, j]
					same = (a == b) || index(b ".", a ".") == 1 || index(a ".", b ".") == 1
					bad = !same
					if (same && t[name, i] == t[name, j] && d[name, i] != d[name, j] && d[name, i] != "" && d[name, j] != "") bad = 1
					if (bad) {
						printf "error: %s is pinned at two versions:\n  %s\n  %s\n", name, r[name, i], r[name, j] > "/dev/stderr"
						fail = 1
					}
				}
			}
		}
		exit fail
	}'
