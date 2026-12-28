import 'package:flutter/material.dart';

const bg = Color(0xff17161d),
    panel = Color(0xff25242d),
    accent = Color(0xffff879c),
    gold = Color(0xffffd285),
    muted = Color(0xffb5b2c2),
    lilac = Color(0xffbea1ff);
const avatarSize = 52.0, radius = 16.0, pad = 16.0, gap = 10.0;
const heading = TextStyle(fontSize: 21, fontWeight: FontWeight.bold);
const titleStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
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
final theme = ThemeData.dark(useMaterial3: true).copyWith(
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    appBarTheme: const AppBarTheme(
        backgroundColor: bg, centerTitle: true, scrolledUnderElevation: 0),
    colorScheme:
        const ColorScheme.dark(primary: accent, surface: panel, onPrimary: bg),
    navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: bg, indicatorColor: panel, height: 68),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: panel),
    inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: bg,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(radius)),
            borderSide: BorderSide.none)));
Widget face(int uid) => Container(
    width: avatarSize,
    height: avatarSize,
    alignment: Alignment.center,
    decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tones[uid % 4], tones[(uid + 1) % 4]])),
    child: Text(animals[uid % 10], style: const TextStyle(fontSize: 34)));
Widget box(Widget child, {List<Color>? colors}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(pad),
    margin: const EdgeInsets.only(bottom: gap),
    decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(radius),
        gradient: colors == null ? null : LinearGradient(colors: colors)),
    child: child);

const vipColors = [Color(0xffac83ff), Color(0xffffbecd)];
const walletColors = [Color(0xfff03875), Color(0xffb60956)];
const giftColumns = 4,
    pageSize = 8,
    artSize = 48.0,
    heroArt = 154.0,
    shopHeight = 230.0;
const tileText = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
const micro = TextStyle(fontSize: 11, color: muted);
const badge = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w900,
    fontStyle: FontStyle.italic,
    color: gold);
const rowHeight = 72.0, smallGap = 6.0, postSize = 190.0;
const giftTime = Duration(milliseconds: 2100);
const artMask = ColorFilter.matrix(
    [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1.6, -153]);
const thumb = 34.0, chatWidth = .62;
const warmCard = [Color(0xff422e34), Color(0xff292329)];
const indicatorHeight = 2.0;
const callIcon = Colors.white;
const callOverlay = Colors.black54;
const callAccept = Colors.green;
const callEnd = Colors.red;
const packHeight = 52.0;
const paymentText = TextStyle(color: callIcon, fontSize: 12, fontWeight: FontWeight.w600);
