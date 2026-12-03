/// The rules behind the System Checkup.
///
/// One rule = one thing a person can act on. Rules never mutate anything and
/// never invent values: a missing source becomes a [CheckupSkipped] entry so a
/// clean report cannot silently mean "we did not look".
library;

import 'package:diagnosethat_protocol/diagnosethat_wire.dart';

import 'checkup_input.dart';
import 'checkup_models.dart';

// Thresholds, named. Each one is a judgement call documented next to its use.
// They are product heuristics, not vendor guarantees; Microsoft's own guidance
// only exists for free space (<10% low) and NVMe spare below threshold.
const double kDiskTempWarnC = 70;
const double kDiskTempCriticalC = 80;
const double kVolumeLowFreeFraction = 0.10;
const double kVolumeCriticalFreeFraction = 0.05;
const double kCpuTempWarnC = 90;
const double kCpuTempCriticalC = 100;
const int kNvmeWearNoticePercent = 80;
const int kNvmeWearWarnPercent = 90;
const int kUnsafeShutdownNotice = 50;
const double kMemoryUsedWarnFraction = 0.90;
const double kMemoryCommitWarnFraction = 0.95;
const int kMaxListedServices = 5;

/// How far back event-based rules look.
const Duration kCheckupEventWindow = Duration(days: 7);

/// Event IDs are matched on provider + ID, never on message text, because
/// messages are localised and change between Windows versions. The sets below
/// are Microsoft-Windows-Kernel-Power, EventLog, Application Error/Hang,
/// .NET Runtime, Service Control Manager, disk/Ntfs and WHEA-Logger events
/// documented on Microsoft Learn (checked 2026-12-03).

/// Bugchecks are reported by WER-SystemErrorReporting as Event ID 1001.
const int kEventBugCheck = 1001;
/// Kernel-Power 41 and EventLog 6008 both mean "Windows did not shut down".
const int kEventKernelPowerUnexpected = 41;
const int kEventLogUnexpectedShutdown = 6008;
/// Application Error / Application Hang / .NET Runtime.
const Set<int> kEventApplicationFailure = {1000, 1002, 1026};
/// Service Control Manager failure and recovery events.
const Set<int> kEventServiceFailure = {7000, 7001, 7009, 7011, 7023, 7024, 7031, 7034, 7043};
/// Storage driver I/O and bad-block events.
const Set<int> kEventDiskError = {7, 11, 15, 51, 129, 153};
/// WHEA corrected/uncorrected hardware errors.
const Set<int> kEventWheaFailure = {1, 17, 18, 19, 46, 47};

/// Display driver TDR: the GPU stopped responding and Windows restarted the
/// driver. Provider is "Display" (or "Microsoft-Windows-Display").
const Set<int> kEventDisplayHang = {4101, 4102, 4104};

const Map<int, String> _nvmeCriticalWarningBits = {
  // NVMe Base Specification, "Critical Warning" (bit 0 is the LSB).
  0x01: 'Available spare space is below the threshold',
  0x02: 'Temperature is outside the safe range',
  0x04: 'The drive reports degraded reliability',
  0x08: 'The drive has switched to read-only mode',
  0x10: 'The volatile memory backup failed',
  0x20: 'The persistent memory region is read-only',
};

class CheckupEvaluation {
  const CheckupEvaluation({
    required this.findings,
    required this.checksRun,
    required this.skipped,
  });

  final List<CheckupFinding> findings;
  final List<String> checksRun;
  final List<CheckupSkipped> skipped;
}

/// Runs every rule and returns findings ordered worst first.
CheckupEvaluation evaluateCheckup(CheckupInput input) {
  final findings = <CheckupFinding>[];
  final run = <String>[];
  final skipped = <CheckupSkipped>[];

  void did(String check) => run.add(check);
  void couldNot(String check, String reason) =>
      skipped.add(CheckupSkipped(check: check, reason: reason));

  // --- Storage: SMART / NVMe health ---------------------------------------
  if (input.disks.isEmpty) {
    couldNot(
      'Disk health',
      'No SMART or NVMe health data was returned. External USB enclosures and '
      'some RAID controllers cannot pass it through.',
    );
  } else {
    did('Disk health');
    for (final disk in input.disks) {
      findings.addAll(_diskFindings(disk));
    }
  }

  // --- Storage: free space ------------------------------------------------
  if (input.volumes.isEmpty) {
    couldNot('Free space', 'No fixed volumes were reported.');
  } else {
    did('Free space');
    for (final volume in input.volumes) {
      final finding = _volumeFinding(volume);
      if (finding != null) findings.add(finding);
    }
  }

  // --- Memory pressure ----------------------------------------------------
  final sample = input.sample;
  if (sample == null || sample.memoryTotalBytes <= 0) {
    couldNot('Memory pressure', 'The service did not return a memory sample.');
  } else {
    did('Memory pressure');
    findings.addAll(_memoryFindings(sample));
    final temp = _cpuTemperatureFinding(sample);
    if (sample.hasCpuTempC) {
      did('CPU temperature');
      if (temp != null) findings.add(temp);
    } else {
      couldNot(
        'CPU temperature',
        'The firmware did not expose a CPU temperature sensor.',
      );
    }
  }

  // --- Services -----------------------------------------------------------
  findings.addAll(_serviceFindings(input, did, couldNot));

  // --- Drivers ------------------------------------------------------------
  findings.addAll(_driverFindings(input, did, couldNot));

  // --- Devices ------------------------------------------------------------
  findings.addAll(_deviceFindings(input, did, couldNot));

  // --- Battery ------------------------------------------------------------
  findings.addAll(_batteryFindings(input, did, couldNot));

  // --- Event history ------------------------------------------------------
  if (input.events.isEmpty) {
    couldNot(
      'Event history',
      'No recent System or Application events were available.',
    );
  } else {
    did('Event history');
    findings.addAll(_eventFindings(input));
  }

  // --- Windows state ------------------------------------------------------
  if (input.facts.pendingReboot == null) {
    couldNot('Pending reboot', 'Windows did not report its reboot state.');
  } else {
    did('Pending reboot');
    final pending = _pendingRebootFinding(input);
    if (pending != null) findings.add(pending);
  }

  if (input.facts.secureBootEnabled == null) {
    couldNot(
      'Secure Boot',
      'Secure Boot state is unavailable on this firmware or Windows edition.',
    );
  } else {
    did('Secure Boot');
    final secureBoot = _secureBootFinding(input);
    if (secureBoot != null) findings.add(secureBoot);
  }

  findings.sort((a, b) {
    final bySeverity = a.severity.index.compareTo(b.severity.index);
    if (bySeverity != 0) return bySeverity;
    return a.area.index.compareTo(b.area.index);
  });

  return CheckupEvaluation(
    findings: List.unmodifiable(findings),
    checksRun: List.unmodifiable(run),
    skipped: List.unmodifiable(skipped),
  );
}

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------

List<CheckupFinding> _diskFindings(HealthDiskHealth disk) {
  final findings = <CheckupFinding>[];
  final name = _diskName(disk);
  final evidence = <CheckupEvidence>[
    CheckupEvidence('Drive', name),
    if (disk.bus.isNotEmpty) CheckupEvidence('Bus', disk.bus),
    if (disk.hasPowerOnHours)
      CheckupEvidence('Power-on hours', _hours(disk.powerOnHours)),
  ];

  if (disk.hasFailurePredicted && disk.failurePredicted) {
    findings.add(CheckupFinding(
      ruleId: 'storage.smart_failure_predicted',
      severity: CheckupSeverity.critical,
      area: CheckupArea.storage,
      title: '$name says it is failing',
      detail:
          'The drive\'s own SMART health check has raised a failure prediction. '
          'That flag usually means mechanical or media failure is underway.',
      action:
          'Back up what matters from this drive now, and plan to replace it. '
          'DiagnoseThat will not touch the disk for you.',
      target: CheckupTarget.healthDisk,
      evidence: evidence,
    ));
  }

  if (disk.hasCriticalWarning && disk.criticalWarning != 0) {
    findings.add(CheckupFinding(
      ruleId: 'storage.nvme_critical_warning',
      severity: CheckupSeverity.critical,
      area: CheckupArea.storage,
      title: '$name reports a critical warning',
      detail: _decodeNvmeWarning(disk.criticalWarning),
      action:
          'Back up, then check the drive with the vendor\'s own tool '
          '(Samsung Magician, Crucial Storage Executive, WD Dashboard).',
      target: CheckupTarget.healthDisk,
      evidence: [
        ...evidence,
        CheckupEvidence(
          'Warning bits',
          '0x${disk.criticalWarning.toRadixString(16).padLeft(2, '0')}',
        ),
      ],
    ));
  }

  if (disk.hasAvailableSpare &&
      disk.availableSpareThreshold > 0 &&
      disk.availableSpare < disk.availableSpareThreshold) {
    findings.add(CheckupFinding(
      ruleId: 'storage.spare_below_threshold',
      severity: CheckupSeverity.critical,
      area: CheckupArea.storage,
      title: '$name has run out of spare flash blocks',
      detail:
          'Only ${disk.availableSpare}% of spare blocks remain, below the '
          '${disk.availableSpareThreshold}% the drive considers safe. Writes '
          'may start to fail.',
      action: 'Back up now and replace the drive.',
      target: CheckupTarget.healthDisk,
      evidence: evidence,
    ));
  }

  if (disk.hasPercentageUsed) {
    final used = disk.percentageUsed;
    final severity = used >= kNvmeWearWarnPercent
        ? CheckupSeverity.warning
        : used >= kNvmeWearNoticePercent
            ? CheckupSeverity.notice
            : null;
    if (severity != null) {
      findings.add(CheckupFinding(
        ruleId: 'storage.wear_level',
        severity: severity,
        area: CheckupArea.storage,
        title: '$name has used $used% of its write endurance',
        detail:
            'Flash cells wear out as they are written. The drive counts how '
            'much of its rated endurance is gone.',
        action:
            'Nothing to do today, but keep backups current and avoid putting '
            'this drive in a heavy write workload.',
        target: CheckupTarget.healthDisk,
        evidence: evidence,
      ));
    }
  }

  if (disk.hasMediaErrors && disk.mediaErrors > 0) {
    findings.add(CheckupFinding(
      ruleId: 'storage.media_errors',
      severity: CheckupSeverity.warning,
      area: CheckupArea.storage,
      title: '$name has logged ${disk.mediaErrors} media errors',
      detail:
          'The drive could not read or write some blocks and had to recover. '
          'A few can be normal; a rising count is not.',
      action:
          'Run a full surface scan with the vendor tool and keep a verified '
          'backup. If the count grows, replace the drive.',
      target: CheckupTarget.healthDisk,
      evidence: evidence,
    ));
  }

  if (disk.hasTempC) {
    final severity = disk.tempC >= kDiskTempCriticalC
        ? CheckupSeverity.critical
        : disk.tempC >= kDiskTempWarnC
            ? CheckupSeverity.warning
            : null;
    if (severity != null) {
      findings.add(CheckupFinding(
        ruleId: 'storage.temperature',
        severity: severity,
        area: CheckupArea.storage,
        title: '$name is running at ${disk.tempC.toStringAsFixed(0)} °C',
        detail:
            'Above $kDiskTempWarnC\u00a0°C a drive starts throttling, and '
            'sustained heat shortens its life.',
        action:
            'Improve airflow around the drive. On a laptop, check that the '
            'intake and vents are clear and the fan is working.',
        target: CheckupTarget.healthDisk,
        evidence: [
          ...evidence,
          CheckupEvidence('Temperature', '${disk.tempC.toStringAsFixed(0)} °C'),
        ],
      ));
    }
  }

  if (disk.hasUnsafeShutdowns && disk.unsafeShutdowns >= kUnsafeShutdownNotice) {
    findings.add(CheckupFinding(
      ruleId: 'storage.unsafe_shutdowns',
      severity: CheckupSeverity.notice,
      area: CheckupArea.storage,
      title: '$name has counted ${disk.unsafeShutdowns} unclean shutdowns',
      detail:
          'Every power cut and hard reset costs the drive a little recovery '
          'work. A high count hints at unstable power or repeated hangs.',
      action:
          'On a desktop, consider a UPS. Otherwise look for repeated bugchecks '
          'or power-loss events in the Timeline.',
      target: CheckupTarget.healthDisk,
      evidence: evidence,
    ));
  }

  return findings;
}

String _decodeNvmeWarning(int bits) {
  final reasons = <String>[];
  for (final entry in _nvmeCriticalWarningBits.entries) {
    if (bits & entry.key != 0) reasons.add(entry.value);
  }
  if (reasons.isEmpty) return 'The drive raised a warning it does not explain.';
  return '${reasons.join('. ')}.';
}

String _diskName(HealthDiskHealth disk) {
  if (disk.model.isNotEmpty) return disk.model;
  return 'Disk ${disk.index}';
}

String _hours(int hours) {
  if (hours < 100) return '$hours h';
  final days = hours / 24;
  return '${hours.toString()} h (${days.toStringAsFixed(0)} days)';
}

CheckupFinding? _volumeFinding(HealthVolume volume) {
  if (volume.kind != HealthDriveKind.fixed &&
      volume.kind != HealthDriveKind.unspecified) {
    return null;
  }
  final freeBytes = volume.totalBytes - volume.usedBytes;
  final freeFraction = freeBytes / volume.totalBytes;
  final critical = freeFraction < kVolumeCriticalFreeFraction;
  final low = freeFraction < kVolumeLowFreeFraction;
  if (!low) return null;

  final label = volume.label.isNotEmpty
      ? '${volume.label} (${volume.mountPoint})'
      : volume.mountPoint;
  return CheckupFinding(
    ruleId: 'storage.volume_low_space',
    severity: critical ? CheckupSeverity.critical : CheckupSeverity.warning,
    area: CheckupArea.storage,
    title: '$label has ${(freeFraction * 100).toStringAsFixed(1)}% free',
    detail: critical
        ? 'Windows needs room for update staging, paging and temporary files. '
            'Below 5% programs start failing in ways that look unrelated.'
        : 'Below 10% free, Windows Update and System Restore start to struggle.',
    action:
        'Free space in Settings → System → Storage, or move large files to '
        'another drive.',
    target: CheckupTarget.healthDisk,
    evidence: [
      CheckupEvidence('Volume', label),
      CheckupEvidence('Free', _bytes(freeBytes)),
      CheckupEvidence('Total', _bytes(volume.totalBytes)),
      if (volume.fileSystem.isNotEmpty)
        CheckupEvidence('File system', volume.fileSystem),
    ],
  );
}

String _bytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

// ---------------------------------------------------------------------------
// Memory and CPU
// ---------------------------------------------------------------------------

List<CheckupFinding> _memoryFindings(HealthSample sample) {
  final findings = <CheckupFinding>[];
  final total = sample.memoryTotalBytes;
  final used = sample.memoryUsedBytes;
  if (total > 0 && used > 0) {
    final fraction = used / total;
    if (fraction >= kMemoryUsedWarnFraction) {
      findings.add(CheckupFinding(
        ruleId: 'memory.pressure',
        severity: fraction >= 0.97
            ? CheckupSeverity.critical
            : CheckupSeverity.warning,
        area: CheckupArea.memory,
        title: 'Memory is ${(fraction * 100).toStringAsFixed(0)}% full',
        detail:
            'Windows is paging to disk to keep up. That is what makes a machine '
            'feel slow without showing high CPU.',
        action:
            'Close what you are not using, or find the culprit on System '
            'Health → Memory. The per-process list is sorted by usage.',
        target: CheckupTarget.healthMemory,
        evidence: [
          CheckupEvidence('In use', _bytes(used)),
          CheckupEvidence('Installed', _bytes(total)),
        ],
      ));
    }
  }

  if (sample.hasMemoryCommitted &&
      sample.memoryCommitLimitBytes > 0 &&
      sample.memoryCommittedBytes / sample.memoryCommitLimitBytes >=
          kMemoryCommitWarnFraction) {
    findings.add(CheckupFinding(
      ruleId: 'memory.commit_limit',
      severity: CheckupSeverity.warning,
      area: CheckupArea.memory,
      title: 'Committed memory is close to the limit',
      detail:
          'Commit is RAM plus page file. When it runs out, programs are '
          'refused memory and crash or fail to start.',
      action:
          'Close memory-heavy apps, or raise the page file size in System '
          'Properties → Advanced → Performance.',
      target: CheckupTarget.healthMemory,
      evidence: [
        CheckupEvidence('Committed', _bytes(sample.memoryCommittedBytes)),
        CheckupEvidence('Limit', _bytes(sample.memoryCommitLimitBytes)),
      ],
    ));
  }

  return findings;
}

CheckupFinding? _cpuTemperatureFinding(HealthSample sample) {
  if (!sample.hasCpuTempC) return null;
  final temp = sample.cpuTempC;
  final severity = temp >= kCpuTempCriticalC
      ? CheckupSeverity.critical
      : temp >= kCpuTempWarnC
          ? CheckupSeverity.warning
          : null;
  if (severity == null) return null;

  return CheckupFinding(
    ruleId: 'cpu.temperature',
    severity: severity,
    area: CheckupArea.processor,
    title: 'CPU is at ${temp.toStringAsFixed(0)} °C',
    detail:
        'Sustained heat above ${kCpuTempWarnC.toStringAsFixed(0)}\u00a0°C makes '
        'the processor throttle, so the machine gets slower exactly when it is '
        'busy.',
    action:
        'Check the cooler and thermal paste on a desktop; clean the vents and '
        'fan on a laptop. Confirm the fan is actually spinning.',
    target: CheckupTarget.healthCpu,
    evidence: [
      CheckupEvidence('Package temperature', '${temp.toStringAsFixed(0)} °C'),
    ],
  );
}

// ---------------------------------------------------------------------------
// Services, drivers, battery
// ---------------------------------------------------------------------------

List<CheckupFinding> _serviceFindings(
  CheckupInput input,
  void Function(String) did,
  void Function(String, String) couldNot,
) {
  final domain = input.services;
  if (domain == null) {
    couldNot('Service state', 'The service inventory could not be read.');
    return const [];
  }
  if (domain.status != InventoryStatus.available &&
      domain.status != InventoryStatus.partial) {
    couldNot(
      'Service state',
      'Windows refused or failed the service inventory read '
      '(${domain.statusDetail.isEmpty ? domain.status.name : domain.statusDetail}).',
    );
    return const [];
  }
  did('Service state');

  final stopped = domain.services
      .where((s) =>
          s.startType.toLowerCase() == 'automatic' &&
          s.state.toLowerCase() == 'stopped')
      .toList()
    ..sort((a, b) => a.displayName.compareTo(b.displayName));
  if (stopped.isEmpty) return const [];

  final listed = stopped.take(kMaxListedServices).toList(growable: false);
  return [
    CheckupFinding(
      ruleId: 'software.automatic_service_stopped',
      severity: CheckupSeverity.warning,
      area: CheckupArea.software,
      title: stopped.length == 1
          ? '${listed.single.displayName} is set to start automatically but is stopped'
          : '${stopped.length} automatic services are not running',
      detail:
          'These services are configured to run whenever Windows starts. Some '
          'stop on purpose until something needs them, so check the names you '
          'recognise before worrying.',
      action:
          'Open Services (services.msc), right-click one, and read its status. '
          'DiagnoseThat will not start or stop anything for you.',
      target: CheckupTarget.inventoryServices,
      count: stopped.length,
      evidence: [
        for (final service in listed)
          CheckupEvidence(
            service.displayName.isEmpty ? service.id : service.displayName,
            service.state,
          ),
        if (stopped.length > listed.length)
          CheckupEvidence('Also stopped', '${stopped.length - listed.length} more'),
      ],
    ),
  ];
}

List<CheckupFinding> _driverFindings(
  CheckupInput input,
  void Function(String) did,
  void Function(String, String) couldNot,
) {
  final domain = input.drivers;
  if (domain == null) {
    couldNot('Driver state', 'The driver inventory could not be read.');
    return const [];
  }
  if (domain.status != InventoryStatus.available &&
      domain.status != InventoryStatus.partial) {
    couldNot(
      'Driver state',
      'Windows refused or failed the driver inventory read '
      '(${domain.statusDetail.isEmpty ? domain.status.name : domain.statusDetail}).',
    );
    return const [];
  }
  did('Driver state');

  final notLoaded = domain.drivers
      .where((d) {
        final start = d.startType.toLowerCase();
        return (start == 'boot' || start == 'system') &&
            d.state.toLowerCase() == 'stopped';
      })
      .toList()
    ..sort((a, b) => a.displayName.compareTo(b.displayName));
  if (notLoaded.isEmpty) return const [];

  final listed = notLoaded.take(kMaxListedServices).toList(growable: false);
  return [
    CheckupFinding(
      ruleId: 'software.boot_driver_stopped',
      severity: CheckupSeverity.notice,
      area: CheckupArea.hardware,
      title: notLoaded.length == 1
          ? '${listed.single.displayName} is a boot driver that is not running'
          : '${notLoaded.length} boot-time drivers are not running',
      detail:
          'Boot and system drivers load before Windows finishes starting. If '
          'one is listed as stopped, the device behind it may be missing in '
          'Device Manager.',
      action:
          'Open Device Manager and look for devices with a warning triangle. '
          'Update that device\'s driver from the vendor, not from a driver pack.',
      target: CheckupTarget.inventoryDrivers,
      count: notLoaded.length,
      evidence: [
        for (final driver in listed)
          CheckupEvidence(
            driver.displayName.isEmpty ? driver.id : driver.displayName,
            driver.state,
          ),
      ],
    ),
  ];
}

// ---------------------------------------------------------------------------
// Devices
// ---------------------------------------------------------------------------

List<CheckupFinding> _deviceFindings(
  CheckupInput input,
  void Function(String) did,
  void Function(String, String) couldNot,
) {
  if (input.deviceDomains.isEmpty ||
      input.deviceDomains.every((domain) => domain == null)) {
    couldNot('Device state', 'The device inventory could not be read.');
    return const [];
  }

  final problems = <({String name, int code})>[];
  var readAnything = false;
  for (final domain in input.deviceDomains) {
    if (domain == null) continue;
    if (domain.status != InventoryStatus.available &&
        domain.status != InventoryStatus.partial) {
      continue;
    }
    readAnything = true;
    for (final device in domain.usb) {
      if (device.hasProblemCode && device.problemCode != 0) {
        problems.add((
          name: device.description.isEmpty ? device.id : device.description,
          code: device.problemCode,
        ));
      }
    }
    for (final device in domain.pci) {
      if (device.hasProblemCode && device.problemCode != 0) {
        problems.add((
          name: device.description.isEmpty ? device.id : device.description,
          code: device.problemCode,
        ));
      }
    }
    for (final device in [
      ...domain.displays,
      ...domain.audio,
      ...domain.bluetooth,
    ]) {
      if (device.hasProblemCode && device.problemCode != 0) {
        problems.add((
          name: device.description.isEmpty ? device.id : device.description,
          code: device.problemCode,
        ));
      }
    }
  }

  if (!readAnything) {
    couldNot(
      'Device state',
      'Windows refused or failed the device inventory read.',
    );
    return const [];
  }
  did('Device state');
  if (problems.isEmpty) return const [];

  problems.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final warningCount =
      problems.where((p) => !_deviceNoticeCodes.contains(p.code)).length;
  final severity =
      warningCount > 0 ? CheckupSeverity.warning : CheckupSeverity.notice;
  final listed = problems.take(kMaxListedServices).toList(growable: false);
  final first = listed.first;

  return [
    CheckupFinding(
      ruleId: 'hardware.device_problem',
      severity: severity,
      area: CheckupArea.hardware,
      title: problems.length == 1
          ? '${first.name} has a driver problem'
          : '${problems.length} devices have driver problems',
      detail: problems.length == 1
          ? 'Device Manager shows a warning for it: '
              '${_deviceProblemLabels[first.code] ?? 'Windows reported code ${first.code}'}.'
          : 'Device Manager shows warnings for them. '
              'The first is ${first.name}: '
              '${_deviceProblemLabels[first.code] ?? 'code ${first.code}'}.',
      action:
          'Open Device Manager and look for the yellow triangle. Right-click '
          'the device, then update or uninstall and reinstall its driver using '
          'the PC or device maker\'s own download.',
      target: CheckupTarget.inventoryDevices,
      count: problems.length,
      evidence: [
        for (final problem in listed)
          CheckupEvidence(
            problem.name,
            'Code ${problem.code}',
          ),
        if (problems.length > listed.length)
          CheckupEvidence(
            'Also affected',
            '${problems.length - listed.length} more devices',
          ),
      ],
    ),
  ];
}

// ---------------------------------------------------------------------------
// Device problem codes
// ---------------------------------------------------------------------------

/// Windows device problem codes (CM_PROB_*), in Device Manager's language.
///
/// Source: Microsoft Learn, "Device Manager Error Messages" (Cfg.h CM_PROB_*),
/// checked 2026-12-03. Codes not listed here fall back to "unknown problem".
const Map<int, String> _deviceProblemLabels = {
  1: 'Windows has not configured it',
  3: 'Windows ran out of memory while loading it',
  9: 'its device information is not valid',
  10: 'it cannot start',
  12: 'it cannot find free resources',
  14: 'it needs a restart to finish setup',
  16: 'only part of its resources could be assigned',
  18: 'its driver must be reinstalled',
  19: 'its registry information is incomplete or damaged',
  21: 'Windows is removing it',
  22: 'it is disabled',
  24: 'it is not present',
  28: 'its drivers are not installed',
  29: 'it was disabled in firmware',
  31: 'Windows could not load its drivers',
  32: 'its driver is disabled',
  33: 'its resource translation failed',
  34: 'it needs a configuration Windows cannot set',
  35: 'its firmware device table is incomplete',
  36: 'its interrupt translation failed',
  37: 'its driver could not initialise',
  38: 'its driver failed to unload previously',
  39: 'its driver is corrupted or missing',
  40: 'its driver service entry is invalid',
  41: 'a driver loaded but no device appeared',
  42: 'a duplicate device instance exists',
  43: 'Windows stopped it because it reported problems',
  44: 'it shut down because of a driver or hardware problem',
  45: 'it is not connected right now',
  46: 'Windows is shutting down',
  47: 'it is waiting to be safely removed',
  48: 'its driver is blocked by policy',
  49: 'the registry is too large to load its driver',
  50: 'Windows could not apply its settings',
  51: 'it is waiting for another driver',
  52: 'its driver is not digitally signed',
  53: 'it is reserved by a kernel debugger',
  54: 'Windows is resetting it',
  55: 'the console is locked by another session',
  56: 'it needs class configuration',
  57: 'it could not be assigned to a virtual machine',
};

/// Codes that only need a restart, removal, or that describe a benign state.
/// Everything else leaves the device unusable and is a warning.
const Set<int> _deviceNoticeCodes = {
  14, 21, 22, 24, 29, 45, 46, 47, 53, 54, 55,
};

List<CheckupFinding> _batteryFindings(
  CheckupInput input,
  void Function(String) did,
  void Function(String, String) couldNot,
) {
  final domain = input.batteries;
  if (domain == null) {
    couldNot('Battery wear', 'The battery inventory could not be read.');
    return const [];
  }
  if (domain.status != InventoryStatus.available &&
      domain.status != InventoryStatus.partial) {
    couldNot('Battery wear', 'This machine did not report a battery.');
    return const [];
  }
  did('Battery wear');

  final findings = <CheckupFinding>[];
  for (final battery in domain.batteries) {
    if (battery.fromSystemPowerFallback) continue;
    if (!battery.hasCapacityPercent) continue;
    final percent = battery.capacityPercent;
    if (percent >= 60) continue;
    findings.add(CheckupFinding(
      ruleId: 'hardware.battery_wear',
      severity: percent < 40
          ? CheckupSeverity.warning
          : CheckupSeverity.notice,
      area: CheckupArea.hardware,
      title:
          'Battery holds $percent% of its original charge',
      detail:
          'Design capacity is what the battery held when new. The gap is '
          'physical wear, not a software setting.',
      action:
          'If runtime bothers you, have the battery replaced by the '
          'manufacturer or an authorised shop.',
      target: CheckupTarget.inventoryBattery,
      evidence: [
        if (battery.description.isNotEmpty)
          CheckupEvidence('Battery', battery.description),
        CheckupEvidence('Health', '$percent%'),
        if (battery.hasCycleCount)
          CheckupEvidence('Cycles', '${battery.cycleCount}'),
      ],
    ));
  }
  return findings;
}

// ---------------------------------------------------------------------------
// Event history
// ---------------------------------------------------------------------------

List<CheckupFinding> _eventFindings(CheckupInput input) {
  final findings = <CheckupFinding>[];
  final events = input.recentEvents;
  // A full page from either channel means older events may exist, so counts are
  // stated as lower bounds instead of pretending to be totals.
  final truncated = input.eventsTruncated;
  String count(int n) => truncated ? 'at least $n' : '$n';

  // A GPU hang explains a freeze that left no bugcheck behind.
  final gpuHangs =
      events.where((e) => _isDisplayHang(e)).toList(growable: false);
  if (gpuHangs.isNotEmpty) {
    final hardResetInWindow = events.any((e) =>
        e.winEventId == kEventKernelPowerUnexpected ||
        e.winEventId == kEventLogUnexpectedShutdown);
    findings.add(CheckupFinding(
      ruleId: 'hardware.display_driver_hang',
      severity: CheckupSeverity.warning,
      area: CheckupArea.graphics,
      title: gpuHangs.length == 1 && !truncated
          ? 'The graphics driver stopped responding'
          : 'The graphics driver stopped responding ${count(gpuHangs.length)} times',
      detail: hardResetInWindow
          ? 'Windows restarted the display driver after it hung (a TDR). While '
              'it hung the screen freezes, and a hard reset was also logged in '
              'the same week. On a machine without a bugcheck, this is the '
              'usual explanation for a freeze.'
          : 'Windows restarted the display driver after it hung (a TDR). The '
              'screen freezes for as long as the recovery takes; if recovery '
              'fails the only way out is a reset.',
      action:
          'Install the current graphics driver from AMD, NVIDIA or Intel - not '
          'from Windows Update - using a clean install. If it returns, check GPU '
          'temperatures and remove any overclock or undervolt.',
      target: CheckupTarget.healthGpu,
      count: gpuHangs.length,
      evidence: [
        for (final event in gpuHangs.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  // Windows-level hardware faults next: they explain everything downstream.
  final whea = events.where((e) => _isWheaFailure(e)).toList(growable: false);
  if (whea.isNotEmpty) {
    findings.add(CheckupFinding(
      ruleId: 'hardware.whea_errors',
      severity: CheckupSeverity.critical,
      area: CheckupArea.hardware,
      title: whea.length == 1 && !truncated
          ? 'Windows logged a hardware error'
          : 'Windows logged ${count(whea.length)} hardware errors',
      detail:
          'WHEA is Windows reporting a fault the hardware raised itself — '
          'memory, PCIe, cache or power delivery. These are not caused by '
          'software, and they usually precede freezes and bugchecks.',
      action:
          'Update BIOS/UEFI and chipset drivers from the motherboard vendor. '
          'If errors continue, test RAM (Windows Memory Diagnostic) and check '
          'the PSU.',
      target: CheckupTarget.timeline,
      count: whea.length,
      evidence: [
        for (final event in whea.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  final bugchecks = events
      .where((e) =>
          e.winEventId == kEventBugCheck &&
          e.providerName.toLowerCase().contains('systemerrorreporting'))
      .toList(growable: false);
  if (bugchecks.isNotEmpty) {
    findings.add(CheckupFinding(
      ruleId: 'os.bugcheck',
      severity: CheckupSeverity.critical,
      area: CheckupArea.crashes,
      title: bugchecks.length == 1 && !truncated
          ? 'Windows crashed once in the last week'
          : 'Windows crashed ${count(bugchecks.length)} times in the last week',
      detail:
          'A bugcheck (blue screen) means the kernel stopped on purpose to '
          'avoid corrupting data. The stop code names the subsystem that failed.',
      action:
          'Open the most recent crash in Timeline for the stop-code '
          'explanation, then follow its "what to check" list.',
      target: CheckupTarget.timeline,
      count: bugchecks.length,
      evidence: [
        for (final event in bugchecks.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  final shutdowns = events
      .where((e) =>
          e.winEventId == kEventKernelPowerUnexpected ||
          e.winEventId == kEventLogUnexpectedShutdown)
      .toList(growable: false);
  if (shutdowns.isNotEmpty) {
    findings.add(CheckupFinding(
      ruleId: 'os.unexpected_shutdown',
      severity: CheckupSeverity.warning,
      area: CheckupArea.operatingSystem,
      title: shutdowns.length == 1 && !truncated
          ? 'Windows lost power without shutting down'
          : 'Windows lost power ${count(shutdowns.length)} times',
      detail:
          'The machine stopped without a clean shutdown: power loss, a hard '
          'reset, or a hang you ended with the power button.',
      action:
          'Check the power cable and battery, and whether the machine was '
          'moved or unplugged. Repeated cases point at the PSU or an unstable '
          'overclock.',
      target: CheckupTarget.timeline,
      count: shutdowns.length,
      evidence: [
        for (final event in shutdowns.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  final crashes = events
      .where((e) =>
          kEventApplicationFailure.contains(e.winEventId) &&
          _isApplicationFailureProvider(e))
      .toList(growable: false);
  if (crashes.isNotEmpty) {
    final offenders = _topOffenders(crashes);
    findings.add(CheckupFinding(
      ruleId: 'software.application_crash',
      severity: CheckupSeverity.warning,
      area: CheckupArea.software,
      title: crashes.length == 1 && !truncated
          ? 'An app crashed in the last week'
          : '${count(crashes.length)} app crashes in the last week',
      detail: offenders.isEmpty
          ? 'Windows recorded application failures but did not name the app.'
          : 'Most affected: ${offenders.join(', ')}.',
      action:
          'Update or repair the app named here. If it crashes on launch, its '
          'own logs usually name the failing component.',
      target: CheckupTarget.timeline,
      count: crashes.length,
      evidence: [
        for (final event in crashes.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  final serviceFailures = events
      .where((e) =>
          kEventServiceFailure.contains(e.winEventId) &&
          _isServiceControlProvider(e))
      .toList(growable: false);
  if (serviceFailures.isNotEmpty) {
    findings.add(CheckupFinding(
      ruleId: 'os.service_failure',
      severity: CheckupSeverity.warning,
      area: CheckupArea.operatingSystem,
      title: serviceFailures.length == 1 && !truncated
          ? 'A Windows service failed to start'
          : '${count(serviceFailures.length)} Windows service failures',
      detail:
          'Service Control Manager logs this when a service cannot start, '
          'crashes, or is killed by the system.',
      action:
          'Open the newest one in Timeline. If it names a third-party service, '
          'reinstall that product; if it is a Windows service, run '
          'sfc /scannow in an elevated prompt.',
      target: CheckupTarget.inventoryServices,
      count: serviceFailures.length,
      evidence: [
        for (final event in serviceFailures.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  final diskErrors = events
      .where((e) => _isDiskError(e))
      .toList(growable: false);
  if (diskErrors.isNotEmpty) {
    findings.add(CheckupFinding(
      ruleId: 'storage.event_errors',
      severity: CheckupSeverity.warning,
      area: CheckupArea.storage,
      title: diskErrors.length == 1 && !truncated
          ? 'A storage device reported an error'
          : '${count(diskErrors.length)} storage errors were logged',
      detail:
          'The storage stack logged failed I/O, a bad block, or a controller '
          'reset. Controllers and cables fail as often as drives do.',
      action:
          'Reseat the SATA/NVMe connection, check the cable, then run the '
          'vendor\'s drive test. Back up first.',
      target: CheckupTarget.timeline,
      count: diskErrors.length,
      evidence: [
        for (final event in diskErrors.take(kMaxListedServices))
          CheckupEvidence(_eventWhen(event), _eventTitle(event)),
      ],
    ));
  }

  return findings;
}

bool _isWheaFailure(TimelineEvent event) =>
    event.providerName.toLowerCase().contains('whea') &&
    kEventWheaFailure.contains(event.winEventId);

/// TDR events come from the "Display" provider (some builds prefix it with
/// "Microsoft-Windows-"). Matching the provider keeps unrelated 4101s out.
bool _isDisplayHang(TimelineEvent event) {
  final provider = event.providerName.toLowerCase();
  final isDisplayProvider =
      provider == 'display' || provider == 'microsoft-windows-display';
  return isDisplayProvider && kEventDisplayHang.contains(event.winEventId);
}

bool _isApplicationFailureProvider(TimelineEvent event) {
  final provider = event.providerName.toLowerCase();
  return provider.contains('application error') ||
      provider.contains('application hang') ||
      provider == '.net runtime' ||
      provider.contains('.net runtime');
}

bool _isServiceControlProvider(TimelineEvent event) =>
    event.providerName.toLowerCase().contains('service control manager');

bool _isDiskError(TimelineEvent event) {
  final provider = event.providerName.toLowerCase();
  final isStorage =
      provider == 'disk' || provider == 'ntfs' || provider.contains('stornvme') ||
          provider.contains('storahci');
  return isStorage && kEventDiskError.contains(event.winEventId);
}

String _eventTitle(TimelineEvent event) {
  if (event.title.isNotEmpty) return event.title;
  if (event.summary.isNotEmpty) return event.summary;
  return '${event.providerName} (${event.winEventId})';
}

String _eventWhen(TimelineEvent event) {
  if (event.timestampUnixMs <= 0) return 'Unknown time';
  final time = DateTime.fromMillisecondsSinceEpoch(
    event.timestampUnixMs,
    isUtc: true,
  ).toLocal();
  final month = time.month.toString().padLeft(2, '0');
  final day = time.day.toString().padLeft(2, '0');
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$month-$day $hour:$minute';
}

/// Best-effort app name from the humanizer's title, falling back to the
/// process name the event carried.
List<String> _topOffenders(List<TimelineEvent> events) {
  final counts = <String, int>{};
  for (final event in events) {
    final name = _offenderName(event);
    if (name.isEmpty) continue;
    counts[name] = (counts[name] ?? 0) + 1;
  }
  final sorted = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return sorted.take(3).map((e) => e.key).toList(growable: false);
}

String _offenderName(TimelineEvent event) {
  if (event.processName.isNotEmpty) return event.processName;
  final text = event.title.isNotEmpty ? event.title : event.summary;
  // Humanized titles read like "Explorer unexpectedly closed." — the first
  // sentence is the best available name.
  final stop = text.indexOf('.');
  if (stop > 0 && stop <= 40) return text.substring(0, stop);
  if (text.isNotEmpty && text.length <= 40) return text;
  return '';
}

// ---------------------------------------------------------------------------
// Windows state
// ---------------------------------------------------------------------------

CheckupFinding? _pendingRebootFinding(CheckupInput input) {
  if (input.facts.pendingReboot != true) return null;
  final reasons = input.facts.pendingRebootReasons;
  return CheckupFinding(
    ruleId: 'os.pending_reboot',
    severity: CheckupSeverity.notice,
    area: CheckupArea.operatingSystem,
    title: 'Windows is waiting for a restart',
    detail: reasons.isEmpty
        ? 'An update or install finished but needs a reboot before it takes '
            'effect.'
        : 'These operations are waiting for a restart: ${reasons.join(', ')}.',
    action:
        'Restart when it suits you. Until then, updates and some installers '
        'will keep reporting failure.',
    target: CheckupTarget.diagnostics,
  );
}

CheckupFinding? _secureBootFinding(CheckupInput input) {
  if (input.facts.secureBootEnabled != false) return null;
  return const CheckupFinding(
    ruleId: 'security.secure_boot_off',
    severity: CheckupSeverity.notice,
    area: CheckupArea.security,
    title: 'Secure Boot is off',
    detail:
        'Secure Boot makes Windows refuse to load unsigned boot code. It also '
        'gates some anti-cheat and virtualization features.',
    action:
        'If the PC supports it, enable Secure Boot in BIOS/UEFI. Do this '
        'yourself — DiagnoseThat never changes firmware settings.',
    target: CheckupTarget.inventorySystem,
  );
}
