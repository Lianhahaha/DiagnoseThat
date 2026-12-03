#pragma once

#include <string>

namespace diagnosethat {

struct ServiceConfig {
  bool event_log_enabled = false;  // TASK-001: no Event Log yet
  // Developer-only IPC command that pushes a synthetic event. Off by default:
  // the pipe is writable by every local user, so leaving it on would let any
  // process fabricate events in the user's diagnostics view.
  bool allow_test_events = false;
  size_t live_queue_capacity = 1000;
  uint32_t max_pipe_instances = 32;
  std::wstring pipe_name = L"\\\\.\\pipe\\DiagnoseThatService";
  std::wstring data_dir;
  std::wstring log_dir;
  std::string log_level = "info";
};

bool LoadConfig(const std::wstring& path, ServiceConfig* out, std::string* error);
ServiceConfig DefaultConfig();
std::wstring DefaultProgramDataDiagnoseThatDir();
bool EnsureDataDirectories(const ServiceConfig& config, std::string* error);
bool WriteDefaultConfigIfMissing(const std::wstring& path, std::string* error);

}  // namespace diagnosethat
