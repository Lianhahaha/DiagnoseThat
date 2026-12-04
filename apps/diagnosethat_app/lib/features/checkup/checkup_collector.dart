/// Gathers read-only inputs for the System Checkup.
///
/// This layer only moves data. Decisions live in [evaluateCheckup], so a failed
/// read becomes `null` and the rules report the gap instead of a false pass.
library;

import 'package:diagnosethat_protocol/diagnosethat_wire.dart';

import '../../ipc/diagnosethat_ipc_client.dart';
import 'checkup_input.dart';
import 'checkup_rules.dart' show kCheckupEventWindow;

/// User-visible progress text, in the order the work happens.
abstract final class CheckupSteps {
  static const start = 'Connecting to DiagnoseThatService';
  static const hardware = 'Reading hardware health';
  static const inventory = 'Reading services, drivers and storage';
  static const events = 'Reading recent Windows events';
  static const windows = 'Checking Windows state';
  static const evaluate = 'Ranking what needs attention';
}

typedef CheckupStepCallback = void Function(String step);
typedef CheckupFactsReader = Future<CheckupWindowsFacts> Function();

/// How many events per channel the checkup pulls. The service filters by the
/// checkup window first, so this is the cap inside that window; 500 is the
/// service's maximum.
const int kCheckupEventLimit = 500;

/// Per-source ceiling. Inventory and health are cached in the service, so a
/// read that takes longer than this is stuck, not busy.
const Duration kCheckupSourceTimeout = Duration(seconds: 12);

/// Timeline reads two channels and may walk a large log on first run.
const Duration kCheckupEventTimeout = Duration(seconds: 20);

/// Registry reads are local and synchronous; this only exists to bound a stall.
const Duration kCheckupFactsTimeout = Duration(seconds: 3);

class CheckupCollector {
  CheckupCollector({
    required this.ipc,
    this.factsReader,
  });

  final DiagnoseThatIpcClient ipc;

  /// Injectable so tests and non-Windows hosts can supply fixed facts.
  final CheckupFactsReader? factsReader;

  /// Every source is dispatched at once and each one is bounded, so a single
  /// slow collector costs its own timeout instead of serialising the scan.
  Future<CheckupInput> collect({
    CheckupStepCallback? onStep,
    DateTime? now,
  }) async {
    if (ipc.status.state != IpcConnectionState.connected) {
      throw StateError(
        'DiagnoseThatService is not running, so there is nothing to inspect yet. '
        'Start the service and run the checkup again.',
      );
    }

    // All of these are in flight together; only the step label waits.
    onStep?.call(CheckupSteps.hardware);
    final healthFuture = _tryHealth();
    final domainsFuture = Future.wait<InventoryDomainSnapshot?>([
      _tryDomain(InventoryDomainId.services),
      _tryDomain(InventoryDomainId.drivers),
      _tryDomain(InventoryDomainId.storage),
      _tryDomain(InventoryDomainId.battery),
    ]);
    final deviceDomainsFuture = Future.wait<InventoryDomainSnapshot?>([
      _tryDomain(InventoryDomainId.usb),
      _tryDomain(InventoryDomainId.pci),
      _tryDomain(InventoryDomainId.displays),
      _tryDomain(InventoryDomainId.audio),
      _tryDomain(InventoryDomainId.bluetooth),
    ]);
    onStep?.call(CheckupSteps.inventory);
    onStep?.call(CheckupSteps.events);
    final effectiveNow = now ?? DateTime.now();
    final windowStartMs = effectiveNow
        .subtract(kCheckupEventWindow)
        .millisecondsSinceEpoch;
    final eventsFuture = _tryEvents(windowStartMs);
    final factsFuture = _tryFacts();

    final health = await healthFuture;
    onStep?.call(CheckupSteps.windows);
    final domains = await domainsFuture;
    final deviceDomains = await deviceDomainsFuture;
    final events = await eventsFuture;
    final facts = await factsFuture;

    return CheckupInput(
      now: effectiveNow,
      info: health?.info,
      sample: health?.sample,
      services: domains[0],
      drivers: domains[1],
      storage: domains[2],
      batteries: domains[3],
      deviceDomains: deviceDomains,
      events: events.events,
      eventsTruncated: events.truncated,
      facts: facts,
    );
  }

  Future<HealthSnapshot?> _tryHealth() => _bounded(
        ipc.getHealthSnapshot(),
        kCheckupSourceTimeout,
      );

  Future<InventoryDomainSnapshot?> _tryDomain(InventoryDomainId domain) =>
      _bounded(
        ipc.getInventoryDomain(domain: domain),
        kCheckupSourceTimeout,
      );

  Future<CheckupWindowsFacts> _tryFacts() async {
    final reader = factsReader;
    if (reader == null) return const CheckupWindowsFacts();
    final result = await _bounded(reader(), kCheckupFactsTimeout);
    return result ?? const CheckupWindowsFacts();
  }

  /// A source that hangs must not hold the whole report hostage.
  Future<T?> _bounded<T>(Future<T> future, Duration limit) async {
    try {
      return await future.timeout(limit);
    } catch (_) {
      return null;
    }
  }

  Future<({List<TimelineEvent> events, bool truncated})> _tryEvents(
    int sinceUnixMs,
  ) async {
    final results = await Future.wait<({List<TimelineEvent> events, bool truncated})>([
      _eventsFor('System', sinceUnixMs),
      _eventsFor('Application', sinceUnixMs),
    ]);

    final seen = <String>{};
    final merged = <TimelineEvent>[];
    for (final event in results[0].events.followedBy(results[1].events)) {
      final key = event.eventId.isNotEmpty
          ? event.eventId
          : '${event.channel}|${event.recordId}|${event.timestampUnixMs}';
      if (seen.add(key)) merged.add(event);
    }
    merged.sort((a, b) => b.timestampUnixMs.compareTo(a.timestampUnixMs));
    return (
      events: merged,
      truncated: results.any((result) => result.truncated),
    );
  }

  Future<({List<TimelineEvent> events, bool truncated})> _eventsFor(
    String channel,
    int sinceUnixMs,
  ) async {
    final snapshot = await _bounded(
      ipc.getTimelineSnapshot(
        limit: kCheckupEventLimit,
        channel: channel,
        sinceUnixMs: sinceUnixMs,
      ),
      kCheckupEventTimeout,
    );
    final events = snapshot?.events ?? const <TimelineEvent>[];
    // A full page means the log may hold older events we never asked for.
    return (events: events, truncated: events.length >= kCheckupEventLimit);
  }
}
