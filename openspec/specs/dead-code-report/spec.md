# dead-code-report Specification

## Purpose

Keeps Go code that only tests reach visible in CI.

## Requirements

### Requirement: CI reports unreachable Go code

CI SHALL report functions that no `main` can reach and that
`.deadcode-allow` doesn't list. A finding SHALL NOT fail the job. A broken run
SHALL fail it.

#### Scenario: A function only tests call

- **WHEN** a pull request adds a function that only a test calls
- **THEN** the report prints it and the job passes

#### Scenario: The tool can't run

- **WHEN** `deadcode` fails to build or run
- **THEN** the job fails
