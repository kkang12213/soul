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
  bool bag = false, waiting = false, stale = false;
  int index = 0;
  String note = '';
  final pager = PageController();
  _SocialState get owner => widget.owner;
  List get items {
    final data = owner.data;
    if (data == null) return const [];
    return bag
        ? data['bag']
        : (data['catalog'] as List).where((g) => g['enabled'] == 1).toList();
  }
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
    if (waiting || stale) return;
    final owner = widget.owner;
    final route = ModalRoute.of(context);
    final item = items[index];
    setState(() => waiting = true);
    int? peer = widget.peer;
    if (!buy && peer == null) {
      peer = await showModalBottomSheet<int>(
          context: context,
          builder: (c) => SafeArea(
                  child: ListView(children: [
                sheetHandle(),
                const Padding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, gap),
                    child: Text('选择收礼人', style: heading)),
                for (final u in owner.users)
                  ListTile(
                      leading: owner.portrait(u['uid']),
                      title: Text(u['name']),
                      trailing: Text('赠送 ${item['name']}',
                          style: const TextStyle(color: muted, fontSize: 13)),
                      onTap: () => Navigator.pop(c, u['uid']))
              ])));
      if (!mounted) return;
      if (peer == null) {
        setState(() => waiting = false);
        return;
      }
    }
    final kind = buy
        ? '购买'
        : bag
            ? '背包赠送'
            : '送礼';
    final key = '$kind|${peer ?? 0}|${item['name']}|${item['price']}';
    final session = owner._session;
    setState(() => note = '');
    var sessionExpired = false;
    String? receipt;
    bool current() => owner.mounted && session == owner._session;
    bool visible() => mounted && route?.isCurrent == true;
    void report(String message) {
      if (!current()) return;
      if (visible()) {
        setState(() => note = message);
      } else {
        owner.toast(message);
      }
    }
    void syncFailed() {
      if (!current()) return;
      if (visible()) setState(() => stale = true);
      report('$receipt，余额和背包未同步，请刷新商城');
    }
    try {
      final requestId = await owner._reservePurchase(key);
      if (!visible() || !current()) return;
      final result = await owner.action(
          kind,
          peer: peer ?? 0,
          value: item['name'],
          price: item['price'],
          requestId: requestId);
      if (!current()) return;
      await owner._finishPurchase(key);
      if (!current()) return;
      if (!buy) {
        owner._completeRequest(key);
        if (mounted && route?.isCurrent == true) {
          Navigator.pop(context, item['slot']);
          return;
        }
        receipt = "${item['name']} 已赠送";
      } else {
        receipt = result['applied'] == true
            ? "${item['name']} 已放入背包"
            : "${item['name']} 已在背包中";
        owner._confirmed.add(key);
      }
      if (await owner.load()) {
        report(receipt);
      } else if (current()) {
        syncFailed();
      }
    } on FormatException catch (e) {
      if (receipt == null) {
        report(e.message);
      } else {
        syncFailed();
      }
    } on DioException catch (e) {
      if (!current()) return;
      if (owner.handleSessionError(e)) {
        sessionExpired = true;
        return;
      }
      if (receipt != null) {
        syncFailed();
        return;
      }
      final data = e.response?.data;
      report(e.response?.statusCode == 400 && data is Map && data['message'] is String
          ? data['message']
          : '请刷新确认操作结果');
    } finally {
      if (mounted && !sessionExpired) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (owner.data == null) return const SizedBox.shrink();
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
                  sheetHandle(),
                  Row(children: [
                    for (final b in [false, true])
                      Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: TextButton(
                              onPressed: waiting || stale ? null : () => choose(b),
                              style: TextButton.styleFrom(
                                  backgroundColor: b == bag
                                      ? accent.withValues(alpha: .16)
                                      : Colors.transparent,
                                  foregroundColor: b == bag ? accent : muted,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(999))),
                              child: Text(b ? '背包' : '礼物',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: b == bag ? accent : muted)))),
                    const Spacer(),
                    IconButton(
                        tooltip: '刷新商城',
                        icon: const Icon(Icons.refresh),
                        onPressed: waiting
                            ? null
                            : () async {
                                if (waiting) return;
                                setState(() => waiting = true);
                                final ok = await owner.run(() async {
                                  final refreshed = await owner.load();
                                  if (!refreshed) {
                                    throw StateError('shop refresh did not complete');
                                  }
                                });
                                if (mounted) {
                                  // Refresh must not clear an unfinished purchase requestId.
                                  if (pager.hasClients) pager.jumpToPage(0);
                                  setState(() {
                                    index = 0;
                                    waiting = false;
                                    if (!ok) {
                                      if (!stale) note = '刷新失败，请重试';
                                    } else {
                                      stale = false;
                                      note = '';
                                    }
                                  });
                                }
                              }),
                    if (!stale && count > 1)
                      Text('${index ~/ pageSize + 1} / $count', style: sub),
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close))
                  ]),
                  SizedBox(
                      height: shopHeight,
                      child: stale
                          ? const Center(child: Text('请点击上方刷新按钮同步商城', style: sub))
                          : list.isEmpty
                          ? SoulEmptyState(title: bag ? '背包是空的，去礼物页买一份吧' : '暂无在售礼物',
                              icon: Icons.card_giftcard_outlined)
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
                                          SoulGiftTile(
                                              art: giftArt(list[i]['slot']),
                                              name: list[i]['name'],
                                              price: list[i]['price'] as int,
                                              quantity: bag
                                                  ? list[i]['quantity'] as int
                                                  : null,
                                              premium: list[i]['premium'] == 1,
                                              enabled: !(list[i]['premium'] == 1 &&
                                                  !owner.vip),
                                              selected: i == index,
                                              onTap: waiting
                                                  ? null
                                                  : () => setState(() {
                                                        index = i;
                                                        note = '';
                                                      }))
                                      ]))),
                  if (!stale && count > 1)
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
                        child: stale ? const Text('待同步', style: sub) : SoulCoinBadge(amount: owner.goldCount)),
                    if (!bag && owner.enabled('购买'))
                      TextButton(
                          onPressed: locked || waiting || stale || selected == null
                              ? null
                              : () => submit(true),
                          child: const Text('买入背包')),
                    if (owner.enabled('送礼'))
                      FilledButton(
                        onPressed: locked || waiting || stale || selected == null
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
