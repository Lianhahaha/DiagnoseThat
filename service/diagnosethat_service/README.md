# DiagnoseThatService

Native Windows service for DiagnoseThat — Event Log collection, named-pipe IPC, System Health sampling.

## CLI

```
DiagnoseThatService.exe --console         Run interactively (dev)
DiagnoseThatService.exe --install         Install/update service (admin)
DiagnoseThatService.exe --install-start   Install, start, verify RUNNING (admin)
DiagnoseThatService.exe --start           Start installed service (admin)
DiagnoseThatService.exe --stop            Stop installed service (admin)
DiagnoseThatService.exe --restart         Restart installed service (admin)
DiagnoseThatService.exe --status          Print SCM state (no admin)
DiagnoseThatService.exe --uninstall       Stop + delete service (admin)
DiagnoseThatService.exe --version
DiagnoseThatService.exe                   Run as SCM service
```

`--status` prints one of: `not_installed`, `stopped`, `start_pending`, `stop_pending`, `running`, `unknown`.

## Notes

- Observation only — no injection, hooks, or OS mutation.
- The DiagnoseThat app can start/stop/restart via elevated CLI after an explicit UAC prompt.
