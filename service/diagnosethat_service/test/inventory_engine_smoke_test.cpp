// Release builds define NDEBUG, which would make every assert a no-op.
// Tests must fail when they are wrong, in every configuration.
#undef NDEBUG

#include "inventory/inventory_engine.hpp"

#include <chrono>
#include <iostream>

int main() {
  diagnosethat::inventory::InventoryEngine engine;

  const diagnosethat::ipc::InventoryDomainId domains[] = {
      diagnosethat::ipc::InventoryDomainId::Services,
      diagnosethat::ipc::InventoryDomainId::Drivers,
      diagnosethat::ipc::InventoryDomainId::Software,
      diagnosethat::ipc::InventoryDomainId::Usb,
      diagnosethat::ipc::InventoryDomainId::Pci,
      diagnosethat::ipc::InventoryDomainId::Displays,
      diagnosethat::ipc::InventoryDomainId::Audio,
      diagnosethat::ipc::InventoryDomainId::Bluetooth,
      diagnosethat::ipc::InventoryDomainId::Printers,
      diagnosethat::ipc::InventoryDomainId::Battery,
      diagnosethat::ipc::InventoryDomainId::Motherboard,
      diagnosethat::ipc::InventoryDomainId::Bios,
      diagnosethat::ipc::InventoryDomainId::Cpu,
      diagnosethat::ipc::InventoryDomainId::MemoryModules,
      diagnosethat::ipc::InventoryDomainId::Storage,
      diagnosethat::ipc::InventoryDomainId::NetworkAdapters,
  };

  for (const auto domain : domains) {
    diagnosethat::inventory::CollectRequest req;
    req.domain = domain;
    req.limit = 50;
    const auto t0 = std::chrono::steady_clock::now();
    const auto snap = engine.GetDomain(req);
    const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                        std::chrono::steady_clock::now() - t0)
                        .count();
    if (snap.status == diagnosethat::ipc::InventoryStatus::Error) {
      std::cerr << "domain " << static_cast<unsigned>(domain)
                << " error: " << snap.status_detail << "\n";
      return 1;
    }
    if (snap.status == diagnosethat::ipc::InventoryStatus::AccessDenied) {
      std::cout << "domain " << static_cast<unsigned>(domain)
                << " SKIP access_denied\n";
      continue;
    }
    // Bluetooth/Battery/SMBIOS-backed P2 domains may be unsupported on some
    // machines (e.g. VMs without SMBIOS) — still valid.
    if (snap.status == diagnosethat::ipc::InventoryStatus::Unsupported &&
        domain != diagnosethat::ipc::InventoryDomainId::Bluetooth &&
        domain != diagnosethat::ipc::InventoryDomainId::Battery &&
        domain != diagnosethat::ipc::InventoryDomainId::Displays &&
        domain != diagnosethat::ipc::InventoryDomainId::Motherboard &&
        domain != diagnosethat::ipc::InventoryDomainId::Bios &&
        domain != diagnosethat::ipc::InventoryDomainId::MemoryModules) {
      std::cerr << "domain " << static_cast<unsigned>(domain)
                << " unexpectedly unsupported\n";
      return 2;
    }
    if (snap.generation == 0 &&
        (snap.status == diagnosethat::ipc::InventoryStatus::Available ||
         snap.status == diagnosethat::ipc::InventoryStatus::Partial ||
         snap.status == diagnosethat::ipc::InventoryStatus::Unsupported)) {
      std::cerr << "domain " << static_cast<unsigned>(domain)
                << " missing cache generation\n";
      return 4;
    }

    const size_t count = snap.services.size() + snap.drivers.size() +
                         snap.software.size() + snap.usb.size() +
                         snap.pci.size() + snap.displays.size() +
                         snap.audio.size() + snap.bluetooth.size() +
                         snap.printers.size() + snap.batteries.size() +
                         snap.motherboard.size() + snap.bios.size() +
                         snap.cpu.size() + snap.memory_modules.size() +
                         snap.storage.size() + snap.network_adapters.size();
    std::cout << "domain=" << static_cast<unsigned>(domain)
              << " status=" << static_cast<unsigned>(snap.status)
              << " count=" << count << " gen=" << snap.generation
              << " ms=" << ms << "\n";

    // Cache hit should be fast and keep generation.
    req.force_refresh = false;
    const auto t1 = std::chrono::steady_clock::now();
    const auto cached = engine.GetDomain(req);
    const auto cache_ms =
        std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::steady_clock::now() - t1)
            .count();
    if (cached.generation != snap.generation) {
      std::cerr << "domain " << static_cast<unsigned>(domain)
                << " cache generation mismatch\n";
      return 5;
    }
    std::cout << "  cache_hit_ms=" << cache_ms << "\n";
  }

  std::cout << "inventory_engine_smoke_tests OK\n";
  return 0;
}
