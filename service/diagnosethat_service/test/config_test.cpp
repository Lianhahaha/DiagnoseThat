// Release builds define NDEBUG, which would make every assert a no-op.
// Tests must fail when they are wrong, in every configuration.
#undef NDEBUG

#include "util/config.hpp"

#include <cassert>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

namespace {

std::filesystem::path WriteConfig(const std::string& json) {
  const auto dir = std::filesystem::temp_directory_path() / "diagnosethat-config-test";
  std::filesystem::create_directories(dir);
  const auto path = dir / "config.json";
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  out << json;
  out.close();
  return path;
}

}  // namespace

int main() {
  using diagnosethat::LoadConfig;
  using diagnosethat::ServiceConfig;

  // A config without the key must leave the developer command off: the pipe is
  // writable by every local user, so the safe default is what protects them.
  {
    const auto path = WriteConfig(R"({"ipc":{"max_pipe_instances":32}})");
    ServiceConfig config;
    std::string error;
    assert(LoadConfig(path.wstring(), &config, &error));
    assert(!config.allow_test_events);
  }

  // Explicit opt-in is honoured.
  {
    const auto path = WriteConfig(R"({"ipc":{"allow_test_events":true}})");
    ServiceConfig config;
    std::string error;
    assert(LoadConfig(path.wstring(), &config, &error));
    assert(config.allow_test_events);
  }

  // Explicit opt-out stays off.
  {
    const auto path = WriteConfig(R"({"ipc":{"allow_test_events":false}})");
    ServiceConfig config;
    std::string error;
    assert(LoadConfig(path.wstring(), &config, &error));
    assert(!config.allow_test_events);
  }

  // Pipe instance count is clamped even when the file asks for too many.
  {
    const auto path = WriteConfig(R"({"ipc":{"max_pipe_instances":10000}})");
    ServiceConfig config;
    std::string error;
    assert(LoadConfig(path.wstring(), &config, &error));
    assert(config.max_pipe_instances <= 64);
  }

  std::cout << "config_tests passed\n";
  return 0;
}
