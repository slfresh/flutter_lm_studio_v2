import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/conversation.dart';
import '../models/persistent_chat_message.dart';
import '../models/media_attachment.dart';

class DatabaseHelper {
  static DatabaseHelper? _instance;
  static Database? _database;

  DatabaseHelper._internal();

  factory DatabaseHelper() {
    _instance ??= DatabaseHelper._internal();
    return _instance!;
  }

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'lm_studio_chat.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // Create conversations table
    await db.execute('''
      CREATE TABLE conversations (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        last_message_at INTEGER NOT NULL,
        model_used TEXT,
        message_count INTEGER DEFAULT 0
      )
    ''');

    // Create messages table
    await db.execute('''
      CREATE TABLE messages (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        model_used TEXT,
        token_count INTEGER,
        is_error INTEGER DEFAULT 0,
        FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE
      )
    ''');

    // Create media_attachments table
    await db.execute('''
      CREATE TABLE media_attachments (
        id TEXT PRIMARY KEY,
        message_id TEXT NOT NULL,
        file_name TEXT NOT NULL,
        file_path TEXT NOT NULL,
        thumbnail_path TEXT,
        file_size INTEGER NOT NULL,
        mime_type TEXT NOT NULL,
        type INTEGER NOT NULL,
        duration INTEGER,
        FOREIGN KEY (message_id) REFERENCES messages (id) ON DELETE CASCADE
      )
    ''');

    // Create indexes for better performance
    await db.execute('CREATE INDEX idx_messages_conversation_id ON messages(conversation_id)');
    await db.execute('CREATE INDEX idx_messages_timestamp ON messages(timestamp)');
    await db.execute('CREATE INDEX idx_conversations_last_message_at ON conversations(last_message_at)');
    await db.execute('CREATE INDEX idx_media_attachments_message_id ON media_attachments(message_id)');

    // Enable foreign keys
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Handle future database migrations here
    if (oldVersion < newVersion) {
      // Migration logic will go here in future versions
    }
  }

  // Conversation operations
  Future<void> insertConversation(Conversation conversation) async {
    final db = await database;
    await db.insert(
      'conversations',
      conversation.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Conversation>> getConversations({int? limit, int? offset}) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'conversations',
      orderBy: 'last_message_at DESC',
      limit: limit,
      offset: offset,
    );

    return List.generate(maps.length, (i) => Conversation.fromMap(maps[i]));
  }

  Future<Conversation?> getConversation(String id) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'conversations',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isEmpty) return null;
    return Conversation.fromMap(maps.first);
  }

  Future<void> updateConversation(Conversation conversation) async {
    final db = await database;
    await db.update(
      'conversations',
      conversation.toMap(),
      where: 'id = ?',
      whereArgs: [conversation.id],
    );
  }

  Future<void> deleteConversation(String id) async {
    final db = await database;
    await db.delete(
      'conversations',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Message operations
  Future<void> insertMessage(PersistentChatMessage message) async {
    final db = await database;
    await db.transaction((txn) async {
      // Insert the message
      await txn.insert(
        'messages',
        message.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // Insert media attachments if any
      for (final attachment in message.attachments) {
        await txn.insert(
          'media_attachments',
          {
            ...attachment.toMap(),
            'message_id': message.id,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // Update conversation's last message time and message count
      await txn.rawUpdate('''
        UPDATE conversations
        SET last_message_at = ?, message_count = message_count + 1
        WHERE id = ?
      ''', [message.timestamp.millisecondsSinceEpoch, message.conversationId]);
    });
  }

  Future<List<PersistentChatMessage>> getMessages(
    String conversationId, {
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'timestamp ASC',
      limit: limit,
      offset: offset,
    );

    final messages = <PersistentChatMessage>[];

    for (final map in maps) {
      // Get attachments for this message
      final attachmentMaps = await db.query(
        'media_attachments',
        where: 'message_id = ?',
        whereArgs: [map['id']],
      );

      final attachments = attachmentMaps
          .map((attachmentMap) => MediaAttachment.fromMap(attachmentMap))
          .toList();

      final message = PersistentChatMessage.fromMap(map).copyWith(
        attachments: attachments,
      );

      messages.add(message);
    }

    return messages;
  }

  Future<void> deleteMessage(String messageId) async {
    final db = await database;
    await db.delete(
      'messages',
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  // Search operations
  Future<List<PersistentChatMessage>> searchMessages(
    String query, {
    String? conversationId,
    int? limit,
  }) async {
    final db = await database;

    String whereClause = 'content LIKE ?';
    List<dynamic> whereArgs = ['%$query%'];

    if (conversationId != null) {
      whereClause += ' AND conversation_id = ?';
      whereArgs.add(conversationId);
    }

    final List<Map<String, dynamic>> maps = await db.query(
      'messages',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC',
      limit: limit,
    );

    return List.generate(maps.length, (i) => PersistentChatMessage.fromMap(maps[i]));
  }

  // Utility operations
  Future<int> getConversationMessageCount(String conversationId) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM messages WHERE conversation_id = ?',
      [conversationId],
    );
    return result.first['count'] as int;
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('media_attachments');
      await txn.delete('messages');
      await txn.delete('conversations');
    });
  }

  Future<void> close() async {
    final db = await database;
    await db.close();
  }
}