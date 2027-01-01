part of 'local.dart';

extension _Hub on _SocialState {
  Map get hub => data!['hub'];
  bool enabled(String key) => hub['features'].contains(key);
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
      if (admissionStatus == null) await load();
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

  Widget conversationMenu(int peer, bool pinned, bool silenced) {
    final options = {
      if (pinned) 'unpin': '取消置顶' else if (enabled('pin')) 'pin': '置顶会话',
      if (silenced) 'unmute': '恢复提醒' else if (enabled('mute')) 'mute': '消息免打扰',
    };
    if (options.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: '会话设置',
      itemBuilder: (_) => [
        for (final option in options.entries)
          PopupMenuItem(value: option.key, child: Text(option.value))
      ],
      onSelected: (kind) => run(() async {
        await api.post('/local/hub/act', data: {'kind':kind,'peer':peer});
        await load();
        if (mounted && kind == 'mute') toast('已静音新消息，语音和视频来电仍会提醒');
      }),
    );
  }

  Future<void> privacy() async {
    if (!await run(load) || !mounted) return;
    final requests = (hub['cases'] as List).where((r) => r['kind'] == '注销申请');
    final latest = requests.isEmpty ? null : requests.first;
    final submit = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true,
      builder: (c) => SafeArea(child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(pad), children: [
        sheetHandle(),
        const Text('隐私与账号', style: heading),
        const SizedBox(height: gap),
        box(const ListTile(title: Text('本地体验说明'),
          subtitle: Text('公开资料和动态可被其他用户查看。聊天记录保存在本地服务，未发送的草稿仅在当前登录会话内保留。请勿上传真实证件。'))),
        const SizedBox(height: gap),
        box(ListTile(title: const Text('资料访问记录'),
          subtitle: Text(hub['invisible'] == true ? '会员隐身已开启，不新增访客记录。' : enabled('visit') ? '浏览他人资料会产生访客记录。' : '当前不新增访客记录，原有记录仍保留。'))),
        const SizedBox(height: gap),
        box(const ListTile(title: Text('消息与安全'),
          subtitle: Text('在消息页的会话设置中可关闭该会话的新消息提醒。举报和拉黑在对方资料页，黑名单在交友与服务中。'))),
        const SizedBox(height: gap),
        box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ListTile(title: Text('申请注销账号'),
            subtitle: Text('仅提交本地工单，受理不会删除账号、清除数据或变更金币。处理进度可在办理记录查看。')),
          if (latest != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(pad, 0, pad, gap),
              child: Text("最近申请 · ${ticketStatus(latest)}  ${latest['reply']}", style: sub)),
          if (!enabled('signoff'))
            const Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, gap),
              child: Text('暂未开放新申请，可在交友与服务中联系客服。', style: sub))
          else if (latest == null || latest['state'] != 'pending')
            Padding(
              padding: const EdgeInsets.fromLTRB(pad, 0, pad, pad),
              child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('提交注销申请'))),
        ])),
      ])));
    if (submit != true || !mounted) return;
    await requestSignoff();
  }

  Future<void> requestSignoff() async {
    final answer = await prompt('确认提交注销申请？', '将提交给本地管理员审核。不会自动删除账号。', fixed: true);
    if (answer == null || !mounted) return;
    await run(() async {
      await api.post('/local/hub/act', data: {'kind':'注销申请','text':'确认申请注销'});
      if (admissionStatus == null) await load();
      if (mounted) toast('申请已提交，受理不会自动删除账号');
    });
  }

  String ticketStatus(Map row) => switch (row['state']) {
    'pending' => '待处理',
    'approved' => row['kind'] == '注销申请' ? '已受理' : '已通过',
    'rejected' => '已拒绝',
    _ => '状态未知',
  };

  Future<void> hubMenu() async {
    if (!await run(load) || !mounted) return;
    final invite = hub['invite'];
    final applications = ['模拟认证', '主播申请', '公会入驻', '红娘牵线'].where(enabled).toList();
    final result = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(pad),
                    children: [
                      sheetHandle(),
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
                      '办理记录',
                      if(enabled('match') && enabled('filters')) '婚恋匹配',
                      if(enabled('feed') && enabled('postSearch')) '兴趣话题',
                      if(enabled('ledger')) '聊天收益',
                      if(enabled('visit') && vip) '隐身访问',
                      '活跃任务',
                      '规则与安全'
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
                  if (applications.isNotEmpty)
                    const Text('本地申请 · 不采集证件，不涉及真实交易', style: sub),
                  for (final key in [...applications, '客服'])
                    ListTile(
                        title: Text(key),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(c, key))
                ])));
    if (!mounted || result == null) return;
    if (result == '婚恋匹配') return partnerSearch();
    if (result == '兴趣话题') return topicList();
    if (result == '聊天收益') return incomePage();
    if (result == '隐身访问') return toggleInvisible();
    if (result == '活跃任务' || result == '规则与安全') return guide(result);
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
              sheetHandle(),
              ListTile(title: Text(result, style: heading)),
              if (items.isEmpty)
                emptyHint('暂无记录', icon: Icons.inbox_outlined),
              for (final row in items)
                if (tickets)
                  ListTile(
                      title: Row(children: [
                        Expanded(child: Text("${row['kind']}")),
                        statusPill(ticketStatus(row),
                            color: switch (row['state']) {
                              'approved' => ok,
                              'rejected' => danger,
                              _ => gold,
                            }),
                      ]),
                      subtitle: Text("${row['stamp']}  ${row['reply']}", style: sub))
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
                      const SizedBox(height: gap),
                      Row(children: [
                        for (final lower in [true, false])
                          Expanded(
                              child: Padding(
                                  padding: EdgeInsets.only(
                                      right: lower ? gap : 0),
                                  child: TextFormField(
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
                                          })))),
                      ]),
                      if ((low ?? 0) > (high ?? 999))
                        const Padding(
                            padding: EdgeInsets.only(top: smallGap),
                            child: Text('最小年龄不能大于最大年龄', style: sub))
                    ])),
                    actions: [
                      TextButton(
                          style: TextButton.styleFrom(
                              backgroundColor: panel2,
                              foregroundColor: text,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999))),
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
