# Security Policy

## Supported versions

| Version | Supported |
| --- | --- |
| `1.5.x` (stable) | Yes |
| `1.4.x` | Best effort (upgrade to 1.5.x recommended) |
| `1.3.x` and older | No |

DiagnoseThat **1.5.0** is the current stable release. Security reports are welcome and will remain private until a fix is available.

## Reporting a vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Preferred channel:

1. Use GitHub's private vulnerability reporting on
   [Lianhahaha/DiagnoseThat](https://github.com/Lianhahaha/DiagnoseThat/security/advisories/new),
   or contact the repository owner through the contact options on
   [their GitHub profile](https://github.com/Lianhahaha).
2. Include:
   - DiagnoseThat version (installer name or Settings / Diagnostics)
   - Windows version / build
   - Reproduction steps and impact
   - Whether the issue involves privilege escalation, IPC trust boundaries, or local data exposure

We aim to acknowledge reports within **7 days** and coordinate disclosure after a fix is ready.

## Scope notes

DiagnoseThat observes and explains; it does not repair or tune Windows:

- No process injection, hooks, kernel patching or driver installation
- Local named-pipe IPC only; no telemetry, no account, no cloud by default. The optional OpenCode assistant is the one opt-in exception and sends only a redacted copy of the conversation.
- Elevation only for explicit user actions: service install / repair / start /
  stop / restart (UAC)
- The named pipe is writable by every local user because the UI runs
  unelevated; every request is read-only except the developer test-event
  command, which is disabled unless `ipc.allow_test_events` is set in the
  service config

The full boundary analysis, accepted residual risk and the controls that hold
them are in [`docs/security/threat-model.md`](docs/security/threat-model.md).

Reports that rely on social engineering, physical access, or already-compromised
admin sessions may be closed as out of scope unless they reveal a
DiagnoseThat-specific flaw.
