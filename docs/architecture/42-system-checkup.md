# 42 — System Checkup

## Purpose

Give the user one screen that answers *"something is wrong with this PC — what is it?"*
without asking them to read four pages of raw data first.

The checkup is a **derived view**, not a new collector. It reads what the service already
gathers, applies explicit rules, and ranks the results.

## Where it sits

```
GetHealthSnapshot ─────┐
GetInventoryDomain ────┼──▶ CheckupCollector ──▶ CheckupInput
GetTimelineSnapshot ───┤         (app side)             │
Windows registry ──────┘                                ▼
                                              evaluateCheckup(input)
                                                        │
                                                        ▼
                                     CheckupReport ──▶ CheckupPage
```

All of it lives in the Flutter client:

| Layer | File |
|-------|------|
| Rules and thresholds | `lib/features/checkup/checkup_rules.dart` |
| Models (finding, report, severity) | `lib/features/checkup/checkup_models.dart` |
| Input shape | `lib/features/checkup/checkup_input.dart` |
| Collection over IPC | `lib/features/checkup/checkup_collector.dart` |
| Markdown export | `lib/features/checkup/checkup_export.dart` |
| Controller | `lib/application/checkup_controller.dart` |
| Page | `lib/presentation/checkup/checkup_page.dart` |

## Why it is client-side

- **No protocol change.** Every source is an existing IPC request, so old services keep
  working with a new client.
- **Testable.** The evaluator takes plain objects; 32 unit tests run without Windows, a
  service, or a widget tree.
- **Read-only by construction.** The only non-IPC source is the registry reader in
  `lib/platform/windows_health_facts.dart`, and every read is wrapped so a failure yields
  `null`, not an exception.

If a rule ever needs data the service does not collect, add it to the service as a new
collector — do not shell out to `wmic`, `reg` or PowerShell from the UI.

## Findings

```dart
CheckupFinding {
  ruleId;      // stable, e.g. storage.smart_failure_predicted
  severity;    // critical | warning | notice | ok
  area;        // storage, hardware, crashes, ...
  title;       // plain language, no Event IDs
  detail;      // why it matters
  action;      // what the user can do — never destructive
  evidence;    // label/value pairs that justify the finding
  target;      // where to see the raw evidence
}
```

Two rules of the house:

1. **No silent passes.** Every check either runs (and is listed in `checksRun`) or is
   recorded in `skipped` with a reason. A clean report cannot hide a failed read.
2. **Evidence or it did not happen.** A finding without evidence is a guess. Ranges,
   counts and timestamps go in `evidence`, not in prose.

## Rule inventory

| Rule | Severity | Source |
|------|----------|--------|
| `storage.smart_failure_predicted` | critical | SMART / NVMe failure prediction |
| `storage.nvme_critical_warning` | critical | NVMe critical warning bits |
| `storage.spare_below_threshold` | critical | NVMe available spare |
| `storage.wear_level` | warning / notice | NVMe percentage used |
| `storage.media_errors` | warning | NVMe media errors |
| `storage.temperature` | warning / critical | drive temperature |
| `storage.unsafe_shutdowns` | notice | unclean shutdown count |
| `storage.volume_low_space` | warning / critical | volume free space |
| `storage.event_errors` | warning | `disk`, `ntfs`, `stornvme` events |
| `memory.pressure` | warning / critical | memory in use |
| `memory.commit_limit` | warning | commit vs limit |
| `cpu.temperature` | warning / critical | CPU package sensor |
| `software.automatic_service_stopped` | warning | services inventory |
| `software.boot_driver_stopped` | notice | drivers inventory |
| `hardware.battery_wear` | notice / warning | battery inventory |
| `hardware.device_problem` | warning / notice | device inventory problem codes |
| `hardware.display_driver_hang` | warning | Display 4101/4102/4104 (TDR) |
| `hardware.whea_errors` | critical | WHEA-Logger events |
| `os.bugcheck` | critical | WER-SystemErrorReporting 1001 |
| `os.unexpected_shutdown` | warning | Kernel-Power 41 / EventLog 6008 |
| `software.application_crash` | warning | Application Error/Hang, .NET Runtime |
| `os.service_failure` | warning | Service Control Manager |
| `os.pending_reboot` | notice | CBS / Windows Update / Session Manager |
| `security.secure_boot_off` | notice | `SecureBoot\State` |

## Thresholds

Thresholds are named constants at the top of `checkup_rules.dart`, not literals. They are
judgement calls, chosen to match Windows' own guidance where it exists:

- Free space: below 5% is critical, below 10% is a warning.
- Drive temperature: 70 °C warning, 80 °C critical.
- CPU temperature: 90 °C warning, 100 °C critical.
- NVMe wear: 80% used is a notice, 90% a warning.
- Event window: 7 days, 500 events per channel. The service applies the time filter in the query, so a rare event is not pushed out by older traffic.

Changing a threshold means changing its test in `test/checkup_rules_test.dart`.

## Event matching

Events are matched on **provider + Event ID**, never on message text. The checkup asks the service for the last 7 days of System and Application events, capped at 500 per channel; when a page comes back full, counts are reported as *at least N* because older events exist that it never saw. The humanizer's text
is display only; it changes between Windows versions.

| Signal | Match |
|--------|-------|
| Bugcheck | `WER-SystemErrorReporting` + 1001 |
| Unexpected shutdown | Kernel-Power 41, EventLog 6008 |
| App crash | `Application Error` 1000, `Application Hang` 1002, `.NET Runtime` 1026 |
| Service failure | `Service Control Manager` 7000/7001/7009/7011/7023/7024/7031/7034/7043 |
| Storage error | `disk`/`ntfs`/`stornvme`/`storahci` + 7/11/15/51/129/153 |
| Hardware error | `WHEA-Logger` + 1/17/18/19/46/47 |

## Sources and confidence

Rules are only as good as their references. This is what each layer is based on,
checked on 2026-12-03:

| Claim | Source | Confidence |
|-------|--------|------------|
| Device problem codes and their meanings | Microsoft Learn, [Device Manager Error Messages](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/device-manager-error-messages) (Cfg.h `CM_PROB_*`) | vendor documentation |
| Bugcheck event 1001 | Microsoft-Windows-WER-SystemErrorReporting event schema | vendor documentation |
| Kernel-Power 41, EventLog 6008 | Microsoft-Windows-Kernel-Power and EventLog event schemas | vendor documentation |
| Application Error 1000 / Hang 1002 / .NET Runtime 1026 | provider event schemas | vendor documentation |
| Service Control Manager 7000/7001/7009/7011/7023/7024/7031/7034/7043 | SCM event schema | vendor documentation |
| Disk / Ntfs / storahci / stornvme 7/11/15/51/129/153 | storage driver event schema | vendor documentation |
| WHEA-Logger 1/17/18/19/46/47 | WHEA event schema | vendor documentation |
| Display 4101/4102/4104 | Windows TDR (display driver timeout and recovery) | vendor documentation |
| NVMe critical warning bits | NVMe Base Specification, "Critical Warning" (bit 0 = LSB); cross-checked against `NVME_SMART_CRIT_*` in the Linux kernel `include/linux/nvme.h` | vendor specification |
| Free-space warning below 10% | Microsoft guidance for servicing and System Restore | vendor guidance |
| Drive temperature 70/80 °C, CPU 90/100 °C, wear 80/90%, memory 90/97% | Product judgement, chosen to be conservative | **heuristic** |
| Automatic-service-stopped is a warning | Heuristic: some automatic services stop by design | **heuristic**, wording says so |
| App-crash grouping by process name | Heuristic over the humanized title | **heuristic** |

If a rule is heuristic, the finding says what it observed and what to check, and
never claims the machine is broken. If a source cannot be read, the check is
listed as skipped rather than passing.

## UX notes

![Checkup page rendered from a test fixture](checkup-preview.png)

*The screenshot above is rendered from a test fixture to show the layout; the
hardware in it is fictional.*

- The page runs one scan when first opened, then shows the last report until asked again.
- One scan at a time: pressing "Run checkup" again while a scan is running is ignored.
- Findings are flat and ranked; severity is never encoded by colour alone (the label says
  it in words).
- Copy produces Markdown suitable for a GitHub issue, including rule IDs and evidence.
- The footer states that nothing was changed and nothing left the PC.

## Limitations

- No thermal throttling history (needs ETW sampling over time).
- No SMART attributes beyond what `GetHealthSnapshot` exposes (reallocated sectors, seek
  errors, etc. are not in the protocol yet).
- No Windows Update history; only the pending-reboot markers.
- Laptops without a battery capacity register report the check as skipped.

## Future

- Feed the report into `ReportExporter` so a support bundle includes the verdict.
- Optional "watch" mode: re-run hourly and notify only when severity rises.
- SMART attribute passthrough in the service for finer disk rules.
