/// Models for single-message and whole-session paid private chat (client-side).

enum ChatPaidApiStatus {
  ready,
  unavailable,
}

/// Suggested defaults while some PRD items stay open.
class ChatPaidDefaults {
  static const int minPrice = 1;
  static const int maxPrice = 99999;
  static const int defaultPrice = 10;
  static const int unlockHintMaxChars = 20;

  /// Text paid visibility stays off until product confirms.
  static const bool allowTextPaid = false;

  static const bool keepUnlockedAfterBlock = true;
  static const bool vipWaivesChatPaid = false;
}

class ChatPaidContent {
  const ChatPaidContent({
    required this.paid,
    required this.priceGold,
    this.unlockHint = '',
    this.unlocked = false,
    this.messageId,
    this.kind = 'image',
  });

  final bool paid;
  final int priceGold;
  final String unlockHint;
  final bool unlocked;
  final int? messageId;
  final String kind;

  bool get isLocked => paid && !unlocked;

  factory ChatPaidContent.fromMessage(Map<String, dynamic> m,
      {required int selfId}) {
    if (m['recalled'] == 1 || m['recalled'] == true) {
      return const ChatPaidContent(paid: false, priceGold: 0);
    }
    final paid = m['paid'] == true || m['paid'] == 1;
    final unlocked = m['unlocked'] == true ||
        m['unlocked'] == 1 ||
        m['sender'] == selfId;
    final priceRaw = m['priceGold'] ?? m['price'] ?? 0;
    final idRaw = m['id'];
    return ChatPaidContent(
      paid: paid,
      priceGold: priceRaw is num ? priceRaw.toInt() : int.tryParse('${priceRaw}') ?? 0,
      unlockHint: '${m['hint'] ?? m['unlockHint'] ?? ''}',
      unlocked: unlocked,
      messageId: idRaw is num ? idRaw.toInt() : int.tryParse('${idRaw}'),
      kind: (m['kind'] as String?) ??
          (m['media'] != null || paid ? 'image' : 'text'),
    );
  }
}

class ChatSessionPaid {
  const ChatSessionPaid({
    this.myEnabled = false,
    this.myPrice = 0,
    this.peerEnabled = false,
    this.peerPrice = 0,
    this.locked = false,
    this.feature = false,
    this.peerName = '',
  });

  final bool myEnabled;
  final int myPrice;
  final bool peerEnabled;
  final int peerPrice;
  /// Server-computed: viewer must pay entry fee before reading the thread.
  final bool locked;
  final bool feature;
  final String peerName;

  bool get needsEntry => locked;
  bool get enabled => myEnabled;
  int get entryPriceGold => locked
      ? peerPrice
      : (myEnabled ? myPrice : ChatPaidDefaults.defaultPrice);

  factory ChatSessionPaid.fromApi(Map<String, dynamic> row,
      {required String peerName}) {
    bool flag(dynamic v) => v == true || v == 1;
    int numOf(dynamic v) => v is num ? v.toInt() : int.tryParse('${v}') ?? 0;
    return ChatSessionPaid(
      myEnabled: flag(row['enabled']),
      myPrice: numOf(row['price']),
      peerEnabled: flag(row['peerEnabled']),
      peerPrice: numOf(row['peerPrice']),
      locked: flag(row['locked']),
      feature: flag(row['feature']),
      peerName: peerName,
    );
  }
}

class ChatPaidUnlockResult {
  const ChatPaidUnlockResult({
    required this.ok,
    this.applied = false,
    this.balance,
    this.error,
    this.waitingBackend = false,
  });

  final bool ok;
  final bool applied;
  final int? balance;
  final String? error;
  final bool waitingBackend;
}
