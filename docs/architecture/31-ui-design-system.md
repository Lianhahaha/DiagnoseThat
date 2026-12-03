# 31 — UI design system (Phase A)

Status: Implemented foundation for the DiagnoseThat UX redesign.

## Purpose

Give DiagnoseThat a typed, themeable design system so light/dark modes and accent colors work without rewriting hundreds of call sites.

## ThemeExtension: `DiagnoseThatThemeData`

DiagnoseThat carries design tokens as a Flutter [`ThemeExtension`](https://api.flutter.dev/flutter/material/ThemeExtension-class.html):

- Surfaces, strokes, text, accent*, semantic, and severity colors
- Radii and spacing as doubles
- Motion durations and curves
- Elevation helpers as methods (`elevationSoft`, `elevation1`, `elevationLift`, `severityGlow`, `newestGlow`)

Factory constructors:

- `DiagnoseThatThemeData.dark({Color accent})`
- `DiagnoseThatThemeData.light({Color accent})`

Accent-derived tokens (`accentMuted`, `accentSoft`, `onAccent`, `focusRing`) are computed from the accent HSV so presets and custom colors stay cohesive.

`DiagnoseThatTheme.dark({Color? accent})` / `DiagnoseThatTheme.light({Color? accent})` return full `ThemeData` with `extensions: [DiagnoseThatThemeData...]`.

Layout constants (`sidebarWidth`, `pagePad*`, `window*`, icon sizes) remain static on `DiagnoseThatTokens` / `DiagnoseThatThemeData`.

## Accent presets

`DiagnoseThatAccentPreset`: `blue` | `green` | `purple` | `orange` | `custom`

Persisted via `SettingsController`:

| Pref | Values | Default |
|------|--------|---------|
| `themeMode` | `system` \| `light` \| `dark` | `dark` |
| `accentPreset` | preset names above | `blue` |
| `customAccentArgb` | ARGB int | `0xFF60CDFF` |
| `animationSpeed` | `0.5`–`1.5` | `1.0` (scales motion durations via `DiagnoseThatTokens.scaleMotion`) |
| `textScale` | `0.9`–`1.3` | `1.0` (applied in `DiagnoseThatApp` `MediaQuery.textScaler`, multiplied with compact `0.94`) |

Helpers: `materialThemeMode`, `resolvedAccent`.

`DiagnoseThatApp` wires:

```dart
theme: DiagnoseThatTheme.light(accent: settings.resolvedAccent),
darkTheme: DiagnoseThatTheme.dark(accent: settings.resolvedAccent),
themeMode: settings.materialThemeMode,
```

## Migration via `DiagnoseThatThemeScope`

Hundreds of widgets use ambient tokens such as `DiagnoseThatTokens.canvas`. Those color/duration accessors are **no longer `const Color`s** — they read from:

```dart
class DiagnoseThatThemeScope {
  static DiagnoseThatThemeData current = DiagnoseThatThemeData.dark();
}
```

`DiagnoseThatApp`'s `builder` syncs after theme resolution:

```dart
DiagnoseThatThemeScope.current = Theme.of(context).extension<DiagnoseThatThemeData>()!;
```

Preferred new call sites:

```dart
extension DiagnoseThatThemeX on BuildContext {
  DiagnoseThatThemeData get DiagnoseThatTheme =>
      Theme.of(this).extension<DiagnoseThatThemeData>() ?? DiagnoseThatThemeScope.current;
}
```

**Const caveat:** `const Divider(color: DiagnoseThatTokens.strokeSubtle)` (and similar) no longer compile because color getters are not compile-time constants. Drop `const` on those widgets.

## Design-system widgets

Folder: `apps/diagnosethat_app/lib/presentation/design_system/`

| Widget | Role |
|--------|------|
| `DiagnoseThatSection` | Collapsible titled section (chevron, `AnimatedSize`, soft divider); `builder` runs only when expanded; parent owns `expanded` / optional `storageKey` persistence |
| `DiagnoseThatMetricRow` | Label / value / optional description row |
| `DiagnoseThatMetricSection` | Titled group of metric rows |
| `DiagnoseThatStatusBadge` | Typedef / thin re-export of `DiagnoseThatBadge` |
| `DiagnoseThatSkeleton` | Shimmer placeholder (wraps `DiagnoseThatLoadingBlock`) |
| `showDiagnoseThatDialog` / `showDiagnoseThatConfirmDialog` | Themed `AlertDialog` helpers |

Barrel: `design_system.dart` (also re-exports key existing components).

## Migration guidance

1. New UI: prefer `context.DiagnoseThatTheme` and design-system widgets.
2. Existing UI: keep `DiagnoseThatTokens.*` — they track `DiagnoseThatThemeScope`.
3. Do not introduce HTTP or cloud for appearance prefs — local `SharedPreferences` only.
4. Phase B migrates System Health detail panels onto `DiagnoseThatSection` with
   expand state persisted in `SettingsController` (`health.sections.expanded`).
   Appearance controls surface in Settings.

## Accessibility & reduced motion

- **Sidebar / command palette:** nav tiles and the palette search field expose `Semantics` labels for screen readers and automation.
- **Focus:** primary `DiagnoseThatButton`s wrap with `DiagnoseThatFocus` (Windows-style focus ring) for keyboard users.
- **Text size:** Settings → Appearance → Text size (`textScale` 0.9–1.3) multiplies with compact mode in `DiagnoseThatApp`’s `MediaQuery` builder.
- **Reduced motion:** `SettingsController.animationsEnabled` sets `MediaQuery.disableAnimations`. Page transitions (`AppShell` `AnimatedSwitcher`), command palette fade/scale, `DiagnoseThatSection` expand, and sidebar selection honor that flag (duration → `Duration.zero`). Prefer `MediaQuery.disableAnimationsOf(context)` over ad-hoc checks.
- **Motion speed:** when animations are on, shell page transitions use `DiagnoseThatTokens.scaleMotion(DiagnoseThatTokens.motionPage, settings.animationSpeed)`.
- **Performance:** `DiagnoseThatSection` takes a `WidgetBuilder` and builds body content only while expanded.

## Related

- Theme implementation: `apps/diagnosethat_app/lib/app/theme/diagnosethat_theme.dart`
- App wiring: `apps/diagnosethat_app/lib/app/diagnosethat_app.dart`
- Prefs: `apps/diagnosethat_app/lib/application/settings_controller.dart`
- Flutter architecture: [03-flutter-architecture.md](03-flutter-architecture.md)
