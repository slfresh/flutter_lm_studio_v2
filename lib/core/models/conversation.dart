import 'package:equatable/equatable.dart';

class Conversation extends Equatable {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime lastMessageAt;
  final String? modelUsed;
  final int messageCount;

  const Conversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.lastMessageAt,
    this.modelUsed,
    this.messageCount = 0,
  });

  factory Conversation.fromMap(Map<String, dynamic> map) {
    return Conversation(
      id: map['id'] as String,
      title: map['title'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      lastMessageAt: DateTime.fromMillisecondsSinceEpoch(map['last_message_at'] as int),
      modelUsed: map['model_used'] as String?,
      messageCount: map['message_count'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'created_at': createdAt.millisecondsSinceEpoch,
      'last_message_at': lastMessageAt.millisecondsSinceEpoch,
      'model_used': modelUsed,
      'message_count': messageCount,
    };
  }

  Conversation copyWith({
    String? id,
    String? title,
    DateTime? createdAt,
    DateTime? lastMessageAt,
    String? modelUsed,
    int? messageCount,
  }) {
    return Conversation(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      modelUsed: modelUsed ?? this.modelUsed,
      messageCount: messageCount ?? this.messageCount,
    );
  }

  @override
  List<Object?> get props => [id, title, createdAt, lastMessageAt, modelUsed, messageCount];
}