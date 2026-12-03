# Contributing to DiagnoseThat

Thanks for helping. DiagnoseThat exists to make Windows understandable, and every contribution is
measured against one rule: **observation only**.

## Before you write code

1. Read [AGENTS.md](AGENTS.md) — product principles and the "What DiagnoseThat is NOT" list.
2. Read [docs/architecture/README.md](docs/architecture/README.md) and the ADRs that touch your area.
3. If your idea adds a new data source, a new page, or a new dependency, open an issue first. We
   would rather discuss a design than reject a finished PR.

## Ground rules

- **Read-only.** No injection, hooks, kernel patching, registry writes, driver updates, cleaners,
  optimizers or elevation prompts unless the user explicitly clicked something that needs it.
- **Local-first.** No telemetry, analytics, cloud calls or accounts. A local AI model on
  `127.0.0.1` is the only network peer allowed besides the release check.
- **No fake data.** Do not ship UI backed by placeholder values, mocked collectors, or TODO
  plumbing. If a value is unavailable, show "Not available" and say why.
- **Prefer Microsoft documentation.** If an API's behaviour is unclear, stop and open an issue
  instead of guessing.

## Development setup

Prerequisites: Windows 10/11, Visual Studio 2022+ with the C++ workload (CMake + Ninja), Flutter
stable, Inno Setup 6 for installers.

```powershell
# 1. Service, in console mode — no install, no elevation
.\tools\scripts\run_service_console.ps1

# 2. App, in a second terminal
.\tools\scripts\run_app.ps1

# 3. Tests
flutter test --directory apps\diagnosethat_app
cmake -S service\diagnosethat_service -B build\service -G "Visual Studio 17 2022" -A x64
cmake --build build\service --config Release
ctest --test-dir build\service -C Release --output-on-failure
```

Full details: [BUILD.md](BUILD.md), [DEVELOPMENT.md](DEVELOPMENT.md).

## Quality bar

A pull request is ready when:

- `flutter analyze` is clean and `flutter test` passes.
- New service code has a unit test in `service/diagnosethat_service/test/`.
- New app behaviour has a test in `apps/diagnosethat_app/test/` when it is testable without a live pipe.
- User-facing strings are plain language, not Event Viewer jargon.
- Errors explain what happened and what to do next — never fail silently.
- Screenshots are attached for any visual change.

## Commits and pull requests

- Branch from `main`, open PRs against `main`.
- One feature or fix per commit; small commits are easier to review and to revert.
- Commit messages: imperative mood, a short subject line, and a body that says why. Example:
  `Explain bugcheck 0x9F when the driver is unnamed`.
- Reference issues with `Fixes #123` where it applies.
- Architectural changes need an ADR under `docs/architecture/decisions/` in the same PR.

## Reporting bugs

Use the issue templates. For a crash or a wrong explanation, include:

- DiagnoseThat version, Windows edition and build
- What you did, what you expected, what happened
- The relevant Timeline event or an exported report (redacted — see the privacy notes)

Security issues go to [SECURITY.md](SECURITY.md), never to a public issue.

## Code of conduct

Participation is covered by [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
