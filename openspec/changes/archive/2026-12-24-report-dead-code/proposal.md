# Report dead code

## Why

Code that only tests keep alive piles up unseen. See
[#162](https://github.com/alrayyes/forgejo-time-sync/issues/162) and
[`deadcode`](https://pkg.go.dev/golang.org/x/tools/cmd/deadcode).

## What Changes

- CI reports functions no `main` can reach, without failing on a finding.

## Capabilities

### New Capabilities

- `dead-code-report`: the report-only dead-code run in CI.

## Impact

CI, `go.mod` tools and the pre-push hook. No runtime change.
