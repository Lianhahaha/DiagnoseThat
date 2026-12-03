import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/app/theme/diagnosethat_theme.dart';

void main() {
  test('dark theme builds with extension', () {
    final theme = DiagnoseThatTheme.dark();
    expect(theme.brightness, Brightness.dark);
    final tokens = theme.extension<DiagnoseThatThemeData>();
    expect(tokens, isNotNull);
    expect(tokens!.accent, DiagnoseThatThemeData.defaultAccent);
  });

  test('light theme builds with accent', () {
    const accent = Color(0xFF6CCB5F);
    final theme = DiagnoseThatTheme.light(accent: accent);
    expect(theme.brightness, Brightness.light);
    final tokens = theme.extension<DiagnoseThatThemeData>();
    expect(tokens, isNotNull);
    // Light surfaces deepen the accent for contrast (_lightAccent).
    expect(tokens!.accent, DiagnoseThatThemeData.light(accent: accent).accent);
    expect(tokens.accent, isNot(equals(accent)));
  });
}
