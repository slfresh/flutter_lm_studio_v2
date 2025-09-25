import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:io';
import '../../../core/network/lm_studio_client.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/media_attachment.dart';
import '../../../core/models/result.dart';
import '../../../config/your_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/repositories/chat_history_repository.dart';
import '../../../core/models/conversation.dart';
import '../../../core/models/persistent_chat_message.dart';

class ChatProvider extends ChangeNotifier {
  LMStudioClient? _client;
  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  bool _isConnected = false;
  String? _error;
  String? _selectedModel = MyDeviceConfig.DEFAULT_MODEL;
  List<String> _availableModels = [];
  StreamSubscription<String>? _activeStream;
  bool _autoRemoveCancelled = false;
  Timer? _updateTimer;

  // Persistent storage
  final ChatHistoryRepository _historyRepository = ChatHistoryRepository();
  Conversation? _currentConversation;
  List<Conversation> _conversations = [];
  List<File> _pendingMediaFiles = [];

  // Getters used by UI
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;
  bool get isConnected => _isConnected;
  String? get error => _error;
  String? get selectedModel => _selectedModel;
  List<String> get availableModels => List.unmodifiable(_availableModels);

  // Persistent storage getters
  Conversation? get currentConversation => _currentConversation;
  List<Conversation> get conversations => List.unmodifiable(_conversations);
  List<File> get pendingMediaFiles => List.unmodifiable(_pendingMediaFiles);

  Future<void> initialize() async {
    try {
      _error = null;
      _client = await LMStudioClient.createForYourSetup();

      // Load preferences used by the provider (e.g., auto-remove cancelled)
      try {
        final prefs = await SharedPreferences.getInstance();
        _autoRemoveCancelled = prefs.getBool('auto_remove_cancelled') ?? false;
        final savedModel = prefs.getString('selected_model');
        if (savedModel != null) {
          _selectedModel = savedModel;
        }
      } catch (_) {}

      // Load conversations from persistent storage
      await loadConversations();

      await testConnection();
      if (_isConnected) {
        await fetchModels();
        if (_selectedModel != null && !_availableModels.contains(_selectedModel)) {
          if (_availableModels.contains(MyDeviceConfig.DEFAULT_MODEL)) {
            _selectedModel = MyDeviceConfig.DEFAULT_MODEL;
          } else if (_availableModels.isNotEmpty) {
            _selectedModel = _availableModels.first;
          } else {
            _selectedModel = null;
          }
        }
      }
    } catch (e) {
      _error = 'Failed to connect: $e';
      _isConnected = false;
      notifyListeners();
    }
  }

  Future<void> fetchModels() async {
    if (_client == null) return;
    final Result<List<String>, Exception> result = await _client!.getModels();
    result.fold((models) {
      _availableModels = models;
    }, (err) {
      _error = err.toString();
    });
    notifyListeners();
  }

  Future<void> testConnection() async {
    if (_client == null) return;
    final Result<bool, Exception> result = await _client!.testConnection();
    _isConnected = result.valueOrNull ?? false;
    _error = result.errorOrNull?.toString();
    notifyListeners();
  }

  Future<void> sendMessage(String content, {List<File> mediaFiles = const []}) async {
    await sendNonStreamingMessage(content, mediaFiles: mediaFiles);
  }

  Future<void> sendNonStreamingMessage(String content, {List<File> mediaFiles = const []}) async {
    if (_client == null || !_isConnected || _selectedModel == null) return;

    await _ensureCurrentConversation();

    final userMessage = ChatMessage.user(
      content,
      attachments: [],
    );
    _messages.add(userMessage);

    final savedMessage = await _saveMessage(userMessage, mediaFiles: mediaFiles);

    if (savedMessage != null) {
      _messages[_messages.length - 1] = _messages.last.copyWith(
        attachments: savedMessage.attachments,
      );
    }

    _pendingMediaFiles.clear();

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final start = DateTime.now();
      final result = await _client!.sendChatCompletion(
        model: _selectedModel!,
        messages: _messages,
        temperature: 0.7,
        maxTokens: 1000,
        stream: false,
      );

      result.fold((response) {
        final elapsed = DateTime.now().difference(start).inMilliseconds;
        final tokenCount = response.completionTokens > 0
            ? response.completionTokens
            : response.content.length;
        final tps = elapsed > 0 ? (tokenCount * 1000) / elapsed : null;

        final assistantMessage = ChatMessage.assistant(response.content).copyWith(
          elapsedMs: elapsed,
          tokenCount: tokenCount,
          tokensPerSecond: tps,
        );

        final savedAssistant = assistantMessage;
        _messages.add(savedAssistant);
        _saveMessage(savedAssistant);
      }, (error) {
        _error = error.toString();
      });
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> streamMessage(String content, {List<File> mediaFiles = const []}) async {
    if (_client == null || !_isConnected || _selectedModel == null) return;

    await _ensureCurrentConversation();

    final userMessage = ChatMessage.user(
      content,
      attachments: [],
    );
    _messages.add(userMessage);

    final savedMessage = await _saveMessage(userMessage, mediaFiles: mediaFiles);
    if (savedMessage != null) {
      _messages[_messages.length - 1] = _messages.last.copyWith(
        attachments: savedMessage.attachments,
      );
    }

    _pendingMediaFiles.clear();

    _isLoading = true;
    _error = null;
    notifyListeners();

    final start = DateTime.now();
    int tokenCount = 0;
    String assistantResponse = '';
    final assistantMessage = ChatMessage.assistant('');
    _messages.add(assistantMessage);

    _activeStream = _client!
        .streamChatCompletion(
          model: _selectedModel!,
          messages: _messages.sublist(0, _messages.length - 1),
          temperature: 0.7,
          maxTokens: 1000,
        )
        .listen((chunk) {
      assistantResponse += chunk;
      // Approximate token count using a simple heuristic (~4 chars/token)
      tokenCount = (assistantResponse.length / 4).ceil();
      _messages[_messages.length - 1] = _messages.last.copyWith(
        content: assistantResponse,
        tokenCount: tokenCount,
      );
      
      // Throttle UI updates to prevent excessive rebuilds
      _updateTimer?.cancel();
      _updateTimer = Timer(const Duration(milliseconds: 500), () {
        notifyListeners();
      });
    }, onError: (err) {
      _error = err.toString();
      _isLoading = false;
      notifyListeners();
    }, onDone: () async {
      _isLoading = false;
      _updateTimer?.cancel();
      final elapsed = DateTime.now().difference(start).inMilliseconds;
      final tps = elapsed > 0 ? (tokenCount * 1000) / elapsed : null;
      final finalAssistantMessage = _messages.last.copyWith(
        content: assistantResponse,
        elapsedMs: elapsed,
        tokenCount: tokenCount,
        tokensPerSecond: tps,
      );
      _messages[_messages.length - 1] = finalAssistantMessage;

      await _saveMessage(finalAssistantMessage);

      notifyListeners();
      _activeStream = null;
    }, cancelOnError: true);
  }

  void cancelStreaming() {
    _client?.cancelCurrentRequest();
    _activeStream?.cancel();
    _updateTimer?.cancel();
    _activeStream = null;
    _isLoading = false;
    // Mark the last assistant message as cancelled or remove based on settings
    if (_messages.isNotEmpty && _messages.last.role == 'assistant') {
      if (_autoRemoveCancelled) {
        _messages.removeLast();
      } else {
        _messages[_messages.length - 1] = _messages.last.copyWith(isCancelled: true);
      }
    }
    notifyListeners();
  }

  void retryLastMessage() {
    if (_messages.length >= 2) {
      _messages.removeLast();
      final lastUserMessage = _messages.last.content;
      _messages.removeLast();
      sendMessage(lastUserMessage);
    }
  }

  void removeLastAssistantIfCancelled() {
    if (_messages.isNotEmpty && _messages.last.role == 'assistant' && _messages.last.isCancelled) {
      _messages.removeLast();
      notifyListeners();
    }
  }

  // No BuildContext usage here to avoid widget dependency; settings are loaded from SharedPreferences.

  void clearMessages() {
    _messages.clear();
    notifyListeners();
  }

  Future<void> selectModel(String model) async {
    _selectedModel = model;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_model', model);
    } catch (_) {}
  }

  // Persistent storage methods
  Future<void> loadConversations() async {
    try {
      _conversations = await _historyRepository.getConversations(limit: 50);
      notifyListeners();
    } catch (e) {
      print('Error loading conversations: $e');
    }
  }

  Future<void> createNewConversation({String? title}) async {
    try {
      final conversation = await _historyRepository.createConversation(
        title: title,
        modelUsed: _selectedModel,
      );
      _currentConversation = conversation;
      _conversations.insert(0, conversation);
      _messages.clear();
      notifyListeners();
    } catch (e) {
      _error = 'Failed to create conversation: $e';
      notifyListeners();
    }
  }

  Future<void> loadConversation(String conversationId) async {
    try {
      final conversation = await _historyRepository.getConversation(conversationId);
      if (conversation == null) return;

      _currentConversation = conversation;
      final chatMessages = await _historyRepository.getMessagesAsChatMessages(conversationId);
      _messages.clear();
      _messages.addAll(chatMessages);
      notifyListeners();
    } catch (e) {
      _error = 'Failed to load conversation: $e';
      notifyListeners();
    }
  }

  Future<void> deleteConversation(String conversationId) async {
    try {
      await _historyRepository.deleteConversation(conversationId);
      _conversations.removeWhere((conv) => conv.id == conversationId);

      if (_currentConversation?.id == conversationId) {
        _currentConversation = null;
        _messages.clear();
      }

      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete conversation: $e';
      notifyListeners();
    }
  }

  Future<void> updateConversationTitle(String conversationId, String title) async {
    try {
      await _historyRepository.updateConversationTitle(conversationId, title);

      // Update local conversation list
      final index = _conversations.indexWhere((conv) => conv.id == conversationId);
      if (index >= 0) {
        _conversations[index] = _conversations[index].copyWith(title: title);
      }

      // Update current conversation if it matches
      if (_currentConversation?.id == conversationId) {
        _currentConversation = _currentConversation!.copyWith(title: title);
      }

      notifyListeners();
    } catch (e) {
      _error = 'Failed to update conversation title: $e';
      notifyListeners();
    }
  }

  void addMediaFile(File file) {
    _pendingMediaFiles.add(file);
    notifyListeners();
  }

  void setPendingMediaFiles(List<File> files) {
    _pendingMediaFiles
      ..clear()
      ..addAll(files);
    notifyListeners();
  }

  void removeMediaFile(File file) {
    _pendingMediaFiles.remove(file);
    notifyListeners();
  }

  void clearMediaFiles() {
    _pendingMediaFiles.clear();
    notifyListeners();
  }

  Future<void> _ensureCurrentConversation() async {
    if (_currentConversation == null) {
      await createNewConversation();
    }
  }

  Future<PersistentChatMessage?> _saveMessage(ChatMessage message, {List<File>? mediaFiles}) async {
    if (_currentConversation == null) return null;

    try {
      final savedMessage = await _historyRepository.saveMessage(
        conversationId: _currentConversation!.id,
        chatMessage: message,
        modelUsed: _selectedModel,
        tokenCount: message.tokenCount,
        mediaFiles: mediaFiles ?? <File>[],
      );

      if (message.role == 'user' && savedMessage.attachments.isNotEmpty) {
        final lastIndex = _messages.lastIndexWhere((m) => m.id == message.id);
        if (lastIndex != -1) {
          _messages[lastIndex] = _messages[lastIndex].copyWith(
            attachments: savedMessage.attachments,
          );
        }
      }

      if (message.role == 'user' && mediaFiles?.isNotEmpty == true) {
        _pendingMediaFiles.clear();
      }

      if (message.role == 'user' && _currentConversation!.title == 'New Conversation') {
        await _historyRepository.generateConversationTitle(_currentConversation!.id);
        await loadConversations();
      }

      return savedMessage;
    } catch (e) {
      print('Error saving message: $e');
      return null;
    }
  }

  @override
  void dispose() {
    _activeStream?.cancel();
    _updateTimer?.cancel();
    _client?.dispose();
    super.dispose();
  }
}