// Release builds define NDEBUG, which would make every assert a no-op.
// Tests must fail when they are wrong, in every configuration.
#undef NDEBUG

#include "inventory/displays_collector.hpp"

#include <iostream>

int main() {
  const auto result = diagnosethat::inventory::DisplaysCollector::Collect(100);
  if (result.status == diagnosethat::ipc::InventoryStatus::Error) {
    std::cerr << "DisplaysCollector error: " << result.status_detail << "\n";
    return 1;
  }
  if (result.status == diagnosethat::ipc::InventoryStatus::AccessDenied) {
    std::cout << "displays_collector_tests SKIP access_denied\n";
    return 0;
  }
  if (result.status == diagnosethat::ipc::InventoryStatus::Unsupported) {
    std::cout << "displays_collector_tests OK unsupported\n";
    return 0;
  }
  for (const auto& e : result.entries) {
    if (e.id.empty()) {
      std::cerr << "display entry missing stable id\n";
      return 3;
    }
  }
  std::cout << "displays_collector_tests OK count=" << result.entries.size()
            << " status=" << static_cast<unsigned>(result.status) << "\n";
  return 0;
}
