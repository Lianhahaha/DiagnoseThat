<div align="center">

<img src="apps/diagnosethat_app/assets/branding/mark.png" alt="DiagnoseThat" width="96" />

# DiagnoseThat

**See what Windows is really doing.**

A Windows diagnostics app that turns the Event Log into plain language. Crashes, blue screens,
unexpected restarts and service failures â€” explained. Fully offline: no telemetry, no account,
nothing leaves your PC.

[![CI](https://github.com/Lianhahaha/DiagnoseThat/actions/workflows/ci.yml/badge.svg)](https://github.com/Lianhahaha/DiagnoseThat/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-c8f04a)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078d4)](#requirements)
[![Read-only](https://img.shields.io/badge/design-read--only-34d399)](docs/guides/security.md)
[![Offline](https://img.shields.io/badge/network-offline%20by%20default-60cdff)](docs/guides/security.md)

[Why](#why) Â· [Screenshots](#screenshots) Â· [Features](#features) Â· [Install](#install) Â· [Build](#build-from-source) Â· [Contributing](#contributing)

</div>

---

## Why

Windows already knows what went wrong. It writes it down in the Event Log, in WMI, in SMART
attributes and in a hundred counters â€” then hands you a wall of Event ID 1000s and expects you to
enjoy it.

DiagnoseThat reads the same sources and says the useful part out loud:

> **Bad** â€” Application Error, Event ID 1000
>
> **Good** â€” Explorer unexpectedly closed. Windows restarted it.

Two rules keep it trustworthy:

- **Read-only by design.** No cleaner, no optimizer, no registry editing, no process injection.
  DiagnoseThat observes and explains; it never changes Windows.
- **Local by design.** Named-pipe IPC between the app and its own service. No cloud, no login,
  no telemetry, no analytics.

## Screenshots

| Timeline â€” every event in plain language | System Health â€” live, per process |
| --- | --- |
| ![Timeline](docs/readme/timeline.png) | ![System Health](docs/readme/system-health.png) |

| Inventory â€” hardware, drivers, software | Reports â€” exportable evidence |
| --- | --- |
| ![Inventory](docs/readme/inventory.png) | ![Reports](docs/readme/reports.png) |

| Diagnostics â€” is the pipeline healthy? | Settings â€” privacy and notifications |
| --- | --- |
| ![Diagnostics](docs/readme/diagnostics.png) | ![Settings](docs/readme/settings.png) |

## Features

| | |
| --- | --- |
| **Checkup** | One click answers "what is wrong with this PC": disks, drivers, services, memory, recent crashes and pending Windows work, ranked by severity with the evidence behind each finding. |
| **Timeline** | Live Windows Event Log feed in plain language, with correlated incidents â€” an app crash and its WER report, a bugcheck and the restart that followed. Filter, search, and hide event types you do not care about. |
| **Crash Detective** | Blue screens and sudden restarts explained: stop-code name, usual causes, and what to check next. |
| **System Health** | CPU, memory, GPU (every adapter), disk and network, with a per-process breakdown and live sparklines. |
| **Inventory** | Motherboard, BIOS, CPU, memory modules, storage, GPUs, displays, audio, Bluetooth, USB, PCI, printers, batteries, drivers, services and installed software. |
| **Reports** | Export health and diagnostic evidence as JSON, CSV, HTML or PDF, with personal data masked. |
| **Assistant** *(optional)* | Ask about this PC in plain language through a local model in Ollama or LM Studio, or - explicitly opted in - DeepSeek V4.1 Flash on opencode.ai with your own API key. Off unless you turn it on; cloud requests are redacted first. |

Read-only by design. See [What DiagnoseThat is NOT](AGENTS.md#what-diagnosethat-is-not).

## Requirements

- Windows 10 21H2 or newer, or Windows 11
- x64. Windows on ARM is not supported yet.
- The service needs administrator rights once, to install itself. The app itself runs unelevated.

## Install

Grab the latest installer from [Releases](https://github.com/Lianhahaha/DiagnoseThat/releases).
It installs the app and the DiagnoseThat service, and registers a startup entry you can turn off
in Settings.

Nothing is published to this fork's Releases yet â€” build from source below, or use the
[upstream project](https://github.com/Regncreative/Pulse).

## Build from source

Prerequisites: Visual Studio 2022+ with the C++ workload (CMake, Ninja), Flutter stable,
Inno Setup 6.

```powershell
# Service in console mode (no installation needed)
.\tools\scripts\run_service_console.ps1

# App, in a second terminal
.\tools\scripts\run_app.ps1
```

Full instructions, including packaging: [BUILD.md](BUILD.md) and [DEVELOPMENT.md](DEVELOPMENT.md).

## How it works

```
 Windows APIs                DiagnoseThat service (C++, LocalSystem)
 â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€                 â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
 Event Log / EVTX  â”€â”€â”€â”€â”€â”    Collect â†’ Normalize â†’ Humanize â†’ Correlate
 WMI / SMBIOS      â”€â”€â”€â”€â”€â”¼â”€â”€â–¶ â”‚
 ETW, PDH, SMART   â”€â”€â”€â”€â”€â”˜    â–¼
                          Ring buffer + storage
                                    â”‚
                          Named pipe (diagnosethat.ipc)
                                    â”‚
                                    â–¼
                      DiagnoseThat app (Flutter desktop)
                      Timeline Â· Health Â· Inventory Â· Reports
```

The service owns every privileged read. The app owns presentation only, so a bug in the UI cannot
corrupt a collector, and the UI never needs elevation to show you data.

Architecture, ADRs and module boundaries live in [`docs/architecture/`](docs/architecture/README.md).

## Privacy

- No account, no sign-in, no telemetry, no analytics, no ads.
- Network access is used for exactly three optional things, all off until you enable them: checking GitHub for a newer release,
  and talking to a local AI model on `127.0.0.1`.
- Exports are written locally and redact user names, paths and network identifiers by default.

Details: [`docs/guides/security.md`](docs/guides/security.md).

## Troubleshooting

Start with [`docs/guides/troubleshooting.md`](docs/guides/troubleshooting.md). If the service will
not start, the Diagnostics page shows which pipeline stage failed.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md) first â€” they define the
observation-only rule. Good first issues are labelled
[`good first issue`](https://github.com/Lianhahaha/DiagnoseThat/labels/good%20first%20issue).

Questions about installing, reading a report, or why a check was skipped go to
[Discussions -> Q&A](https://github.com/Lianhahaha/DiagnoseThat/discussions/categories/q-a).
Bugs and feature requests stay in issues.

- [Code of Conduct](CODE_OF_CONDUCT.md)
- [Security policy](SECURITY.md) â€” please report vulnerabilities privately
- [Support](.github/SUPPORT.md)

## License

[MIT](LICENSE) Â© 2026 [Regncreative](https://github.com/Regncreative).

DiagnoseThat is a fork of [Pulse](https://github.com/Regncreative/Pulse) by Regncreative. Original
copyright and permission notices are retained in [`LICENSE`](LICENSE).
