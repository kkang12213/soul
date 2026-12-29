import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'local_theme.dart';

bool isChatText(Map message) =>
    message['recalled'] == 0 &&
    message['media'] == null &&
    message['cost'] == 0 &&
    (message['body'] as String).trim().isNotEmpty;

List searchChat(List messages, String query) {
  final keyword = query.trim().toLowerCase();
  if (keyword.isEmpty) return messages;
  return messages
      .where((m) =>
          isChatText(m) &&
          (m['body'] as String).toLowerCase().contains(keyword))
      .toList();
}

AppBar chatSearchBar(ValueChanged<String?> change) => AppBar(
      title: TextField(
        autofocus: true,
        decoration: const InputDecoration(
          hintText: '最近100条中搜文字',
          hintStyle: sub,
        ),
        onChanged: change,
      ),
      actions: [
        IconButton(
            tooltip: '关闭搜索',
            onPressed: () => change(null),
            icon: const Icon(Icons.close)),
      ],
    );

Future<String> copyChatText(String body) async {
  try {
    await Clipboard.setData(ClipboardData(text: body));
    return '消息已复制';
  } on PlatformException {
    return '复制失败，请重试';
  }
}
