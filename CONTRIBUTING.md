# Contributing

## Toolchain

- Go 1.27+
- Docker, for the container/integration test layer (`testcontainers-go`)
  and for building the image
- [Bun](https://bun.sh) 1.3.14, for the documentation tooling (Biome,
  markdownlint, commitlint) — nothing here is a JavaScript project

```sh
go mod download
bun install
bun run prepare # installs the git hooks (lefthook)
```

## Building

```sh
go build ./cmd/forgejo-time-sync
docker build -t forgejo-time-sync .
```

## Testing

```sh
go test ./...               # unit tests, no Docker needed
go test -tags e2e ./e2e/...  # container/integration layer, needs Docker
go test -race -coverprofile=coverage.out ./... && go tool cover -html=coverage.out
```

The e2e suite boots a real Forgejo container and a
[Prism](https://stoplight.io/open-source/prism) mock server loaded with
Toggl's own vendored Focus (2.0) API OpenAPI spec — see
`e2e/testdata/focus-openapi.json` and `scripts/vendor-focus-spec.sh` for how
to refresh it. It does not call the real Toggl API.

## Linting

```sh
golangci-lint run ./...
golangci-lint fmt ./...   # gofumpt + goimports
docker run --rm -i hadolint/hadolint:v2.15.1@sha256:32dac94127fd60b7b7e3fbfc65e1383b9b5e25c9bfd7b8536de7a539fe68a12d < Dockerfile
docker build .             # hadolint reads the Dockerfile as text, this proves it builds
bun run format:check      # biome, markdown and yaml
bun run lint:md           # markdownlint
```

CI runs exactly these commands — see `.github/workflows/ci.yml`. The git
hooks in `lefthook.yml` split it. `pre-commit` formats and checks only the
staged files, so a commit passes or fails on its own content. `pre-push` runs
the whole-tree checks (`golangci-lint run`, tests, `docker build`) in
check mode, so a red pipeline should never be a surprise.

One tool pinned in several files has to agree with itself: Go in the
`Dockerfile`, `lefthook.yml` and the workflows, and golangci-lint in the hooks
and the action. Dependabot reads only some of them, so
`scripts/check-image-pins.sh` fails `pre-push` and CI's `image-pins` job when
they disagree. Bump the rest by hand when it does.

The audits are not in the hooks: a hook can't compare a branch with its base,
so it would fail on advisories already on `main` and push people to bypass it.
CI owns them. Its `govulncheck` and `bun-audit` jobs fail a pull request only
for advisories it adds over its base. To run them by hand, which lists
everything:

```sh
go run golang.org/x/vuln/cmd/govulncheck@v1.8.0 ./...
bun audit
```

What is already on `main` is tracked by `advisory-scan.yml`, which keeps one
open `Dependency advisories` issue and closes it when the audits are clean.
Nothing is ignored.

## Spec-driven development

[OpenSpec](https://github.com/Fission-AI/OpenSpec) tracks requirements
separately from code, under `openspec/`. `openspec/specs/` is the current
baseline — what the system does today. A change that isn't a typo fix or a
dependency bump starts as a proposal under `openspec/changes/<name>/`
(`proposal.md`, spec deltas, `tasks.md`), gets implemented against it, then
archives into `openspec/specs/` once it ships.

Claude Code sessions in this repo get the workflow as `/opsx:*` slash
commands (`.claude/commands/opsx/`); anyone else drives it with the
`openspec` CLI directly (`bunx @fission-ai/openspec@1.11.0 ...`, or
`bunx openspec ...` once installed as a devDependency).

## Dead code

[`deadcode`](https://pkg.go.dev/golang.org/x/tools/cmd/deadcode) reports
functions no `main` can reach, including exported ones. Tests don't count as
callers. It's pinned as a tool in `go.mod` and is report-only: CI runs
`scripts/deadcode-report`, which prints what's new and passes either way. It
runs for `linux`, the only OS a release builds for.

```sh
scripts/deadcode-report        # what's new, report-only
scripts/test-deadcode-report   # the report's own cases
```

`.deadcode-allow` lists the findings to keep quiet about, one `<package>
<function>` per line. Rewrite it with `scripts/deadcode-report --list`,
redirected into the file.

## Commits and branches

[Conventional Commits](https://www.conventionalcommits.org/), enforced by
commitlint on every commit message. One logical change per commit; one
feature per pull request. Work lands through a pull request — nothing gets
pushed straight to `main`.

## Releases

[release-please](https://github.com/googleapis/release-please) decides the
version from the Conventional Commits on `main`: `feat:` cuts a minor, `fix:` a
patch, a `BREAKING CHANGE:` footer a major, and a push of only `docs:`/`chore:`
releases nothing. Nobody picks a version by hand.

Each push to `main` runs `.github/workflows/release.yml`, which keeps a release
pull request open with the next version and the `CHANGELOG.md` entry. That pull
request auto-merges once the required checks pass
(`release-auto-merge.yml`). If `main` moves without changing the release notes,
the release workflow updates that pull request's branch. The merge tags
`vX.Y.Z`, creates the GitHub release, and builds and pushes the image to
`ghcr.io/alrayyes/forgejo-time-sync`, tagged with both the version and
`latest`. There's no goreleaser here since there's no binary artifact for it to
build. The image is the release artifact. The current version is in
`.release-please-manifest.json`.

Dependabot pull requests auto-merge the same way
(`dependabot-auto-merge.yml`), so a merged bump reaches the release workflow.

All three workflows use the `RELEASE_TOKEN` secret, a personal access token
that needs read and write on contents, pull requests and workflows.
