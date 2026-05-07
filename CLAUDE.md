# pomodoro-mac

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `JonasMa/pomodoro-mac`, accessed via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Five canonical labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`), all using their default names. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context layout: one `CONTEXT.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

## Branch naming

Use the pattern: `{type}/issue-{number}-{description}`

Where type is one of:
- `feat` — new feature
- `fix` — bug fix
- `refactor` — code refactoring
- `docs` — documentation
- `test` — test additions or changes
- `perf` — performance improvements

Examples:
- `feat/issue-8-session-timer-duration`
- `fix/issue-12-null-pointer-crash`
- `refactor/issue-5-simplify-storage-layer`
- `docs/issue-3-update-readme`

Always include the GitHub issue number to link work to tracking.
