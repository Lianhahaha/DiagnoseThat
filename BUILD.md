# BUILD

## Prerequisites

- Windows 10 1809+ / Windows 11
- Visual Studio 2022+ or Build Tools with MSVC + CMake + Windows SDK
- Flutter stable (3.x) on `PATH` or `C:\Users\<you>\flutter\bin`
- Git

## Build DiagnoseThatService

```powershell
# From a "x64 Native Tools" / VsDevCmd prompt:
cmake -S service/diagnosethat_service -B build/service -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build/service
```

Outputs:

- `build/service/DiagnoseThatService.exe`
- `build/service/diagnosethat_wire_tests.exe`
- `build/service/diagnosethat_ipc_ping.exe`

Run tests:

```powershell
.\build\service\diagnosethat_wire_tests.exe
```

## Build Flutter app

```powershell
cd apps/diagnosethat_app
flutter pub get
flutter build windows --debug
# or
flutter run -d windows
```

## Package release (installer)

```powershell
.\tools\scripts\package_beta.ps1
```

Produces `dist\DiagnoseThat-Setup-1.5.0-windows-x64.exe`, `dist\DiagnoseThat\`, and `dist\DiagnoseThat-1.5.0-windows-x64.zip`. See [docs/architecture/25-beta-release.md](docs/architecture/25-beta-release.md) and [docs/releases/v1.5.0.md](docs/releases/v1.5.0.md).

## Package Microsoft Store (MSIX)

```powershell
.\tools\scripts\package_msix_store.ps1
```

Produces Store-ready `dist\msix\DiagnoseThatDiagnostics-1.5.0-Store.msixupload` (unsigned; Partner Center re-signs). Identity must match Partner Center — see [docs/guides/microsoft-store.md](docs/guides/microsoft-store.md).

## Install service (optional)

```powershell
# Elevated PowerShell
.\build\service\DiagnoseThatService.exe --install
Start-Service DiagnoseThatService
```

Uninstall:

```powershell
.\build\service\DiagnoseThatService.exe --uninstall
```

Prefer `--console` during development.
