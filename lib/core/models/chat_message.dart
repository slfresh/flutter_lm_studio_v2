import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'media_attachment.dart';

class ChatMessage extends Equatable {
  final String id;
  final String role;
  final String content;
  final DateTime timestamp;
  final bool isCancelled;
  final int? elapsedMs;
  final int? tokenCount;
  final double? tokensPerSecond;
  final List<MediaAttachment> attachments;

  ChatMessage({
    String? id,
    required this.role,
    required this.content,
    DateTime? timestamp,
    this.isCancelled = false,
    this.elapsedMs,
    this.tokenCount,
    this.tokensPerSecond,
    this.attachments = const [],
  })  : id = id ?? DateTime.now().millisecondsSinceEpoch.toString(),
        timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
      };

  Future<Map<String, dynamic>> toRequestJson() async {
    final List<Map<String, dynamic>> contentParts = [];

    if (content.trim().isNotEmpty) {
      contentParts.add({
        'type': 'text',
        'text': content,
      });
    }

    for (final attachment in attachments) {
      final file = File(attachment.filePath);
      final exists = await file.exists();
      if (!exists) {
        contentParts.add({
          'type': 'text',
          'text': '[Missing attachment: ${attachment.fileName}]',
        });
        continue;
      }

      if (attachment.type == MessageMediaType.image) {
        final bytes = await file.readAsBytes();
        final base64Data = base64Encode(bytes);
        final dataUrl = 'data:${attachment.mimeType};base64,$base64Data';
        contentParts.add({
          'type': 'image_url',
          'image_url': {'url': dataUrl},
        });
      } else {
        contentParts.add({
          'type': 'text',
          'text': '[${attachment.type.name} attachment: ${attachment.fileName}]',
        });
      }
    }

    if (contentParts.isEmpty) {
      contentParts.add({'type': 'text', 'text': ''});
    }

    return {
      'role': role,
      'content': contentParts,
    };
  }

  factory ChatMessage.user(String content, {List<MediaAttachment> attachments = const []}) => ChatMessage(
        role: 'user',
        content: content,
        attachments: attachments,
      );

  factory ChatMessage.assistant(String content, {List<MediaAttachment> attachments = const []}) => ChatMessage(
        role: 'assistant',
        content: content,
        attachments: attachments,
      );

  factory ChatMessage.system(String content, {List<MediaAttachment> attachments = const []}) => ChatMessage(
        role: 'system',
        content: content,
        attachments: attachments,
      );

  ChatMessage copyWith({
    String? id,
    String? role,
    String? content,
    DateTime? timestamp,
    bool? isCancelled,
    int? elapsedMs,
    int? tokenCount,
    double? tokensPerSecond,
    List<MediaAttachment>? attachments,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      isCancelled: isCancelled ?? this.isCancelled,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      tokenCount: tokenCount ?? this.tokenCount,
      tokensPerSecond: tokensPerSecond ?? this.tokensPerSecond,
      attachments: attachments ?? this.attachments,
    );
  }

  @override
  List<Object?> get props => [id, role, content, timestamp, isCancelled, elapsedMs, tokenCount, tokensPerSecond, attachments];
}