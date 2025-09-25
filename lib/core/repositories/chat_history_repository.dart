import 'dart:io';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../storage/file_storage_service.dart';
import '../models/conversation.dart';
import '../models/persistent_chat_message.dart';
import '../models/media_attachment.dart';
import '../models/chat_message.dart';

class ChatHistoryRepository {
  static ChatHistoryRepository? _instance;

  final DatabaseHelper _databaseHelper;
  final FileStorageService _fileStorageService;
  final Uuid _uuid;

  ChatHistoryRepository._internal()
      : _databaseHelper = DatabaseHelper(),
        _fileStorageService = FileStorageService(),
        _uuid = const Uuid();

  factory ChatHistoryRepository() {
    _instance ??= ChatHistoryRepository._internal();
    return _instance!;
  }

  // Conversation operations
  Future<Conversation> createConversation({
    String? title,
    String? modelUsed,
  }) async {
    final now = DateTime.now();
    final conversation = Conversation(
      id: _uuid.v4(),
      title: title ?? 'New Conversation',
      createdAt: now,
      lastMessageAt: now,
      modelUsed: modelUsed,
      messageCount: 0,
    );

    await _databaseHelper.insertConversation(conversation);
    return conversation;
  }

  Future<List<Conversation>> getConversations({
    int? limit,
    int? offset,
  }) async {
    return await _databaseHelper.getConversations(
      limit: limit,
      offset: offset,
    );
  }

  Future<Conversation?> getConversation(String id) async {
    return await _databaseHelper.getConversation(id);
  }

  Future<void> updateConversationTitle(String id, String title) async {
    final conversation = await _databaseHelper.getConversation(id);
    if (conversation != null) {
      final updatedConversation = conversation.copyWith(title: title);
      await _databaseHelper.updateConversation(updatedConversation);
    }
  }

  Future<void> deleteConversation(String id) async {
    // Get all messages to delete their media files
    final messages = await _databaseHelper.getMessages(id);

    // Delete media files for all messages
    for (final message in messages) {
      for (final attachment in message.attachments) {
        await _fileStorageService.deleteMediaFile(attachment);
      }
    }

    // Delete conversation directory
    await _fileStorageService.deleteConversationMedia(id);

    // Delete from database (cascade will handle messages and attachments)
    await _databaseHelper.deleteConversation(id);
  }

  // Message operations
  Future<PersistentChatMessage> saveMessage({
    required String conversationId,
    required ChatMessage chatMessage,
    String? modelUsed,
    int? tokenCount,
    List<File>? mediaFiles,
  }) async {
    final messageId = _uuid.v4();
    final attachments = <MediaAttachment>[];

    // Process media files if any
    if (mediaFiles != null && mediaFiles.isNotEmpty) {
      for (final file in mediaFiles) {
        final attachment = await _fileStorageService.saveMediaFile(
          conversationId: conversationId,
          sourceFile: file,
        );
        attachments.add(attachment);
      }
    }

    // Create persistent message
    final persistentMessage = PersistentChatMessage.fromChatMessage(
      chatMessage,
      id: messageId,
      conversationId: conversationId,
      modelUsed: modelUsed,
      tokenCount: tokenCount,
      attachments: attachments,
    );

    // Save to database
    await _databaseHelper.insertMessage(persistentMessage);

    return persistentMessage;
  }

  Future<List<PersistentChatMessage>> getMessages(
    String conversationId, {
    int? limit,
    int? offset,
  }) async {
    return await _databaseHelper.getMessages(
      conversationId,
      limit: limit,
      offset: offset,
    );
  }

  Future<List<ChatMessage>> getMessagesAsChatMessages(String conversationId) async {
    final persistentMessages = await getMessages(conversationId);
    return persistentMessages.map((msg) => msg.toChatMessage()).toList();
  }

  Future<void> deleteMessage(String messageId) async {
    // First get the message to access its attachments
    final messages = await _databaseHelper.getMessages(''); // We need to modify this method
    final message = messages.firstWhere((msg) => msg.id == messageId);

    // Delete media files
    for (final attachment in message.attachments) {
      await _fileStorageService.deleteMediaFile(attachment);
    }

    // Delete from database
    await _databaseHelper.deleteMessage(messageId);
  }

  // Search operations
  Future<List<PersistentChatMessage>> searchMessages(
    String query, {
    String? conversationId,
    int? limit,
  }) async {
    return await _databaseHelper.searchMessages(
      query,
      conversationId: conversationId,
      limit: limit,
    );
  }

  // Utility operations
  Future<int> getConversationMessageCount(String conversationId) async {
    return await _databaseHelper.getConversationMessageCount(conversationId);
  }

  Future<void> generateConversationTitle(String conversationId) async {
    // Get first few messages to generate a meaningful title
    final messages = await getMessages(conversationId, limit: 3);

    if (messages.isNotEmpty) {
      // Simple title generation based on first user message
      final userMessages = messages.where((msg) => msg.role == 'user');

      if (userMessages.isNotEmpty) {
        final firstMessage = userMessages.first.content;
        String title = firstMessage.length > 50
            ? '${firstMessage.substring(0, 47)}...'
            : firstMessage;

        // Clean up the title
        title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (title.isEmpty) title = 'New Conversation';

        await updateConversationTitle(conversationId, title);
      }
    }
  }

  // Export/Import operations
  Future<Map<String, dynamic>> exportConversation(String conversationId) async {
    final conversation = await getConversation(conversationId);
    final messages = await getMessages(conversationId);

    if (conversation == null) {
      throw Exception('Conversation not found');
    }

    return {
      'conversation': conversation.toMap(),
      'messages': messages.map((msg) => {
        ...msg.toMap(),
        'attachments': msg.attachments.map((att) => att.toMap()).toList(),
      }).toList(),
      'exportedAt': DateTime.now().toIso8601String(),
      'version': '1.0',
    };
  }

  // Storage management
  Future<int> getTotalStorageSize() async {
    return await _fileStorageService.getStorageSize();
  }

  Future<void> clearAllData() async {
    await _fileStorageService.clearAllStorage();
    await _databaseHelper.clearAllData();
  }

  // Cleanup operations
  Future<void> cleanupOrphanedFiles() async {
    // This would scan the file system and database to remove orphaned files
    // Implementation would be more complex and could be added later
  }

  Future<void> close() async {
    await _databaseHelper.close();
  }
}