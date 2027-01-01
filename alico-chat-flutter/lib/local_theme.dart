import 'package:flutter/material.dart';

// Soul UI redesign tokens — presentation only; keep names used by existing screens.
const bg = Color(0xff14131a),
    bg2 = Color(0xff1b1a23),
    panel = Color(0xff23222c),
    panel2 = Color(0xff2b2a36),
    accent = Color(0xffff879c),
    accent2 = Color(0xffff6f8e),
    gold = Color(0xffffd285),
    muted = Color(0xffa9a6b8),
    lilac = Color(0xffbea1ff),
    text = Color(0xfff4f2f8),
    ok = Color(0xff5fd39a),
    danger = Color(0xffff5d6c);
const line = Color(0x12ffffff);
const avatarSize = 52.0, radius = 18.0, pad = 16.0, gap = 12.0;
const heading = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: text, letterSpacing: .3);
const titleStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: text);
const sub = TextStyle(color: muted, fontSize: 13);
const tones = [
  Color(0xff5850a1),
  Color(0xffb26179),
  Color(0xff357e89),
  Color(0xff975a43)
];
const animals = ['🐳', '🦊', '🐼', '🐱', '🐧', '🐰', '🐶', '🐨', '🐻', '🦌'];
const tags = [
  '喜欢看日落',
  '周末去看展吧',
  '徒步 · 摄影',
  '在收集有趣的歌',
  '等一场海边的风',
  '夜猫子一枚',
  '今天喝了冰美式',
  '想养一只猫',
  '寻找饭搭子',
  '正在看一本小说'
];

const vipColors = [Color(0xffac83ff), Color(0xffffbecd)];
const walletColors = [Color(0xfff03875), Color(0xffb60956)];
const accentGradient = [accent, accent2];
const giftColumns = 4,
    pageSize = 8,
    artSize = 48.0,
    heroArt = 154.0,
    shopHeight = 230.0;
const tileText = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text);
const micro = TextStyle(fontSize: 11, color: muted);
const badge = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w900,
    fontStyle: FontStyle.italic,
    color: gold);
const rowHeight = 76.0, smallGap = 8.0, postSize = 190.0;
const giftTime = Duration(milliseconds: 2100);
const artMask = ColorFilter.matrix(
    [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1.6, -153]);
const thumb = 34.0, chatWidth = .62;
const warmCard = [Color(0xff422e34), Color(0xff292329)];
const indicatorHeight = 2.0;
const callIcon = Colors.white;
const callOverlay = Colors.black54;
const callAccept = Color(0xff5fd39a);
const callEnd = Color(0xffff5d6c);
const packHeight = 56.0;
const paymentText = TextStyle(color: callIcon, fontSize: 12, fontWeight: FontWeight.w600);

final theme = ThemeData.dark(useMaterial3: true).copyWith(
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    dividerColor: line,
    appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        centerTitle: true,
        scrolledUnderElevation: 0,
        titleTextStyle: heading,
        foregroundColor: text),
    colorScheme: const ColorScheme.dark(
        primary: accent, surface: panel, onPrimary: bg, onSurface: text),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bg2.withValues(alpha: .96),
        indicatorColor: accent.withValues(alpha: .16),
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? accent : muted))),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: panel,
        dragHandleColor: Color(0x33ffffff),
        showDragHandle: false,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)))),
    dialogTheme: const DialogThemeData(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(radius)))),
    chipTheme: ChipThemeData(
        backgroundColor: panel2,
        selectedColor: accent.withValues(alpha: .18),
        labelStyle: const TextStyle(fontSize: 13, color: text),
        secondaryLabelStyle: const TextStyle(fontSize: 13, color: accent),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: const BorderSide(color: line))),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: bg,
            disabledBackgroundColor: panel2,
            minimumSize: const Size(64, 48),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
            textStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent, foregroundColor: bg),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel2,
        hintStyle: sub,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: accent))));

Widget face(int uid) => Container(
    width: avatarSize,
    height: avatarSize,
    alignment: Alignment.center,
    decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x14ffffff)),
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tones[uid % 4], tones[(uid + 1) % 4]])),
    child: Text(animals[uid % 10], style: const TextStyle(fontSize: 30)));

Widget box(Widget child, {List<Color>? colors, EdgeInsetsGeometry? padding}) =>
    Container(
        width: double.infinity,
        padding: padding ?? const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: gap),
        decoration: BoxDecoration(
            color: colors == null ? panel : null,
            borderRadius: BorderRadius.circular(radius),
            border: colors == null ? Border.all(color: line) : null,
            gradient: colors == null ? null : LinearGradient(colors: colors)),
        child: Material(type: MaterialType.transparency, child: child));

/// Brand launch / loading state (c01).
Widget brandLoading({String caption = '遇见同频的人'}) => Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('🪐', style: TextStyle(fontSize: 56)),
        const SizedBox(height: 16),
        const Text('Soul',
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: 4,
                color: text)),
        const SizedBox(height: 8),
        Text(caption, style: sub),
        const SizedBox(height: 28),
        const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
                strokeWidth: 3,
                color: accent,
                backgroundColor: Color(0x40ff879c)))
      ]));

/// Empty list / empty tab presentation (c12 and peers).
Widget emptyHint(String title, {String? detail, IconData icon = Icons.inbox_outlined}) =>
    Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
        child: Column(children: [
          Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: panel2,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: line)),
              child: Icon(icon, size: 34, color: muted)),
          const SizedBox(height: 16),
          Text(title, style: titleStyle, textAlign: TextAlign.center),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail, style: sub, textAlign: TextAlign.center)
          ]
        ]));

/// Session-expired / failure retry look (c02).
Widget failurePanel(String message, VoidCallback onRetry,
    {IconData icon = Icons.lock_outline, Widget? alternative}) =>
    Center(
        child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: line)),
                  child: Icon(icon, size: 34, color: accent)),
              const SizedBox(height: 18),
              FilledButton(onPressed: onRetry, child: Text(message)),
              if (alternative != null) alternative,
            ])));

Widget sheetHandle() => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Center(
        child: Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
                color: const Color(0x33ffffff),
                borderRadius: BorderRadius.circular(99)))));

Widget statusPill(String label,
        {Color color = ok, Color? foreground}) =>
    Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .16),
            borderRadius: BorderRadius.circular(999)),
        child: Text(label,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foreground ?? color)));

Widget gradientBanner(List<Color> colors, Widget child,
        {EdgeInsetsGeometry? padding}) =>
    Container(
        width: double.infinity,
        padding: padding ?? const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: gap),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(colors: colors)),
        child: child);

Widget softIconButton(IconData icon, {VoidCallback? onPressed, String? tooltip}) =>
    IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
            backgroundColor: const Color(0x0affffff),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12))),
        icon: Icon(icon, color: muted, size: 20));
