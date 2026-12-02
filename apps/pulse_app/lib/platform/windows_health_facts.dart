import 'dart:io';

import 'package:win32_registry/win32_registry.dart';

import '../features/checkup/checkup_input.dart';

/// Reads the few Windows facts that are not part of the IPC protocol.
///
/// Everything here is a read. Any failure returns `null` for that fact so the
/// checkup can say "could not be determined" instead of guessing.
class WindowsHealthFactsReader {
  const WindowsHealthFactsReader();

  Future<CheckupWindowsFacts> read() async {
    if (!Platform.isWindows) return const CheckupWindowsFacts();
    return CheckupWindowsFacts(
      pendingReboot: _pendingReboot(),
      pendingRebootReasons: _pendingRebootReasons(),
      secureBootEnabled: _secureBootEnabled(),
    );
  }

  /// A reboot is pending when any of Windows' own "needs restart" markers exist.
  bool? _pendingReboot() {
    final reasons = _pendingRebootReasons();
    if (reasons.isEmpty) {
      // Absence of a marker only proves "not pending" if the registry answered.
      return _canReadRegistry() ? false : null;
    }
    return true;
  }

  List<String> _pendingRebootReasons() {
    final reasons = <String>[];
    if (_keyExists(
      RegistryHive.localMachine,
      r'SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
    )) {
      reasons.add('Windows servicing');
    }
    if (_keyExists(
      RegistryHive.localMachine,
      r'SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired',
    )) {
      reasons.add('Windows Update');
    }
    if (_valueExists(
      RegistryHive.localMachine,
      r'SYSTEM\CurrentControlSet\Control\Session Manager',
      'PendingFileRenameOperations',
    )) {
      reasons.add('file replacement on restart');
    }
    return reasons;
  }

  bool? _secureBootEnabled() {
    final value = _readInt(
      RegistryHive.localMachine,
      r'SYSTEM\CurrentControlSet\Control\SecureBoot\State',
      'UEFISecureBootEnabled',
    );
    if (value == null) return null;
    return value != 0;
  }

  bool _canReadRegistry() {
    // A key every Windows install has; proves the registry is readable at all.
    return _exists(
      RegistryHive.localMachine,
      r'SOFTWARE\Microsoft\Windows NT\CurrentVersion',
    );
  }

  bool _keyExists(RegistryHive hive, String path) =>
      _exists(hive, path);

  bool _valueExists(RegistryHive hive, String path, String name) {
    try {
      final key = Registry.openPath(hive, path: path);
      try {
        return key.getValue(name) != null;
      } finally {
        key.close();
      }
    } catch (_) {
      return false;
    }
  }

  int? _readInt(RegistryHive hive, String path, String name) {
    try {
      final key = Registry.openPath(hive, path: path);
      try {
        return key.getIntValue(name);
      } finally {
        key.close();
      }
    } catch (_) {
      return null;
    }
  }

  bool _exists(RegistryHive hive, String path) {
    try {
      final key = Registry.openPath(hive, path: path);
      key.close();
      return true;
    } catch (_) {
      return false;
    }
  }
}
