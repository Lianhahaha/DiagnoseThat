/// Gathers read-only inputs for the System Checkup.
///
/// This layer only moves data. Decisions live in [evaluateCheckup], so a failed
/// read becomes `null` and the rules report the gap instead of a false pass.
library;

import 'package:pulse_protocol/pulse_wire.dart';

import '../../ipc/pulse_ipc_client.dart';
import 'checkup_input.dart';

/// User-visible progress text, in the order the work happens.
abstract final class CheckupSteps {
  static const start = 'Connecting to PulseService';
  static const hardware = 'Reading hardware health';
  static const inventory = 'Reading services, drivers and storage';
  static const events = 'Reading recent Windows events';
  static const windows = 'Checking Windows state';
  static const evaluate = 'Ranking what needs attention';
}

typedef CheckupStepCallback = void Function(String step);
typedef CheckupFactsReader = Future<CheckupWindowsFacts> Function();

/// How many events per channel the checkup looks at. Enough to catch a bad
/// week on a noisy machine without pulling the whole log.
const int kCheckupEventLimit = 300;

class CheckupCollector {
  CheckupCollector({
    required this.ipc,
    this.factsReader,
  });

  final PulseIpcClient ipc;

  /// Injectable so tests and non-Windows hosts can supply fixed facts.
  final CheckupFactsReader? factsReader;

  Future<CheckupInput> collect({
    CheckupStepCallback? onStep,
    DateTime? now,
  }) async {
    if (ipc.status.state != IpcConnectionState.connected) {
      throw StateError(
        'PulseService is not running, so there is nothing to inspect yet. '
        'Start the service and run the checkup again.',
      );
    }

    onStep?.call(CheckupSteps.hardware);
    final health = await _tryHealth();

    onStep?.call(CheckupSteps.inventory);
    final domains = await Future.wait<InventoryDomainSnapshot?>([
      _tryDomain(InventoryDomainId.services),
      _tryDomain(InventoryDomainId.drivers),
      _tryDomain(InventoryDomainId.storage),
      _tryDomain(InventoryDomainId.battery),
    ]);
    final deviceDomains = await Future.wait<InventoryDomainSnapshot?>([
      _tryDomain(InventoryDomainId.usb),
      _tryDomain(InventoryDomainId.pci),
      _tryDomain(InventoryDomainId.displays),
      _tryDomain(InventoryDomainId.audio),
      _tryDomain(InventoryDomainId.bluetooth),
    ]);

    onStep?.call(CheckupSteps.events);
    final events = await _tryEvents();

    onStep?.call(CheckupSteps.windows);
    var facts = const CheckupWindowsFacts();
    final reader = factsReader;
    if (reader != null) {
      try {
        facts = await reader();
      } catch (_) {
        // Unknown stays unknown; the rules turn nulls into skipped checks.
      }
    }

    return CheckupInput(
      now: now ?? DateTime.now(),
      info: health?.info,
      sample: health?.sample,
      services: domains[0],
      drivers: domains[1],
      storage: domains[2],
      batteries: domains[3],
      deviceDomains: deviceDomains,
      events: events,
      facts: facts,
    );
  }

  Future<HealthSnapshot?> _tryHealth() async {
    try {
      return await ipc.getHealthSnapshot();
    } catch (_) {
      return null;
    }
  }

  Future<InventoryDomainSnapshot?> _tryDomain(InventoryDomainId domain) async {
    try {
      return await ipc.getInventoryDomain(domain: domain);
    } catch (_) {
      return null;
    }
  }

  Future<List<TimelineEvent>> _tryEvents() async {
    final results = await Future.wait<List<TimelineEvent>>([
      _eventsFor('System'),
      _eventsFor('Application'),
    ]);

    final seen = <String>{};
    final merged = <TimelineEvent>[];
    for (final event in results[0].followedBy(results[1])) {
      final key = event.eventId.isNotEmpty
          ? event.eventId
          : '${event.channel}|${event.recordId}|${event.timestampUnixMs}';
      if (seen.add(key)) merged.add(event);
    }
    merged.sort((a, b) => b.timestampUnixMs.compareTo(a.timestampUnixMs));
    return merged;
  }

  Future<List<TimelineEvent>> _eventsFor(String channel) async {
    try {
      final snapshot = await ipc.getTimelineSnapshot(
        limit: kCheckupEventLimit,
        channel: channel,
      );
      return snapshot.events;
    } catch (_) {
      return const [];
    }
  }
}
