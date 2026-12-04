import 'package:material_ui/material_ui.dart';

import '../services/image_resolver.dart';
import '../services/news_service.dart';
import '../services/pack_store.dart';

const brandColor = Color(0xFF1F4E79);

/// [mac]: flatter, denser, no ink ripples, Apple's neutral greys.
ThemeData buildTheme(Brightness brightness, {bool mac = false}) {
  final light = brightness == Brightness.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: brandColor,
    brightness: brightness,
    surface: mac
        ? (light ? Colors.white : const Color(0xFF1E1E1E))
        : (light ? const Color(0xFFF7F6F2) : const Color(0xFF121416)),
  );
  final base = ThemeData(
    colorScheme: scheme,
    brightness: brightness,
    visualDensity: mac ? VisualDensity.compact : null,
    splashFactory: mac ? NoSplash.splashFactory : null,
    platform: mac ? TargetPlatform.macOS : null,
  );
  final text = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      displaySmall: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.25),
      labelMedium: text.labelMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: mac
          ? (light ? const Color(0xFFF5F5F7) : const Color(0xFF2A2A2C))
          : (light ? Colors.white : scheme.surfaceContainer),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(mac ? 12 : 18)),
      clipBehavior: Clip.antiAlias,
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
      showCheckmark: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: brightness == Brightness.light ? Colors.white : scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: brightness == Brightness.light ? Colors.white : scheme.surfaceContainerLow,
      indicatorColor: scheme.primaryContainer,
    ),
  );
}

/// Shared services for all screens.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.store, required this.news, required this.images, required super.child});

  final PackStore store;
  final NewsService news;
  final ImageResolver images;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => store != old.store || news != old.news || images != old.images;
}

const _weekdays = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
const _months = [
  'Jänner',
  'Februar',
  'März',
  'April',
  'Mai',
  'Juni',
  'Juli',
  'August',
  'September',
  'Oktober',
  'November',
  'Dezember',
];

/// "Freitag, 4. Dezember" (Austrian month names).
String germanDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day}. ${_months[d.month - 1]}';

String greeting(DateTime d) {
  if (d.hour < 5) return 'Gute Nacht';
  if (d.hour < 11) return 'Guten Morgen';
  if (d.hour < 18) return 'Hallo';
  return 'Guten Abend';
}

/// A stable, pleasant color per news outlet for placeholders.
Color sourceColor(String name) {
  const palette = [
    Color(0xFF1F4E79),
    Color(0xFF2E7D5B),
    Color(0xFF8A4B2F),
    Color(0xFF6A4BB5),
    Color(0xFFB23A62),
    Color(0xFF2C6E7F),
    Color(0xFF7A6A2F),
    Color(0xFF4A5568),
  ];
  var h = 0;
  for (final c in name.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return palette[h % palette.length];
}
