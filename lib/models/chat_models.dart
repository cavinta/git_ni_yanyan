class Message {
  final String id;
  final String senderId;
  final String recipientId;
  final String text;
  final DateTime timestamp;
  final String type; // 'text', 'like', 'image'

  Message({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.text,
    required this.timestamp,
    this.type = 'text',
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id']?.toString() ?? '',
      senderId: json['sender_id'] ?? '',
      recipientId: json['recipient_id'] ?? '',
      text: json['content'] ?? '',
      timestamp: DateTime.parse(json['created_at']),
      type: json['type'] ?? 'text',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'sender_id': senderId,
      'recipient_id': recipientId,
      'content': text,
      'type': type,
      'created_at': timestamp.toIso8601String(),
    };
  }

  bool isSentBy(String userId) => senderId == userId;
}

class Conversation {
  final String userId;
  final String userName;
  final String userRole;
  final List<Message> messages;
  final int unreadCount;

  Conversation({
    required this.userId,
    required this.userName,
    required this.userRole,
    required this.messages,
    this.unreadCount = 0,
  });

  Message? get lastMessage => messages.isNotEmpty ? messages.first : null;
}
