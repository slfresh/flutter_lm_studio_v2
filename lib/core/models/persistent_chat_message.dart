import 'package:equatable/equatable.dart';
import 'chat_message.dart';
import 'media_attachment.dart';

class ChatMessageRole {
  static const String user = 'user';
  static const String assistant = 'assistant';
  static const String system = 'system';
}

class PersistentChatMessage extends Equatable {
  final String id;
  final String conversationId;
  final String role;
  final String content;
  final DateTime timestamp;
  final String? modelUsed;
  final int? tokenCount;
  final List<MediaAttachment> attachments;
  final bool isError;

  const PersistentChatMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.timestamp,
    this.modelUsed,
    this.tokenCount,
    this.attachments = const [],
    this.isError = false,
  });

  factory PersistentChatMessage.fromChatMessage(
    ChatMessage chatMessage, {
    required String id,
    required String conversationId,
    String? modelUsed,
    int? tokenCount,
    List<MediaAttachment> attachments = const [],
  }) {
    return PersistentChatMessage(
      id: id,
      conversationId: conversationId,
      role: chatMessage.role,
      content: chatMessage.content,
      timestamp: chatMessage.timestamp,
      modelUsed: modelUsed,
      tokenCount: tokenCount,
      attachments: attachments,
      isError: chatMessage.isCancelled,
    );
  }

  ChatMessage toChatMessage() {
    return ChatMessage(
      role: role,
      content: content,
      timestamp: timestamp,
      isCancelled: isError,
    );
  }

  factory PersistentChatMessage.fromMap(Map<String, dynamic> map) {
    return PersistentChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      role: map['role'] as String,
      content: map['content'] as String,
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
      modelUsed: map['model_used'] as String?,
      tokenCount: map['token_count'] as int?,
      attachments: [], // Will be loaded separately
      isError: (map['is_error'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'conversation_id': conversationId,
      'role': role.toString().split('.').last,
      'content': content,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'model_used': modelUsed,
      'token_count': tokenCount,
      'is_error': isError ? 1 : 0,
    };
  }

  PersistentChatMessage copyWith({
    String? id,
    String? conversationId,
    String? role,
    String? content,
    DateTime? timestamp,
    String? modelUsed,
    int? tokenCount,
    List<MediaAttachment>? attachments,
    bool? isError,
  }) {
    return PersistentChatMessage(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      role: role ?? this.role,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      modelUsed: modelUsed ?? this.modelUsed,
      tokenCount: tokenCount ?? this.tokenCount,
      attachments: attachments ?? this.attachments,
      isError: isError ?? this.isError,
    );
  }

  @override
  List<Object?> get props => [
        id,
        conversationId,
        role,
        content,
        timestamp,
        modelUsed,
        tokenCount,
        attachments,
        isError,
      ];
}