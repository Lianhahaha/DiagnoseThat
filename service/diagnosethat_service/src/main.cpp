#include "service_core/service_core.hpp"

#include "commands/read_evtx_command.hpp"

#include "logging/logger.hpp"
#include "diagnosethat/version.hpp"

#include <iostream>
#include <string>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>

namespace {

void PrintUsage() {
  std::wcout << L"DiagnoseThatService " << diagnosethat::ServiceVersion().ToString().c_str() << L"\n"
             << L"Usage:\n"
             << L"  DiagnoseThatService.exe --console         Run interactively\n"
             << L"      [--pipe \\\\.\\pipe\\Name]          Use another pipe (development)\n"
             << L"  DiagnoseThatService.exe --install         Install Windows service (admin)\n"
             << L"  DiagnoseThatService.exe --install-start   Install, start, verify (admin)\n"
             << L"  DiagnoseThatService.exe --start           Start installed service (admin)\n"
             << L"  DiagnoseThatService.exe --stop            Stop installed service (admin)\n"
             << L"  DiagnoseThatService.exe --restart         Restart installed service (admin)\n"
             << L"  DiagnoseThatService.exe --status          Print SCM state (no admin)\n"
             << L"  DiagnoseThatService.exe --uninstall       Remove Windows service (admin)\n"
             << L"  DiagnoseThatService.exe --version\n"
             << L"  DiagnoseThatService.exe                   Run as SCM service\n";
}

}  // namespace

int wmain(int argc, wchar_t** argv) {
  for (int i = 1; i < argc; ++i) {
    const std::wstring arg = argv[i];
    if (arg == L"--help" || arg == L"-h") {
      PrintUsage();
      return 0;
    }
    if (arg == L"--version") {
      std::wcout << diagnosethat::ServiceVersion().ToString().c_str() << L"\n";
      return 0;
    }
    if (arg == L"--read-evtx") {
      std::wstring input;
      std::wstring output;
      if (i + 1 < argc) input = argv[i + 1];
      for (int j = i + 2; j + 1 < argc; ++j) {
        if (std::wstring(argv[j]) == L"--out") output = argv[j + 1];
      }
      return diagnosethat::RunReadEvtxCommand(input, output);
    }
    if (arg == L"--console") {
      return diagnosethat::RunConsoleMode(argc, argv);
    }
    if (arg == L"--install") {
      return diagnosethat::InstallService();
    }
    if (arg == L"--install-start") {
      return diagnosethat::InstallAndStartService();
    }
    if (arg == L"--start") {
      return diagnosethat::StartInstalledService();
    }
    if (arg == L"--stop") {
      return diagnosethat::StopInstalledService();
    }
    if (arg == L"--restart") {
      return diagnosethat::RestartInstalledService();
    }
    if (arg == L"--status") {
      return diagnosethat::PrintServiceStatus();
    }
    if (arg == L"--uninstall") {
      return diagnosethat::UninstallService();
    }
  }
  return diagnosethat::RunServiceMode();
}
