part of 'local.dart';

List<String> popularTopics(Iterable<String> bodies) {
  final counts = <String, int>{};
  final tag = RegExp(r'#([\p{L}\p{N}_]{1,20})(?![\p{L}\p{N}_])', unicode: true);
  for (final text in bodies) {
    for (final name in tag.allMatches(text).map((m) => m[1]!).toSet()) {
      counts[name] = (counts[name] ?? 0) + 1;
    }
  }
  return counts.keys.toList()
    ..sort((a, b) {
      final order = counts[b]!.compareTo(counts[a]!);
      return order == 0 ? a.compareTo(b) : order;
    });
}

bool fitsPartner(Map profile, int low, int high, int sex, String city) {
  final age = profile['age'];
  return age is int &&
      age >= 18 &&
      age >= low &&
      age <= high &&
      (sex == 0 || profile['sex'] == sex) &&
      (city.isEmpty || profile['city'] == city);
}

extension _DiscoveryCenter on _SocialState {
  Future<void> partnerSearch() async {
    final session = _session;
    final prefs = HelperSp.get();
    final key = 'partner.$id';
    final saved = prefs.getStringList(key) ?? ['18', '99', '0', ''];
    var ages = RangeValues(double.parse(saved[0]), double.parse(saved[1]));
    var sex = int.parse(saved[2]);
    var city = saved[3];
    final picked = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        builder: (c) => StatefulBuilder(builder: (c, update) {
              final low = ages.start.round(), high = ages.end.round();
              final candidates = users
                  .where((u) =>
                      !has(u['uid'], 'block') &&
                      fitsPartner(u, low, high, sex, city))
                  .toList();
              int rank(Map u) =>
                  common(u).length * 3 +
                  (u['fan'] > 0 ? 2 : 0) +
                  (online(u['uid']) ? 1 : 0);
              candidates.sort((a, b) => rank(b).compareTo(rank(a)));
              return SafeArea(
                  child: ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.fromLTRB(pad, pad, pad,
                          pad + MediaQuery.viewInsetsOf(c).bottom),
                      children: [
                    sheetHandle(),
                    const Text('婚恋匹配', style: heading),
                    const Text('按公开资料筛选，优先展示共同兴趣、关注你和在线的人。仅展示填有成年生日的人，年龄由用户自报。',
                        style: sub),
                    Text('择偶年龄  $low – $high 岁', style: titleStyle),
                    RangeSlider(
                        values: ages,
                        min: 18,
                        max: 99,
                        divisions: 81,
                        onChanged: (v) => update(() => ages = v)),
                    Wrap(spacing: gap, children: [
                      for (final entry
                          in const ['不限性别', '男生', '女生'].asMap().entries)
                        ChoiceChip(
                            label: Text(entry.value),
                            selected: sex == entry.key,
                            onSelected: (_) => update(() => sex = entry.key))
                    ]),
                    TextFormField(
                        initialValue: city,
                        maxLength: 30,
                        decoration:
                            const InputDecoration(labelText: '居住城市，留空不限'),
                        onChanged: (v) => update(() => city = v.trim())),
                    FilledButton(
                        onPressed: () async {
                          final ok = await prefs.setStringList(
                              key, ['$low', '$high', '$sex', city]);
                          if (mounted && session == _session) {
                            toast(ok ? '已在本机保存本账号的择偶条件' : '保存失败，请重试');
                          }
                        },
                        child: const Text('保存择偶条件')),
                    if (candidates.isEmpty)
                      emptyHint('暂无符合条件的人，试试放宽条件', icon: Icons.search),
                    for (final u in candidates)
                      ListTile(
                          leading: portrait(u['uid']),
                          title: personName(u['uid'], u['name']),
                          subtitle: Text(
                              [
                                details(u),
                                if (common(u).isNotEmpty)
                                  '共同兴趣 · ${common(u).join("、")}'
                              ].join('\n'),
                              style: sub),
                          onTap: () => Navigator.pop(c, u['uid']))
                  ]));
            }));
    if (mounted &&
        session == _session &&
        picked != null &&
        person(picked).isNotEmpty) {
      await profile(person(picked) as RowData);
    }
  }

  Future<void> topicList() async {
    final topics = popularTopics(posts
        .where((p) => !has(p['userId'], 'block'))
        .map((p) => (p['content'] ?? '').toString()));
    final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(pad),
                    children: [
                  sheetHandle(),
                  const Text('兴趣话题', style: heading),
                  const Text('按已加载的动态篇数排序。发布时写上 #话题名 即可参与。', style: sub),
                  if (topics.isEmpty) emptyHint('暂时没有话题', icon: Icons.tag),
                  for (final t in topics)
                    ListTile(
                        title: Text('#$t'), onTap: () => Navigator.pop(c, t))
                ])));
    if (choice != null && mounted) {
      page = 1;
      feedTab = '广场';
      keywords[1] = '#$choice';
      redraw();
    }
  }

  Future<void> incomePage() async {
    List rows = [];
    if (!await run(() async {
          rows = (await api.get('/local/hub/earnings')).data as List;
        }) ||
        !mounted) {
      return;
    }
    int sum(String key) =>
        rows.fold<int>(0, (total, r) => total + (r[key] as num).toInt());
    await showModalBottomSheet<void>(
        context: context,
        builder: (c) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(pad),
                    children: [
                  sheetHandle(),
                  const Text('聊天收益', style: heading),
                  Text('累计 ${sum("total")} 金币', style: titleStyle),
                  Text('今日 ${sum("today")} · 本月 ${sum("monthTotal")}',
                      style: sub),
                  if (rows.isEmpty)
                    emptyHint('还没有聊天收入', icon: Icons.receipt_long),
                  for (final row in rows)
                    ListTile(
                        title: Text(row['kind']),
                        subtitle: Text("${row['entries']} 笔"),
                        trailing: Text("+${row['total']}")),
                  const Text('仅统计已到账的私聊入口费和单条解锁费，不含充值、签到或礼物。测试金币不可提现。',
                      style: sub),
                  TextButton(
                      onPressed: () {
                        Navigator.pop(c);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => _RecordsPage(this)));
                      },
                      child: const Text('金币账单'))
                ])));
  }

  Future<void> toggleInvisible() async {
    final next = hub['invisible'] != true;
    final agree = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: Text(next ? '开启隐身访问？' : '关闭隐身访问？'),
                content: Text(
                    next ? '会员有效期内浏览资料不新增访客记录，不删除既有记录。' : '浏览他人资料将恢复访客记录。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('确认'))
                ]));
    if (agree == true &&
        mounted &&
        await run(() async {
          await api.post('/local/hub/invisible', data: {'active': next});
          await load();
        }) &&
        mounted) {
      toast(next ? '已开启隐身访问' : '已关闭隐身访问');
    }
  }

  Future<void> guide(String section) async {
    final tasks = section == '活跃任务';
    final rows = <String, bool>{
      '填写个人简介': (data!['profile']['bio'] ?? '').toString().trim().isNotEmpty,
      '填写兴趣': interests(data!['profile']).isNotEmpty,
      if (enabled('签到')) '今日签到': data!['signed'] == true,
      if (enabled('follow')) '关注一位用户': users.any((u) => u['following'] > 0),
      if (enabled('invite')) '邀请一位用户': (hub['invite']['total'] ?? 0) > 0,
    };
    await showModalBottomSheet<void>(
        context: context,
        builder: (c) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(pad),
                    children: [
                  sheetHandle(),
                  Text(section, style: heading),
                  if (tasks) ...[
                    const Text('根据当前账号状态更新，除签到外不额外发放金币。', style: sub),
                    for (final row in rows.entries)
                      ListTile(
                          title: Text(row.key),
                          trailing: Icon(
                              row.value
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              color: row.value ? ok : muted))
                  ] else ...[
                    const ListTile(
                        title: Text('本地测试约定'),
                        subtitle: Text(
                            '仅供成年人测试。禁止冒用身份、骚扰、招揽转账或发布违法内容。请勿填写真实证件和支付信息。')),
                    const ListTile(
                        title: Text('充值与消费'),
                        subtitle: Text(
                            '充值和会员开通均为模拟操作。私聊入口费和单条解锁费分别确认、独立计费。解锁前核对金额，支付记录可在金币账单中查看。')),
                    const ListTile(
                        title: Text('防诈骗提醒'),
                        subtitle: Text(
                            '不要向陌生人提供验证码或转账。遇到诱导投资、借款或线下汇款，请停止联系，在对方资料页举报和拉黑。')),
                    const ListTile(
                        title: Text('隐私与反馈'),
                        subtitle: Text(
                            '公开资料及动态可被其他人查看。择偶条件仅保存在本机。通过“我的 → 隐私与账号”提交注销申请，争议可通过客服反馈。'))
                  ]
                ])));
  }
}
