part of 'local.dart';

extension _Hub on _SocialState {
  Map get hub => data!['hub'];
  List get relations => hub['relations'];
  bool has(int uid, String kind) =>
      relations.any((r) => r['uid'] == uid && r['kind'] == kind);
  bool online(int uid) => hub['online'].contains(uid);

  Future<String?> prompt(String title, String hint,
      {bool fixed = false}) async {
    var value = fixed ? '本地测试' : '';
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
                  title: Text(title),
                  content: fixed
                      ? Text(hint)
                      : SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(hint, style: sub),
                          TextField(
                              autofocus: true,
                              maxLength: 300,
                              maxLines: 3,
                              onChanged: (v) => update(() => value = v.trim()))
                        ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('取消')),
                    FilledButton(
                        onPressed: value.isEmpty
                            ? null
                            : () => Navigator.pop(c, value),
                        child: const Text('确认'))
                  ])),
    );
  }

  Future<void> hubAction(String kind, {int peer = 0}) async {
    var text = '';
    if (kind == 'block' || kind == '模拟认证') {
      final answer = await prompt(
          kind == 'block' ? '确认拉黑' : '模拟认证',
          kind == 'block'
              ? '双方将解除关注和心动，不能再发私聊、礼物或新呼叫。'
              : '仅提交测试申请，不采集证件和人脸，不代表通过真实身份核验。',
          fixed: true);
      if (answer == null) return;
      text = answer;
    } else if (!['heart', 'unheart', 'unblock'].contains(kind)) {
      final answer = await prompt(
          kind == 'invite' ? '绑定邀请人' : kind,
          kind == 'invite'
              ? '填写邀请码。绑定一次后不可修改，本地测试不发奖励。'
              : kind == '相亲预约'
                  ? '填写期望日期和时间，由后台处理。请勿填写联系方式。'
                  : '仅限本地模拟，请填写说明，勿提供真实身份信息。');
      if (answer == null) return;
      text = answer;
    }
    if (!mounted) return;
    await run(() async {
      await api.post('/local/hub/act',
          data: {'kind': kind, 'peer': peer, 'text': text});
      await load();
      if (mounted) {
        toast(const {
              'block': '已拉黑',
              'unblock': '已解除拉黑',
              'heart': '已送出心动',
              'unheart': '已取消心动',
              'invite': '已绑定邀请人'
            }[kind] ??
            '已提交，可在办理记录查看');
      }
    });
  }

  Future<void> hubMenu() async {
    if (!await run(load) || !mounted) return;
    final invite = hub['invite'];
    final result = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(pad),
                    children: [
                  const Text('交友与服务', style: heading),
                  for (final n in hub['notices'])
                    ListTile(
                        leading: const Icon(Icons.campaign),
                        title: Text(n['body'])),
                  Wrap(spacing: gap, children: [
                    for (final key in [
                      '互关好友',
                      '我的访客',
                      '喜欢我的',
                      '我的心动',
                      '黑名单',
                      '办理记录'
                    ])
                      ActionChip(
                          label: Text(key),
                          onPressed: () => Navigator.pop(c, key))
                  ]),
                  ListTile(
                      leading: const Icon(Icons.person_add_alt),
                      title: Text("邀请码  ${invite['code']}"),
                      subtitle: Text(
                          "已邀请 ${invite['total']} 人 · ${invite['inviter'] == null ? '未绑定邀请人' : '邀请人 ID ${invite['inviter']}'}"),
                      trailing: IconButton(
                          icon: const Icon(Icons.copy),
                          tooltip: '复制邀请码',
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: invite['code']));
                            if (c.mounted) Navigator.pop(c, 'copied');
                          })),
                  if (invite['inviter'] == null && hub['features'].contains('invite'))
                    ListTile(
                        title: const Text('绑定邀请人'),
                        onTap: () => Navigator.pop(c, 'invite')),
                  const Text('本地申请 · 不采集证件，不涉及真实交易', style: sub),
                  for (final key in ['模拟认证', '主播申请', '公会入驻', '红娘牵线', '客服'])
                    ListTile(
                        title: Text(key),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(c, key))
                ])));
    if (!mounted || result == null) return;
    if (result == 'copied') {
      toast('邀请码已复制');
      return;
    }
    const kinds = {
      '我的访客': 'in_visit',
      '喜欢我的': 'in_heart',
      '我的心动': 'heart',
      '黑名单': 'block'
    };
    final k = kinds[result];
    final tickets = result == '办理记录';
    if (k == null && !tickets && result != '互关好友') {
      await hubAction(result);
      return;
    }
    final List items = tickets
        ? hub['cases']
        : k == null
            ? users.where((u) => u['following'] > 0 && u['fan'] > 0).toList()
            : relations.where((r) => r['kind'] == k).toList();
    final picked = await showModalBottomSheet<int>(
        context: context,
        builder: (c) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              ListTile(title: Text(result, style: heading)),
              if (items.isEmpty)
                const ListTile(title: Text('暂无记录', style: sub)),
              for (final row in items)
                if (tickets)
                  ListTile(
                      title: Text("${row['kind']} · ${const {
                        'pending': '待处理',
                        'approved': '已通过',
                        'rejected': '已拒绝'
                      }[row['state']]}"),
                      subtitle: Text("${row['stamp']}  ${row['reply']}"))
                else
                  ListTile(
                      leading: portrait(row['uid']),
                      title: Text(person(row['uid'])['name'] ?? '用户'),
                      subtitle: Text(row['stamp'] ?? '', style: sub),
                      trailing: k == 'block'
                          ? const Text('解除拉黑')
                          : const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(c, row['uid']))
            ])));
    if (!mounted || picked == null) return;
    if (k == 'block') {
      await hubAction('unblock', peer: picked);
    } else {
      await profile(users.firstWhere((u) => u['uid'] == picked));
    }
  }

  Future<void> advancedFilters() async {
    String city = region;
    int? low = minAge, high = maxAge;
    final apply = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    title: const Text('年龄和城市'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          initialValue: city,
                          decoration: const InputDecoration(labelText: '城市'),
                          maxLength: 30,
                          onChanged: (v) => city = v.trim()),
                      for (final lower in [true, false])
                        TextFormField(
                            initialValue:
                                (lower ? low : high)?.toString() ?? '',
                            maxLength: 3,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: InputDecoration(
                                labelText: lower ? '最小年龄' : '最大年龄'),
                            onChanged: (v) => update(() {
                                  if (lower) {
                                    low = int.tryParse(v);
                                  } else {
                                    high = int.tryParse(v);
                                  }
                                })),
                      if ((low ?? 0) > (high ?? 999))
                        const Text('最小年龄不能大于最大年龄', style: sub)
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('清空')),
                      FilledButton(
                          onPressed: (low ?? 0) > (high ?? 999)
                              ? null
                              : () => Navigator.pop(c, true),
                          child: const Text('应用'))
                    ])));
    if (apply == null || !mounted) return;
    region = apply ? city : '';
    minAge = apply ? low : null;
    maxAge = apply ? high : null;
    redraw();
  }
}
