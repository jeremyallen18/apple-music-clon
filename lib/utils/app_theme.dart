import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Rojo de la app: rellenos, y texto o íconos sobre fondo oscuro.
const kAccent = Color(0xfffc3c44);

/// El mismo rojo, un poco más oscuro, para texto e íconos sobre fondo claro:
/// así llega al contraste mínimo de lectura (4.5:1) sobre blanco.
const kAccentOnLight = Color(0xffe0303a);

/// Verde de los interruptores encendidos.
const kSwitchOn = Color(0xff34c759);

/// Escala de texto de la app. Solo tamaño, peso y espaciado:
/// la fuente y el color se heredan del tema.
abstract final class AppText {
  static const largeTitle = TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1);
  static const title1 = TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.15);
  static const title2 = TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.2);
  static const title3 = TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3, height: 1.25);
  static const headline = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2, height: 1.3);
  static const body = TextStyle(fontSize: 16, fontWeight: FontWeight.w400, letterSpacing: -0.15, height: 1.3);
  static const callout = TextStyle(fontSize: 15, fontWeight: FontWeight.w400, letterSpacing: -0.1, height: 1.3);
  static const subhead = TextStyle(fontSize: 14, fontWeight: FontWeight.w400, height: 1.3);
  static const footnote = TextStyle(fontSize: 13, fontWeight: FontWeight.w400, height: 1.3);
  static const caption = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.3);

  /// Rótulo pequeño en mayúsculas sobre un título (fecha, sección).
  static const eyebrow = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6, height: 1.3);
}

const _darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: kAccent,
  onPrimary: Colors.white,
  primaryContainer: Color(0xff4a1519),
  onPrimaryContainer: Color(0xffffdadb),
  secondary: Color(0xff98989f),
  onSecondary: Colors.black,
  secondaryContainer: Color(0xff2c2c2e),
  onSecondaryContainer: Colors.white,
  tertiary: Color(0xff0a84ff),
  onTertiary: Colors.white,
  error: Color(0xffff453a),
  onError: Colors.white,
  errorContainer: Color(0xff5c1a17),
  onErrorContainer: Color(0xffffdad6),
  surface: Colors.black,
  onSurface: Colors.white,
  onSurfaceVariant: Color(0x99ebebf5),
  surfaceDim: Colors.black,
  surfaceBright: Color(0xff2c2c2e),
  surfaceContainerLowest: Colors.black,
  surfaceContainerLow: Color(0xff121214),
  surfaceContainer: Color(0xff1c1c1e),
  surfaceContainerHigh: Color(0xff2c2c2e),
  surfaceContainerHighest: Color(0xff3a3a3c),
  outline: Color(0xff545458),
  outlineVariant: Color(0xff38383a),
  shadow: Colors.black,
  scrim: Colors.black,
  inverseSurface: Color(0xfff2f2f7),
  onInverseSurface: Colors.black,
  inversePrimary: kAccentOnLight,
  surfaceTint: Colors.transparent,
);

const _lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: kAccentOnLight,
  onPrimary: Colors.white,
  primaryContainer: Color(0xffffdadb),
  onPrimaryContainer: Color(0xff410006),
  secondary: Color(0xff8e8e93),
  onSecondary: Colors.white,
  secondaryContainer: Color(0xffe9e9eb),
  onSecondaryContainer: Colors.black,
  tertiary: Color(0xff007aff),
  onTertiary: Colors.white,
  error: Color(0xffd70015),
  onError: Colors.white,
  errorContainer: Color(0xffffdad6),
  onErrorContainer: Color(0xff410002),
  surface: Colors.white,
  onSurface: Colors.black,
  onSurfaceVariant: Color(0x993c3c43),
  surfaceDim: Color(0xffe5e5ea),
  surfaceBright: Colors.white,
  surfaceContainerLowest: Colors.white,
  surfaceContainerLow: Color(0xfff9f9fb),
  surfaceContainer: Color(0xfff2f2f7),
  surfaceContainerHigh: Color(0xffe9e9ee),
  surfaceContainerHighest: Color(0xffe5e5ea),
  outline: Color(0xffc6c6c8),
  outlineVariant: Color(0xffd8d8dc),
  shadow: Colors.black,
  scrim: Colors.black,
  inverseSurface: Color(0xff1c1c1e),
  onInverseSurface: Colors.white,
  inversePrimary: kAccent,
  surfaceTint: Colors.transparent,
);

/// Barras del sistema transparentes: la app se dibuja de borde a borde y los
/// íconos de estado y navegación toman el color que contrasta con el fondo.
SystemUiOverlayStyle systemBarsFor(Brightness background) {
  final icons = background == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: background,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// Tema de la app en modo claro u oscuro.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = dark ? _darkScheme : _lightScheme;
  final onSurface = scheme.onSurface;
  final secondaryText = onSurface.withValues(alpha: 0.6);
  final fill = dark ? const Color(0x3d767680) : const Color(0x1f767680);
  final elevated = dark ? const Color(0xff1c1c1e) : Colors.white;
  final menu = dark ? const Color(0xff2c2c2e) : Colors.white;
  final unselected = dark ? const Color(0xff8d8d93) : const Color(0xff8a8a8e);

  final base = ThemeData(brightness: brightness, colorScheme: scheme, useMaterial3: true);
  final t = base.textTheme;
  final text = t
      .copyWith(
        displaySmall: t.displaySmall?.merge(AppText.largeTitle),
        headlineMedium: t.headlineMedium?.merge(AppText.title1),
        headlineSmall: t.headlineSmall?.merge(AppText.title1.copyWith(fontSize: 24)),
        titleLarge: t.titleLarge?.merge(AppText.title2),
        titleMedium: t.titleMedium?.merge(AppText.headline.copyWith(fontSize: 17)),
        titleSmall: t.titleSmall?.merge(AppText.headline.copyWith(fontSize: 15)),
        bodyLarge: t.bodyLarge?.merge(AppText.body),
        bodyMedium: t.bodyMedium?.merge(AppText.callout),
        bodySmall: t.bodySmall?.merge(AppText.footnote),
        labelLarge:
            t.labelLarge?.merge(const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.1)),
        labelMedium: t.labelMedium?.merge(const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0)),
        labelSmall: t.labelSmall?.merge(const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.1)),
      )
      .apply(bodyColor: onSurface, displayColor: onSurface);

  final rounded12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  final fieldRadius = BorderRadius.circular(12);

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    textTheme: text,
    // Sin ondas de tinta: al tocar, un resaltado suave como en iOS.
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: onSurface.withValues(alpha: dark ? 0.1 : 0.06),
    hoverColor: onSurface.withValues(alpha: 0.04),
    focusColor: onSurface.withValues(alpha: 0.1),
    cupertinoOverrideTheme: CupertinoThemeData(brightness: brightness, primaryColor: scheme.primary),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 0.5, space: 0.5),
    iconTheme: IconThemeData(color: onSurface),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: text.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
      iconTheme: IconThemeData(color: scheme.primary),
      actionsIconTheme: IconThemeData(color: scheme.primary),
      systemOverlayStyle: systemBarsFor(brightness),
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: elevated,
      modalBackgroundColor: elevated,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: onSurface.withValues(alpha: 0.22),
      dragHandleSize: const Size(36, 5),
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      modalBarrierColor: Colors.black.withValues(alpha: 0.5),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: menu,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 19),
      contentTextStyle: text.bodyMedium?.copyWith(color: secondaryText),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: menu,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: text.bodyLarge,
      labelTextStyle: WidgetStatePropertyAll(text.bodyLarge),
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xff2c2c2e) : const Color(0xff1c1c1e),
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
      actionTextColor: const Color(0xffff6961),
      closeIconColor: Colors.white70,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: rounded12,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: rounded12,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: rounded12,
        side: BorderSide(color: scheme.outline),
        textStyle: text.labelLarge,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: scheme.primary,
        selectedForegroundColor: scheme.onPrimary,
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: text.labelMedium,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fill,
      // Bordes "subrayado" redondeados: la etiqueta flota dentro del campo
      // y, con el foco, aparece una línea de color abajo.
      border: UnderlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide.none),
      enabledBorder: UnderlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide.none),
      disabledBorder: UnderlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide.none),
      focusedBorder:
          UnderlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide(color: scheme.primary, width: 2)),
      errorBorder: UnderlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide(color: scheme.error)),
      focusedErrorBorder:
          UnderlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide(color: scheme.error, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(color: secondaryText),
      labelStyle: TextStyle(color: secondaryText),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.error)
                ? scheme.error
                : states.contains(WidgetState.focused)
                    ? scheme.primary
                    : secondaryText,
          )),
      prefixIconColor: secondaryText,
      suffixIconColor: secondaryText,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      selectionColor: scheme.primary.withValues(alpha: 0.35),
      selectionHandleColor: scheme.primary,
    ),
    tabBarTheme: TabBarThemeData(
      indicator: PillTabIndicator(color: fill),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      dividerHeight: 0,
      labelColor: onSurface,
      unselectedLabelColor: secondaryText,
      labelStyle: text.labelLarge,
      unselectedLabelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
      tabAlignment: TabAlignment.start,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 58,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      indicatorColor: Colors.transparent,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected) ? scheme.primary : unselected,
          )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            size: 26,
            color: states.contains(WidgetState.selected) ? scheme.primary : unselected,
          )),
    ),
    // Navegación a un costado (en horizontal): igual que la barra inferior.
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
      minWidth: 76,
      useIndicator: false,
      labelType: NavigationRailLabelType.all,
      groupAlignment: -0.6,
      selectedIconTheme: IconThemeData(size: 26, color: scheme.primary),
      unselectedIconTheme: IconThemeData(size: 26, color: unselected),
      selectedLabelTextStyle: text.labelSmall?.copyWith(color: scheme.primary),
      unselectedLabelTextStyle: text.labelSmall?.copyWith(color: unselected),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: onSurface.withValues(alpha: 0.75),
      textColor: onSurface,
      titleTextStyle: text.bodyLarge,
      subtitleTextStyle: text.bodyMedium?.copyWith(fontSize: 14, color: secondaryText),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      selectedColor: scheme.primary,
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      side: BorderSide(color: onSurface.withValues(alpha: 0.35), width: 1.5),
      // Marcada pero bloqueada (por ejemplo, "Ya está en la lista"): gris, para
      // no confundirla con las que elige el usuario.
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (!states.contains(WidgetState.selected)) return Colors.transparent;
        return states.contains(WidgetState.disabled) ? onSurface.withValues(alpha: 0.28) : scheme.primary;
      }),
      checkColor: const WidgetStatePropertyAll(Colors.white),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? scheme.primary : onSurface.withValues(alpha: 0.35),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? kSwitchOn : fill,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.primary,
      inactiveTrackColor: fill,
      thumbColor: Colors.white,
      overlayColor: onSurface.withValues(alpha: 0.08),
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 2, pressedElevation: 3),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      trackShape: const RoundedRectSliderTrackShape(),
      valueIndicatorShape: const RectangularSliderValueIndicatorShape(),
      valueIndicatorColor: dark ? const Color(0xff3a3a3c) : const Color(0xff1c1c1e),
      valueIndicatorTextStyle: text.labelMedium?.copyWith(color: Colors.white),
      showValueIndicator: ShowValueIndicator.onDrag,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: fill,
      circularTrackColor: Colors.transparent,
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: fill,
      selectedColor: scheme.primary,
      disabledColor: fill,
      showCheckmark: false,
      labelStyle: text.labelMedium?.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? scheme.onPrimary : onSurface,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    ),
    badgeTheme: BadgeThemeData(backgroundColor: scheme.primary, textColor: Colors.white),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: dark ? const Color(0xff3a3a3c) : const Color(0xff1c1c1e),
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: text.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w500),
    ),
  );
}

final kLightTheme = buildTheme(Brightness.light);
final kDarkTheme = buildTheme(Brightness.dark);

/// Indicador de pestaña en forma de cápsula, centrado en el alto de la pestaña.
class PillTabIndicator extends Decoration {
  const PillTabIndicator({required this.color, this.height = 32});

  final Color color;
  final double height;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _PillTabPainter(this);
}

class _PillTabPainter extends BoxPainter {
  _PillTabPainter(this.decoration);

  final PillTabIndicator decoration;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final h = size.height < decoration.height ? size.height : decoration.height;
    final rect = Rect.fromLTWH(offset.dx, offset.dy + (size.height - h) / 2, size.width, h);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(h / 2)), Paint()..color = decoration.color);
  }
}
