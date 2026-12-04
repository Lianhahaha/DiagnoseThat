# Threat model

DiagnoseThat is a local Windows diagnostics app and a LocalService back end that
talk over a named pipe. This document records what is trusted, what is not, and
which controls enforce the boundary. It is the artifact of the audit run on
2026-12-03 (source `51bd3a5` and later).

## Assets

| Asset | Why it matters |
|-------|----------------|
| Event log, inventory and health data | Reveals what the user runs, their hardware and their failures |
| Export files (JSON/CSV/HTML/PDF) | Leave the app and may be attached to a ticket or issue |
| Service configuration | Controls the pipe name, instance cap and the developer test-event command |
| Assistant token (optional) | Secret for a local LM Studio instance |

## Actors

| Actor | Trust | Capability |
|-------|-------|------------|
| The signed-in user | Medium | Runs the UI unelevated; can read their own data |
| Any other local process of that user | **Low** | Can open the named pipe; can write to `%LOCALAPPDATA%` |
| Another local user | **Low** | Same pipe access, separate profile |
| Administrator | High | Can already read everything the service reads |
| Remote network | **Untrusted** | No inbound surface. Outbound only on explicit opt-in: release check, or the OpenCode assistant |

## Boundaries

### 1. UI ↔ service (named pipe)

- `\\.\pipe\DiagnoseThatService`, SDDL
  `D:(A;;GA;;;SY)(A;;GA;;;LS)(A;;GRGW;;;BA)(A;;GRGW;;;BU)`.
  Read/write for Users is **intentional**: the UI runs unelevated and must
  connect. Confidentiality is not provided by the pipe; integrity is.
- The service runs as `NT AUTHORITY\LocalService`, not LocalSystem and not the
  user. It cannot read the user's private files.
- Every request is read-only **except** `InjectDiagnosticsTestEvent`, which is
  now gated behind `ipc.allow_test_events` (default `false`) precisely because
  any local process can reach the pipe.
- Limits: 2 MB frame cap, at most 64 pipe instances, snapshot `limit` clamped to
  500 server-side.

**Residual risk (accepted):** a low-integrity process of the same user can read
the diagnostics the user can already read, and can consume a connection slot.
It cannot change system state, read another user's profile, or run code in the
service.

### 2. Service → Windows

- Read-only by construction: Event Log, WMI, SetupAPI, SMBIOS, PDH, ETW,
  registry reads. No hooks, no injection, no service or driver mutation.
- Elevation is used only for install/repair/start/stop of its own service, and
  only after an explicit user action.

### 3. UI → network

- No telemetry. Outbound requests are limited to:
  - the opt-in release check (GitHub API);
  - the optional local model on literal loopback (`127.0.0.1`/`::1`, enforced
    by an allowlist, host names refused);
  - OpenCode (`opencode.ai`), only after the user enables it and saves their own
    API key. Requests carry a redacted copy of the conversation; the host and
    HTTPS scheme are pinned in code, redirects and proxies are refused.
- Assistant keys live in Windows Credential Manager, never in
  `SharedPreferences` or exports.

### 4. Data leaving the app

- Exports are written where the user chooses.
- Redaction is on by default: user names, computer names, SIDs, e-mail, IPv4,
  MAC and serials. Profile paths are masked for drive, UNC and verbatim forms.
- CSV cells are neutralised against formula injection (CWE-1236) because event
  text can contain strings an attacker chose.

### 5. Build and release

- CI actions are pinned to commit SHAs; the CI token is `contents: read`.
- The release workflow intentionally keeps `contents: write` to create a draft
  release, and is not cancelled mid-flight by a second tag.
- Tests compile with asserts enabled in Release (`#undef NDEBUG`) so a failing
  test cannot report success.

## Non-goals

- Defending against an administrator, or against malware already running as the
  user with the ability to modify the app's own binaries.
- Antivirus, cleaning, optimisation, driver updates. Those are explicitly out
  of scope for the product.
- Protecting event data from the user who owns the machine.

## Findings from this run

| # | Finding | Severity | Status |
|---|---------|----------|--------|
| 1 | `InjectDiagnosticsTestEvent` was reachable by any local process | medium (integrity) | fixed, gated behind config |
| 2 | CSV exports allowed formula injection | medium (client-side execution on open) | fixed + test |
| 3 | Redaction missed `\\server\Users\<name>` | low (privacy) | fixed + test |
| 4 | CI/release actions used mutable tags | medium (supply chain) | fixed, SHA-pinned |
| 5 | CI had no least-privilege token | low | fixed |

Verified safe during the audit: HTML report output escapes every interpolated
field; the assistant cannot leave loopback; secrets are not persisted in
settings; the service ImagePath is quoted; snapshot limits are clamped; the
EVTX reader bounds events.

## Reviewing a future change

Ask three questions before merging anything that touches the service or an
export:

1. Can a process that is not this user reach it? If yes, what stops abuse?
2. Does any string from Windows end up in a file, a formula, HTML, or a prompt
   without escaping?
3. Does the change add a write, a network call, or an elevation path? Each one
   needs an explicit justification in the PR.
