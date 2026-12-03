/// Input snapshot for the System Checkup.
///
/// Everything here is already-collected, read-only data. The evaluator never
/// calls Windows itself, so every rule can be unit-tested with plain objects.
library;

import 'package:diagnosethat_protocol/diagnosethat_wire.dart';

/// Windows state that is cheaper to read from the client than to send over IPC.
class CheckupWindowsFacts {
  const CheckupWindowsFacts({
    this.pendingReboot,
    this.pendingRebootReasons = const [],
    this.secureBootEnabled,
  });

  /// `null` means "could not be determined", which the report surfaces instead
  /// of guessing.
  final bool? pendingReboot;
  final List<String> pendingRebootReasons;
  final bool? secureBootEnabled;
}

class CheckupInput {
  const CheckupInput({
    required this.now,
    this.info,
    this.sample,
    this.services,
    this.drivers,
    this.storage,
    this.batteries,
    this.deviceDomains = const [],
    this.events = const [],
    this.eventsTruncated = false,
    this.facts = const CheckupWindowsFacts(),
  });

  final DateTime now;
  final HealthStaticInfo? info;
  final HealthSample? sample;

  /// Inventory domains. A `null` domain means the read failed and the matching
  /// check must be reported as skipped, not as passing.
  final InventoryDomainSnapshot? services;
  final InventoryDomainSnapshot? drivers;
  final InventoryDomainSnapshot? storage;
  final InventoryDomainSnapshot? batteries;

  /// USB, PCI, displays, audio and Bluetooth. Every entry carries a Windows
  /// problem code when the device is not working, which is what Device Manager
  /// shows as a yellow triangle.
  final List<InventoryDomainSnapshot?> deviceDomains;

  /// System + Application events for the recent window, newest first.
  final List<TimelineEvent> events;

  /// True when a channel returned a full page, so older events may exist that
  /// the checkup never saw. Event counts are then lower bounds, not totals.
  final bool eventsTruncated;

  final CheckupWindowsFacts facts;

  List<HealthDiskHealth> get disks => sample?.diskHealth ?? const [];
  List<HealthVolume> get volumes =>
      (sample?.volumes ?? const <HealthVolume>[])
          .where((v) => v.hasCapacity && v.totalBytes > 0)
          .toList(growable: false);

  /// Events inside the checkup window, newest first.
  List<TimelineEvent> get recentEvents {
    final cutoff = now
        .subtract(const Duration(days: 7))
        .millisecondsSinceEpoch;
    return events
        .where((e) => e.timestampUnixMs == 0 || e.timestampUnixMs >= cutoff)
        .toList(growable: false);
  }
}
