part of 'local.dart';

Widget giftArt(int slot, [double size = artSize]) => SizedBox.square(
    dimension: size,
    child: ClipRect(
        child: OverflowBox(
            maxWidth: size * 4,
            maxHeight: size * 4,
            minWidth: size * 4,
            minHeight: size * 4,
            alignment:
                Alignment((slot % 4) * 2 / 3 - 1, (slot ~/ 4) * 2 / 3 - 1),
            child: ColorFiltered(
                colorFilter: artMask,
                child: Image.asset('assets/images/gifts.webp',
                    fit: BoxFit.fill)))));

class _Shop extends StatefulWidget {
  const _Shop(this.owner, this.peer);
  final _SocialState owner;
  final int? peer;
  @override
  State<_Shop> createState() => _ShopState();
}

class _ShopState extends State<_Shop> {
  bool bag = false, waiting = false;
  int index = 0;
  String note = '';
  final pager = PageController();
  _SocialState get owner => widget.owner;
  List get items => bag
      ? owner.data!['bag']
      : (owner.data!['catalog'] as List)
          .where((g) => g['enabled'] == 1)
          .toList();
  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  void choose(bool b) {
    if (pager.hasClients) pager.jumpToPage(0);
    setState(() {
      bag = b;
      index = 0;
      note = '';
    });
  }

  Future<void> submit(bool buy) async {
    final item = items[index];
    int? peer = widget.peer;
    if (!buy && peer == null) {
      peer = await showModalBottomSheet<int>(
          context: context,
          builder: (c) => SafeArea(
                  child: ListView(children: [
                const ListTile(title: Text('选择收礼人', style: heading)),
                for (final u in owner.users)
                  ListTile(
                      leading: owner.portrait(u['uid']),
                      title: Text(u['name']),
                      trailing: Text('赠送 ${item['name']}'),
                      onTap: () => Navigator.pop(c, u['uid']))
              ])));
      if (peer == null || !mounted) return;
    }
    setState(() {
      waiting = true;
      note = '';
    });
    try {
      await owner.action(
          buy
              ? '购买'
              : bag
                  ? '背包赠送'
                  : '送礼',
          peer: peer ?? 0,
          value: item['name'],
          price: item['price']);
      if (!mounted) return;
      if (!buy) {
        Navigator.pop(context, item['slot']);
        return;
      }
      setState(() => note = '${item['name']} 已放入背包');
      await owner.load();
    } on DioException catch (e) {
      if (mounted) {
        setState(() => note = e.response?.statusCode == 400
            ? e.response!.data['message']
            : '请刷新确认操作结果');
      }
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    if (index >= list.length) {
      index = 0;
    }
    final count = (list.length / pageSize).ceil();
    final selected = list.isEmpty ? null : list[min(index, list.length - 1)];
    final locked = !bag && selected?['premium'] == 1 && !owner.vip;
    return SafeArea(
        child: SingleChildScrollView(
            child: Padding(
                padding: const EdgeInsets.all(gap),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    for (final b in [false, true])
                      TextButton(
                          onPressed: waiting ? null : () => choose(b),
                          child: Text(b ? '背包' : '礼物',
                              style:
                                  TextStyle(color: b == bag ? accent : muted))),
                    const Spacer(),
                    IconButton(
                        tooltip: '刷新商城',
                        icon: const Icon(Icons.refresh),
                        onPressed: waiting
                            ? null
                            : () async {
                                setState(() => waiting = true);
                                final ok = await owner.run(owner.load);
                                if (mounted) {
                                  choose(bag);
                                  setState(() {
                                    waiting = false;
                                    if (!ok) note = '刷新失败，请重试';
                                  });
                                }
                              }),
                    if (count > 1)
                      Text('${index ~/ pageSize + 1} / $count', style: sub),
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close))
                  ]),
                  SizedBox(
                      height: shopHeight,
                      child: list.isEmpty
                          ? Center(
                              child: Text(bag ? '背包是空的，去礼物页买一份吧' : '暂无在售礼物'))
                          : PageView.builder(
                              controller: pager,
                              itemCount: count,
                              onPageChanged: (n) => setState(() {
                                    index = n * pageSize;
                                    note = '';
                                  }),
                              itemBuilder: (c, n) => GridView.count(
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      crossAxisCount: giftColumns,
                                      mainAxisSpacing: smallGap,
                                      crossAxisSpacing: smallGap,
                                      mainAxisExtent:
                                          (shopHeight - smallGap) / 2,
                                      children: [
                                        for (int i = n * pageSize;
                                            i <
                                                min(list.length,
                                                    (n + 1) * pageSize);
                                            i++)
                                          InkWell(
                                              onTap: waiting
                                                  ? null
                                                  : () => setState(() {
                                                        index = i;
                                                        note = '';
                                                      }),
                                              child: Container(
                                                  decoration: BoxDecoration(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              gap),
                                                      border: Border.all(
                                                          color: i == index
                                                              ? accent
                                                              : panel),
                                                      color: i == index
                                                          ? bg
                                                          : panel),
                                                  child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        giftArt(
                                                            list[i]['slot']),
                                                        Text(list[i]['name'],
                                                            style: tileText,
                                                            maxLines: 1),
                                                        Text(
                                                            bag
                                                                ? '× ${list[i]['quantity']}'
                                                                : "${list[i]['premium'] == 1 ? 'VIP ' : ''}🪙 ${list[i]['price']}",
                                                            style: micro)
                                                      ])))
                                      ]))),
                  if (count > 1)
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (int n = 0; n < count; n++)
                        IconButton(
                            onPressed: () => pager.jumpToPage(n),
                            icon: Icon(Icons.circle,
                                size: gap,
                                color: n == index ~/ pageSize ? accent : muted),
                            tooltip: '第${n + 1}页')
                    ]),
                  if (note.isNotEmpty || locked)
                    Text(note.isNotEmpty ? note : '会员专属，请先在我的页面开通',
                        style: const TextStyle(color: gold)),
                  Row(children: [
                    Expanded(
                        child: Text('🪙 ${owner.goldCount}',
                            style: const TextStyle(color: gold))),
                    if (!bag && owner.enabled('购买'))
                      TextButton(
                          onPressed: locked || waiting || selected == null
                              ? null
                              : () => submit(true),
                          child: const Text('买入背包')),
                    if (owner.enabled('送礼'))
                      FilledButton(
                        onPressed: locked || waiting || selected == null
                            ? null
                            : () => submit(false),
                        child: Text(bag ? '背包赠送' : '赠送'))
                    else
                      const Text('暂停赠送', style: sub)
                  ])
                ]))));
  }
}

class _Burst extends StatelessWidget {
  const _Burst(this.slot, this.done);
  final int slot;
  final VoidCallback done;
  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: giftTime,
          onEnd: done,
          child: giftArt(slot, heroArt),
          builder: (context, t, art) {
            final fade = min(1.0, (1 - t) * 5);
            final radius = heroArt * (.35 + t * .8);
            return Opacity(
                opacity: fade,
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                      decoration: BoxDecoration(
                          gradient: RadialGradient(colors: [
                    tones[slot % 4].withValues(alpha: .65),
                    Colors.transparent
                  ]))),
                  for (int i = 0; i < 26; i++)
                    Transform.translate(
                        offset: Offset(
                            cos(i * 2.4 + t) * radius * (i.isEven ? 1 : .75),
                            sin(i * 2.4 + t) * radius +
                                heroArt * (t * t - .5 * t)),
                        child: Transform.rotate(
                            angle: t * pi + i,
                            child: Icon(
                                slot % 3 == 0
                                    ? Icons.favorite
                                    : Icons.auto_awesome,
                                color: [gold, accent, lilac][i % 3],
                                size: gap * (1 + sin(i + t * 6) * .6)))),
                  Transform.translate(
                      offset: Offset(slot == 10 ? heroArt * (t - .5) * 2 : 0,
                          heroArt * (pow(1 - t, 5).toDouble() - .18 * t)),
                      child: Transform.scale(
                          scale: Curves.easeOutBack.transform(min(1, t * 3)) *
                              (1 + .05 * sin(14 * t)),
                          child: art))
                ]));
          }));
}
