import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/features/checkup/checkup_input.dart';
import 'package:diagnosethat/features/checkup/checkup_models.dart';
import 'package:diagnosethat/features/checkup/checkup_rules.dart';
import 'package:diagnosethat_protocol/diagnosethat_wire.dart';

final _now = DateTime.utc(2026, 12, 2, 9);

HealthDiskHealth _disk({
  int index = 0,
  String model = 'Samsung SSD 990',
  String bus = 'NVMe',
  double? tempC,
  bool failurePredicted = false,
  int? criticalWarning,
  int? percentageUsed,
  int? availableSpare,
  int availableSpareThreshold = 10,
  int? mediaErrors,
  int? unsafeShutdowns,
  int? powerOnHours,
}) =>
    HealthDiskHealth(
      index: index,
      model: model,
      bus: bus,
      hasTempC: tempC != null,
      tempC: tempC ?? 0,
      hasFailurePredicted: failurePredicted,
      failurePredicted: failurePredicted,
      hasCriticalWarning: criticalWarning != null,
      criticalWarning: criticalWarning ?? 0,
      hasPercentageUsed: percentageUsed != null,
      percentageUsed: percentageUsed ?? 0,
      hasAvailableSpare: availableSpare != null,
      availableSpare: availableSpare ?? 100,
      availableSpareThreshold: availableSpareThreshold,
      hasMediaErrors: mediaErrors != null,
      mediaErrors: mediaErrors ?? 0,
      hasUnsafeShutdowns: unsafeShutdowns != null,
      unsafeShutdowns: unsafeShutdowns ?? 0,
      hasPowerOnHours: powerOnHours != null,
      powerOnHours: powerOnHours ?? 0,
    );

HealthVolume _volume({
  String mountPoint = 'C:',
  String label = 'Windows',
  int totalGb = 500,
  int freeGb = 250,
  HealthDriveKind kind = HealthDriveKind.fixed,
}) {
  const gb = 1024 * 1024 * 1024;
  return HealthVolume(
    mountPoint: mountPoint,
    label: label,
    fileSystem: 'NTFS',
    kind: kind,
    hasCapacity: true,
    totalBytes: totalGb * gb,
    usedBytes: (totalGb - freeGb) * gb,
  );
}

HealthSample _sample({
  List<HealthDiskHealth>? disks,
  List<HealthVolume>? volumes,
  int memoryTotalGb = 16,
  int memoryUsedGb = 6,
  int? committedGb,
  int? commitLimitGb,
  double? cpuTempC,
}) {
  const gb = 1024 * 1024 * 1024;
  return HealthSample(
    diskHealth: disks ?? [_disk()],
    volumes: volumes ?? [_volume()],
    memoryTotalBytes: memoryTotalGb * gb,
    memoryUsedBytes: memoryUsedGb * gb,
    hasCpuTempC: cpuTempC != null,
    cpuTempC: cpuTempC ?? 0,
    hasMemoryCommitted: committedGb != null,
    memoryCommittedBytes: (committedGb ?? 0) * gb,
    memoryCommitLimitBytes: (commitLimitGb ?? 0) * gb,
  );
}

InventoryDomainSnapshot _services(List<InventoryServiceEntry> services) =>
    InventoryDomainSnapshot(
      domain: InventoryDomainId.services,
      status: InventoryStatus.available,
      services: services,
    );

InventoryServiceEntry _service(String name,
        {String state = 'running', String startType = 'automatic'}) =>
    InventoryServiceEntry(
      id: name.toLowerCase(),
      displayName: name,
      state: state,
      startType: startType,
    );

InventoryDomainSnapshot _drivers(List<InventoryDriverEntry> drivers) =>
    InventoryDomainSnapshot(
      domain: InventoryDomainId.drivers,
      status: InventoryStatus.available,
      drivers: drivers,
    );

InventoryDriverEntry _driver(String name,
        {String state = 'running', String startType = 'boot'}) =>
    InventoryDriverEntry(
      id: name.toLowerCase(),
      displayName: name,
      state: state,
      startType: startType,
    );

InventoryDomainSnapshot _batteries(List<InventoryBatteryEntry> batteries) =>
    InventoryDomainSnapshot(
      domain: InventoryDomainId.battery,
      status: InventoryStatus.available,
      batteries: batteries,
    );

InventoryDomainSnapshot _devices({
  List<InventoryUsbEntry> usb = const [],
  List<InventoryPciEntry> pci = const [],
}) =>
    InventoryDomainSnapshot(
      domain: InventoryDomainId.usb,
      status: InventoryStatus.available,
      usb: usb,
      pci: pci,
    );

InventoryUsbEntry _usbDevice(String name, {int? problemCode}) =>
    InventoryUsbEntry(
      id: 'USB\\VID_0000',
      description: name,
      hasProblemCode: problemCode != null,
      problemCode: problemCode ?? 0,
    );

InventoryPciEntry _pciDevice(String name, {int? problemCode}) =>
    InventoryPciEntry(
      id: 'PCI\\VEN_0000',
      description: name,
      hasProblemCode: problemCode != null,
      problemCode: problemCode ?? 0,
    );

InventoryBatteryEntry _battery({int capacityPercent = 100}) =>
    InventoryBatteryEntry(
      id: 'bat0',
      description: 'Primary battery',
      hasCapacityPercent: true,
      capacityPercent: capacityPercent,
    );

TimelineEvent _event({
  required int winEventId,
  required String provider,
  Duration ago = const Duration(hours: 2),
  String title = '',
  String summary = '',
  String processName = '',
}) =>
    TimelineEvent(
      winEventId: winEventId,
      providerName: provider,
      timestampUnixMs: _now.subtract(ago).millisecondsSinceEpoch,
      title: title,
      summary: summary,
      processName: processName,
    );

CheckupEvaluation _evaluate({
  HealthSample? sample,
  InventoryDomainSnapshot? services,
  InventoryDomainSnapshot? drivers,
  InventoryDomainSnapshot? batteries,
  List<InventoryDomainSnapshot?>? deviceDomains,
  List<TimelineEvent> events = const [],
  bool eventsTruncated = false,
  CheckupWindowsFacts facts = const CheckupWindowsFacts(),
}) =>
    evaluateCheckup(CheckupInput(
      now: _now,
      sample: sample ?? _sample(),
      services: services ?? _services(const []),
      drivers: drivers ?? _drivers(const []),
      batteries: batteries ?? _batteries(const []),
      deviceDomains: deviceDomains ?? [_devices()],
      events: events,
      eventsTruncated: eventsTruncated,
      facts: facts,
    ));

CheckupFinding _only(CheckupEvaluation result, String ruleId) =>
    result.findings.singleWhere((f) => f.ruleId == ruleId);

void main() {
  group('clean machine', () {
    test('reports no findings and lists the checks that ran', () {
      final result = _evaluate(facts: const CheckupWindowsFacts(
        pendingReboot: false,
        secureBootEnabled: true,
      ));

      expect(result.findings, isEmpty);
      expect(result.checksRun, contains('Disk health'));
      expect(result.checksRun, contains('Free space'));
      expect(result.checksRun, contains('Service state'));
      expect(result.checksRun, contains('Secure Boot'));
    });

    test('missing sources are reported as skipped, never as passing', () {
      final result = evaluateCheckup(CheckupInput(now: _now));

      expect(result.findings, isEmpty);
      expect(result.skipped, isNotEmpty);
      expect(
        result.skipped.map((s) => s.check),
        containsAll(<String>[
          'Disk health',
          'Free space',
          'Memory pressure',
          'Service state',
          'Device state',
          'Event history',
        ]),
      );
      expect(result.checksRun, isEmpty);
    });
  });

  group('storage', () {
    test('a SMART failure prediction is critical and says to back up', () {
      final result = _evaluate(
        sample: _sample(disks: [_disk(failurePredicted: true)]),
      );
      final finding = _only(result, 'storage.smart_failure_predicted');

      expect(finding.severity, CheckupSeverity.critical);
      expect(finding.area, CheckupArea.storage);
      expect(finding.title, contains('Samsung SSD 990'));
      expect(finding.action.toLowerCase(), contains('back up'));
    });

    test('NVMe critical warning bits are decoded into plain language', () {
      final result = _evaluate(
        sample: _sample(disks: [_disk(criticalWarning: 0x08)]),
      );
      final finding = _only(result, 'storage.nvme_critical_warning');

      expect(finding.severity, CheckupSeverity.critical);
      expect(finding.detail, contains('read-only'));
    });

    test('spare blocks below the drive threshold are critical', () {
      final result = _evaluate(
        sample: _sample(disks: [
          _disk(availableSpare: 4, availableSpareThreshold: 10),
        ]),
      );

      expect(
        _only(result, 'storage.spare_below_threshold').severity,
        CheckupSeverity.critical,
      );
    });

    test('wear is a warning at 90% and a notice at 85%', () {
      final warn = _evaluate(
        sample: _sample(disks: [_disk(percentageUsed: 92)]),
      );
      final notice = _evaluate(
        sample: _sample(disks: [_disk(percentageUsed: 85)]),
      );

      expect(_only(warn, 'storage.wear_level').severity, CheckupSeverity.warning);
      expect(
        _only(notice, 'storage.wear_level').severity,
        CheckupSeverity.notice,
      );
    });

    test('media errors are a warning with the count in the title', () {
      final result = _evaluate(
        sample: _sample(disks: [_disk(mediaErrors: 12)]),
      );
      final finding = _only(result, 'storage.media_errors');

      expect(finding.severity, CheckupSeverity.warning);
      expect(finding.title, contains('12'));
    });

    test('hot drives escalate from warning to critical', () {
      final warm = _evaluate(sample: _sample(disks: [_disk(tempC: 72)]));
      final hot = _evaluate(sample: _sample(disks: [_disk(tempC: 84)]));

      expect(_only(warm, 'storage.temperature').severity, CheckupSeverity.warning);
      expect(_only(hot, 'storage.temperature').severity, CheckupSeverity.critical);
    });

    test('low free space warns at 8% and is critical at 3%', () {
      final low = _evaluate(
        sample: _sample(volumes: [_volume(totalGb: 500, freeGb: 40)]),
      );
      final critical = _evaluate(
        sample: _sample(volumes: [_volume(totalGb: 500, freeGb: 15)]),
      );

      expect(
        _only(low, 'storage.volume_low_space').severity,
        CheckupSeverity.warning,
      );
      expect(
        _only(critical, 'storage.volume_low_space').severity,
        CheckupSeverity.critical,
      );
    });

    test('removable and remote volumes are not judged for free space', () {
      final result = _evaluate(
        sample: _sample(volumes: [
          _volume(kind: HealthDriveKind.removable, totalGb: 64, freeGb: 1),
          _volume(kind: HealthDriveKind.remote, totalGb: 64, freeGb: 1),
        ]),
      );

      expect(result.findings, isEmpty);
    });
  });

  group('memory and CPU', () {
    test('high memory use is a warning, near-total use is critical', () {
      final warn = _evaluate(
        sample: _sample(memoryTotalGb: 16, memoryUsedGb: 15),
      );
      final critical = _evaluate(
        sample: _sample(memoryTotalGb: 16, memoryUsedGb: 16),
      );

      expect(_only(warn, 'memory.pressure').severity, CheckupSeverity.warning);
      expect(_only(critical, 'memory.pressure').severity, CheckupSeverity.critical);
    });

    test('commit near the limit is reported separately from RAM use', () {
      final result = _evaluate(
        sample: _sample(committedGb: 30, commitLimitGb: 31),
      );

      expect(_only(result, 'memory.commit_limit').severity,
          CheckupSeverity.warning);
    });

    test('CPU temperature warns at 90 and is critical at 100', () {
      final warm = _evaluate(sample: _sample(cpuTempC: 91));
      final hot = _evaluate(sample: _sample(cpuTempC: 101));

      expect(_only(warm, 'cpu.temperature').severity, CheckupSeverity.warning);
      expect(_only(hot, 'cpu.temperature').severity, CheckupSeverity.critical);
    });

    test('a machine without sensors says the check could not run', () {
      final result = _evaluate(sample: _sample());

      expect(
        result.skipped.map((s) => s.check),
        contains('CPU temperature'),
      );
    });
  });

  group('services, drivers and battery', () {
    test('stopped automatic services produce one grouped finding', () {
      final result = _evaluate(
        services: _services([
          _service('Windows Update', state: 'stopped'),
          _service('Print Spooler', state: 'stopped'),
          _service('Spooler', state: 'stopped', startType: 'manual'),
          _service('Audio Service'),
        ]),
      );
      final finding = _only(result, 'software.automatic_service_stopped');

      expect(finding.severity, CheckupSeverity.warning);
      expect(finding.count, 2);
      expect(finding.title, contains('2 automatic services'));
      expect(finding.evidence.map((e) => e.label), contains('Windows Update'));
    });

    test('manual and disabled services are not flagged', () {
      final result = _evaluate(
        services: _services([
          _service('Manual One', state: 'stopped', startType: 'manual'),
          _service('Off', state: 'stopped', startType: 'disabled'),
        ]),
      );

      expect(result.findings, isEmpty);
    });

    test('a stopped boot driver is a notice', () {
      final result = _evaluate(
        drivers: _drivers([_driver('iastorvd', state: 'stopped')]),
      );

      expect(
        _only(result, 'software.boot_driver_stopped').severity,
        CheckupSeverity.notice,
      );
    });

    test('battery wear below 60% is reported with design capacity context', () {
      final result = _evaluate(
        batteries: _batteries([_battery(capacityPercent: 52)]),
      );
      final finding = _only(result, 'hardware.battery_wear');

      expect(finding.severity, CheckupSeverity.notice);
      expect(finding.title, contains('52%'));
    });

    test('a healthy battery produces nothing', () {
      final result =
          _evaluate(batteries: _batteries([_battery(capacityPercent: 94)]));

      expect(result.findings, isEmpty);
    });

    test('a denied inventory read is surfaced, not treated as healthy', () {
      final result = _evaluate(
        services: InventoryDomainSnapshot(
          domain: InventoryDomainId.services,
          status: InventoryStatus.accessDenied,
        ),
      );

      expect(
        result.skipped.map((s) => s.check),
        contains('Service state'),
      );
    });
  });

  group('devices', () {
    test('a device with a driver failure is a warning with its code', () {
      final result = _evaluate(
        deviceDomains: [
          _devices(usb: [_usbDevice('USB Audio DAC', problemCode: 43)]),
        ],
      );
      final finding = _only(result, 'hardware.device_problem');

      expect(finding.severity, CheckupSeverity.warning);
      expect(finding.title, contains('USB Audio DAC'));
      expect(finding.detail, contains('reported problems'));
      expect(
        finding.evidence.single.value,
        contains('Code 43'),
      );
      expect(finding.target, CheckupTarget.inventoryDevices);
    });

    test('a disabled device is only a notice', () {
      final result = _evaluate(
        deviceDomains: [
          _devices(pci: [_pciDevice('Discrete GPU', problemCode: 22)]),
        ],
      );

      expect(
        _only(result, 'hardware.device_problem').severity,
        CheckupSeverity.notice,
      );
    });

    test('firmware-disabled and policy-blocked devices map to the right code',
        () {
      final firmware = _evaluate(
        deviceDomains: [
          _devices(usb: [_usbDevice('Fingerprint reader', problemCode: 29)]),
        ],
      );
      final blocked = _evaluate(
        deviceDomains: [
          _devices(pci: [_pciDevice('TV tuner', problemCode: 48)]),
        ],
      );

      expect(
        _only(firmware, 'hardware.device_problem').severity,
        CheckupSeverity.notice,
      );
      expect(
        _only(blocked, 'hardware.device_problem').detail,
        contains('blocked by policy'),
      );
      expect(
        _only(blocked, 'hardware.device_problem').severity,
        CheckupSeverity.warning,
      );
    });

    test('an unknown problem code still reports the number', () {
      final result = _evaluate(
        deviceDomains: [
          _devices(pci: [_pciDevice('Unknown thing', problemCode: 99)]),
        ],
      );

      expect(
        _only(result, 'hardware.device_problem').detail,
        contains('code 99'),
      );
    });

    test('one warning device outranks several notices', () {
      final result = _evaluate(
        deviceDomains: [
          _devices(
            usb: [_usbDevice('Old webcam', problemCode: 22)],
            pci: [_pciDevice('Wi-Fi adapter', problemCode: 10)],
          ),
        ],
      );
      final finding = _only(result, 'hardware.device_problem');

      expect(finding.severity, CheckupSeverity.warning);
      expect(finding.count, 2);
      expect(finding.title, contains('2 devices'));
    });

    test('a machine with no problem devices is silent but counts as checked',
        () {
      final result = _evaluate(
        deviceDomains: [
          _devices(usb: [_usbDevice('Keyboard')]),
        ],
      );

      expect(result.findings, isEmpty);
      expect(result.checksRun, contains('Device state'));
    });

    test('no readable device inventory is reported as skipped', () {
      final result = _evaluate(deviceDomains: [null, null]);

      expect(
        result.skipped.map((s) => s.check),
        contains('Device state'),
      );
    });
  });

  group('event history', () {
    test('a display driver hang is reported with what to do', () {
      final result = _evaluate(events: [
        _event(
          winEventId: 4101,
          provider: 'Display',
          title:
              'Display driver amdwddmg stopped responding and has successfully recovered.',
        ),
      ]);
      final finding = _only(result, 'hardware.display_driver_hang');

      expect(finding.severity, CheckupSeverity.warning);
      expect(finding.area, CheckupArea.graphics);
      expect(finding.title, contains('graphics driver'));
      expect(finding.action.toLowerCase(), contains('graphics driver'));
    });

    test('a non-display 4101 is not treated as a GPU hang', () {
      final result = _evaluate(events: [
        _event(winEventId: 4101, provider: 'Application Error'),
      ]);

      expect(
        result.findings.where((f) => f.ruleId == 'hardware.display_driver_hang'),
        isEmpty,
      );
    });

    test('the hang notes a hard reset logged in the same week', () {
      final result = _evaluate(events: [
        _event(winEventId: 4101, provider: 'Display'),
        _event(
          winEventId: 41,
          provider: 'Microsoft-Windows-Kernel-Power',
          ago: const Duration(hours: 1),
        ),
      ]);
      final finding = _only(result, 'hardware.display_driver_hang');

      expect(finding.detail, contains('hard reset'));
      expect(finding.count, 1);
    });

    test('a bugcheck in the window is critical', () {
      final result = _evaluate(events: [
        _event(
          winEventId: 1001,
          provider: 'Microsoft-Windows-WER-SystemErrorReporting',
          title: 'Windows blue screened (0x0000009F)',
        ),
      ]);
      final finding = _only(result, 'os.bugcheck');

      expect(finding.severity, CheckupSeverity.critical);
      expect(finding.area, CheckupArea.crashes);
    });

    test('a truncated feed states the count as a lower bound', () {
      final result = _evaluate(
        eventsTruncated: true,
        events: [
          _event(
            winEventId: 1001,
            provider: 'Microsoft-Windows-WER-SystemErrorReporting',
          ),
        ],
      );

      expect(_only(result, 'os.bugcheck').title, contains('at least 1'));
    });

    test('bugchecks older than the window are ignored', () {
      final result = _evaluate(events: [
        _event(
          winEventId: 1001,
          provider: 'Microsoft-Windows-WER-SystemErrorReporting',
          ago: const Duration(days: 9),
        ),
      ]);

      expect(result.findings, isEmpty);
    });

    test('WHEA hardware errors are critical and explain themselves', () {      final result = _evaluate(events: [
        _event(
          winEventId: 18,
          provider: 'Microsoft-Windows-WHEA-Logger',
          title: 'A corrected hardware error occurred',
        ),
      ]);
      final finding = _only(result, 'hardware.whea_errors');

      expect(finding.severity, CheckupSeverity.critical);
      expect(finding.detail.toLowerCase(), contains('hardware'));
      expect(finding.action.toLowerCase(), contains('bios'));
    });

    test('unexpected shutdowns are a warning', () {
      final result = _evaluate(events: [
        _event(winEventId: 41, provider: 'Microsoft-Windows-Kernel-Power'),
      ]);

      expect(
        _only(result, 'os.unexpected_shutdown').severity,
        CheckupSeverity.warning,
      );
    });

    test('application crashes are grouped and named', () {
      final result = _evaluate(events: [
        _event(
          winEventId: 1000,
          provider: 'Application Error',
          processName: 'explorer.exe',
        ),
        _event(
          winEventId: 1000,
          provider: 'Application Error',
          processName: 'explorer.exe',
          ago: const Duration(hours: 5),
        ),
        _event(
          winEventId: 1000,
          provider: 'Application Error',
          processName: 'game.exe',
          ago: const Duration(hours: 6),
        ),
      ]);
      final finding = _only(result, 'software.application_crash');

      expect(finding.count, 3);
      expect(finding.detail, contains('explorer.exe'));
    });

    test('service control manager failures are a warning', () {
      final result = _evaluate(events: [
        _event(
          winEventId: 7031,
          provider: 'Service Control Manager',
          title: 'The Print Spooler service terminated unexpectedly',
        ),
      ]);

      expect(
        _only(result, 'os.service_failure').severity,
        CheckupSeverity.warning,
      );
    });

    test('disk errors from the storage stack are a warning', () {
      final result = _evaluate(events: [
        _event(winEventId: 153, provider: 'disk'),
        _event(winEventId: 55, provider: 'Ntfs'),
      ]);

      // 55 is deliberately not in the I/O error set — only 153 counts here.
      expect(_only(result, 'storage.event_errors').count, 1);
    });
  });

  group('windows facts', () {
    test('a pending reboot is a notice naming the reason', () {
      final result = _evaluate(facts: const CheckupWindowsFacts(
        pendingReboot: true,
        pendingRebootReasons: ['Servicing'],
        secureBootEnabled: true,
      ));
      final finding = _only(result, 'os.pending_reboot');

      expect(finding.severity, CheckupSeverity.notice);
      expect(finding.detail, contains('Servicing'));
    });

    test('Secure Boot off is a notice, on is silent', () {
      final off = _evaluate(facts: const CheckupWindowsFacts(
        pendingReboot: false,
        secureBootEnabled: false,
      ));
      final on = _evaluate(facts: const CheckupWindowsFacts(
        pendingReboot: false,
        secureBootEnabled: true,
      ));

      expect(_only(off, 'security.secure_boot_off').severity,
          CheckupSeverity.notice);
      expect(on.findings, isEmpty);
    });
  });

  group('report', () {
    test('findings are sorted worst first', () {
      final result = _evaluate(
        sample: _sample(disks: [_disk(failurePredicted: true, tempC: 74)]),
        facts: const CheckupWindowsFacts(
          pendingReboot: true,
          secureBootEnabled: false,
        ),
      );

      final severities = result.findings.map((f) => f.severity.index).toList();
      expect(severities, orderedEquals([...severities]..sort()));
      expect(result.findings.first.severity, CheckupSeverity.critical);
    });

    test('headline states the count when several things need attention', () {
      final report = CheckupReport(
        generatedAt: _now,
        duration: const Duration(milliseconds: 900),
        checksRun: const ['Disk health', 'Memory pressure'],
        findings: const [
          CheckupFinding(
            ruleId: 'a',
            severity: CheckupSeverity.warning,
            area: CheckupArea.storage,
            title: 'Disk is warm',
            detail: '',
            action: '',
          ),
          CheckupFinding(
            ruleId: 'b',
            severity: CheckupSeverity.notice,
            area: CheckupArea.operatingSystem,
            title: 'Update is waiting',
            detail: '',
            action: '',
          ),
        ],
      );

      expect(report.verdict, CheckupSeverity.warning);
      expect(report.headline, '2 things to look at.');
      expect(report.countOf(CheckupSeverity.warning), 1);
    });

    test('a clean report says so', () {
      final report = CheckupReport(
        generatedAt: _now,
        duration: Duration.zero,
        checksRun: const ['Disk health'],
        findings: const [],
      );

      expect(report.isClean, isTrue);
      expect(report.headline, 'The check passed.');
    });
  });
}

