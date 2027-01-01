part of 'local.dart';

// 金币记录和历史私聊都按递减 ID 翻页，历史页与实时会话分开。
class _RecordsPage extends StatefulWidget {
  const _RecordsPage(this.owner, {this.peer, this.before, this.paid});
  final _SocialState owner;
  final int? peer, before;
  final SoulChatPaidController? paid;

  @override
  State<_RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<_RecordsPage> {
  final rows = <dynamic>[];
  String direction = 'all';
  bool loading = false, more = true;
  String error = '';
  bool get ledger => widget.peer == null;

  @override
  void initState() {
    super.initState();
    fetch();
  }

  int? retryMessage;

  Future<void> fetch({String? filter, int? messageId}) async {
    if (loading) return;
    setState(() {
      if (filter != null) {
        rows.clear();
        direction = filter;
        more = true;
      }
      loading = true;
      error = '';
    });
    retryMessage = messageId;
    final cursor = messageId != null ? messageId + 1 :
        rows.isEmpty ? widget.before : rows.last['id'];
    try {
      final response = await api
          .get(ledger ? '/local/ledger' : '/local/thread', queryParameters: {
        if (ledger) 'direction': direction else 'peer': widget.peer,
        if (cursor != null) 'before': cursor,
      });
      if (!mounted) return;
      final page = response.data;
      if (page is! List || !page.every((m) => m is Map && m['id'] is int)) {
        throw DioException(requestOptions: response.requestOptions);
      }
      if (messageId != null) {
        final match = page.where((m) => m['id'] == messageId && m['locked'] != 1);
        final index = rows.indexWhere((m) => m['id'] == messageId);
        if (match.isEmpty || index < 0) throw DioException(requestOptions: response.requestOptions);
        setState(() {
          rows[index] = match.first;
          retryMessage = null;
        });
        return;
      }
      setState(() {
        rows.addAll(page);
        more = page.length == (ledger ? 30 : 100);
      });
    } on DioException catch (e) {
      if (!mounted) return;
      if (widget.owner.showAdmission(e)) return;
      if (e.response?.statusCode == 401) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        widget.owner.expired();
        return;
      }
      setState(() {
        error = e.response?.statusCode == 400 ? '该功能暂不可用，请返回刷新' : '加载失败';
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget row(Map item) {
    if (ledger) {
      final amount = item['amount'] as int;
      return ListTile(
          title: Text(item['kind']),
          subtitle: Text(item['stamp'], style: sub),
          trailing: Text('${amount > 0 ? '+' : ''}$amount 金币',
              style: TextStyle(color: amount > 0 ? gold : (amount < 0 ? muted : text))));
    }
    final paid = widget.paid;
    if (paid != null && item['locked'] == 1) {
      if (!widget.owner.enabled('chatPaidContent')) {
        return const ListTile(title: Text('付费内容暂不可解锁'));
      }
      if (retryMessage == item['id']) {
        return ListTile(title: Text(loading ? '正在获取内容' : '获取内容失败，点击重试'),
            onTap: loading ? null : () => fetch(messageId: item['id']));
      }
      final content = ChatPaidContent.fromMessage(Map<String, dynamic>.from(item), selfId: widget.owner.id);
      return ListTile(
        title: Text('付费内容 · ${content.priceGold} 金币'),
        subtitle: const Text('点击解锁', style: sub),
        onTap: loading || retryMessage != null ? null : () async {
          final unlocked = await paid.showUnlockMessage(context, content);
          if (!mounted) return;
          if (paid.lastError != null) {
            widget.owner.toast(paid.lastError!);
          } else if (unlocked) {
            await fetch(messageId: item['id']);
          }
        });
    }
    final sender = item['sender'] == widget.owner.id ? '我' : '对方';
    return ListTile(
        title: Text("$sender · ${item['stamp']}", style: sub),
        subtitle: item['media'] != null
            ? widget.owner.picture(item['media'])
            : Text(item['cost'] > 0
                ? "${item['body']} · ${item['cost']} 金币"
                : item['body']));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(ledger ? '金币账单' : '更早的消息')),
      body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(gap),
            child: box(Column(children: [
        if (ledger) ...[
          Wrap(spacing: gap, children: [
            for (final entry
                in const {'all': '全部', 'in': '收入', 'out': '支出'}.entries)
              ChoiceChip(
                  label: Text(entry.value, style: paymentText),
                  selectedColor: warmCard.first,
                  side: BorderSide(color: direction == entry.key ? accent : line),
                  showCheckmark: false,
                  selected: direction == entry.key,
                  onSelected: loading
                      ? null
                      : (selected) {
                          if (selected) fetch(filter: entry.key);
                        })
          ]),
          const Padding(
              padding: EdgeInsets.all(gap),
              child: Text('本地模拟金币，按时间倒序显示。背包赠送不重复扣费。', style: sub)),
        ],
        Expanded(
            child: ListView.builder(
                key: ValueKey(direction),
                itemCount: rows.length + 1,
                itemBuilder: (_, i) {
                  if (i < rows.length) return row(rows[i]);
                  if (loading) {
                    return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                            child: SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                    strokeWidth: 3, color: accent))));
                  }
                  if (error.isNotEmpty) {
                    return TextButton(
                        onPressed: () => fetch(messageId: retryMessage), child: Text('$error · 重试'));
                  }
                  if (more) {
                    return TextButton(
                        onPressed: fetch, style: TextButton.styleFrom(foregroundColor: accent),
                        child: const Text('加载更早记录'));
                  }
                  return rows.isEmpty
                      ? emptyHint('暂无记录',
                          detail: ledger ? '充值或消费后会出现在这里' : '没有更早的消息了',
                          icon: Icons.receipt_long_outlined)
                      : const Center(child: Text('没有更早记录了', style: sub));
                }))
      ])))));
}
