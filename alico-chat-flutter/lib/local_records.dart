part of 'local.dart';

// 金币记录和历史私聊都按递减 ID 翻页，历史页与实时会话分开。
class _RecordsPage extends StatefulWidget {
  const _RecordsPage(this.owner, {this.peer, this.before});
  final _SocialState owner;
  final int? peer, before;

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

  Future<void> fetch({String? filter}) async {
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
    final cursor = rows.isEmpty ? widget.before : rows.last['id'];
    try {
      final response = await api
          .get(ledger ? '/local/ledger' : '/local/thread', queryParameters: {
        if (ledger) 'direction': direction else 'peer': widget.peer,
        if (cursor != null) 'before': cursor,
      });
      if (!mounted) return;
      final page = response.data as List;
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
              style: const TextStyle(color: gold)));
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
          child: Column(children: [
        if (ledger) ...[
          Wrap(spacing: gap, children: [
            for (final entry
                in const {'all': '全部', 'in': '收入', 'out': '支出'}.entries)
              ChoiceChip(
                  label: Text(entry.value, style: paymentText),
                  selectedColor: warmCard.first,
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
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (error.isNotEmpty) {
                    return TextButton(
                        onPressed: fetch, child: Text('$error · 重试'));
                  }
                  if (more) {
                    return TextButton(
                        onPressed: fetch, child: const Text('加载更早记录'));
                  }
                  return Center(
                      child:
                          Text(rows.isEmpty ? '暂无记录' : '没有更早记录了', style: sub));
                }))
      ])));
}
