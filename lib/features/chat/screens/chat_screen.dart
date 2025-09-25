import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/message_input.dart';
import '../widgets/connection_status.dart';
import '../widgets/message_bubble.dart';
import '../../settings/screens/settings_screen.dart';
import 'conversation_list_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showScrollToBottom = false;
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ChatProvider>().initialize();
    });
    _scrollController.addListener(() {
      final position = _scrollController.position;
      final isAtBottom = position.pixels >= (position.maxScrollExtent - 24);
      final shouldShow = !isAtBottom;
      if (shouldShow != _showScrollToBottom) {
        setState(() {
          _showScrollToBottom = shouldShow;
        });
      }
      _autoScroll = isAtBottom;
    });
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _createNewChat(BuildContext context) async {
    final provider = context.read<ChatProvider>();
    await provider.createNewConversation();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('LM Studio Chat'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.history),
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => const ConversationListScreen(),
            ),
          ),
          tooltip: 'Chat History',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _createNewChat(context),
            tooltip: 'New Chat',
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const SettingsScreen(),
              ),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(32),
          child: ConnectionStatusBar(),
        ),
      ),
      body: Consumer<ChatProvider>(
        builder: (context, provider, _) {
          // Auto-scroll while streaming if user is near the bottom
          if (provider.isLoading && _autoScroll) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
          }
          return Column(
            children: [
              if (provider.error != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Text(
                    provider.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              Expanded(
                child: provider.messages.isEmpty
                    ? _buildEmptyState()
                    : ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: provider.messages.length +
                            (provider.isLoading ? 1 : 0),
                        physics: const ClampingScrollPhysics(),
                        itemBuilder: (context, index) {
                          if (index == provider.messages.length &&
                              provider.isLoading) {
                            return const LoadingMessageBubble();
                          }

                          final message = provider.messages[index];
                          return MessageBubble(
                            key: ValueKey(message.id),
                            message: message,
                            onRetry: message.role == 'assistant' &&
                                    index == provider.messages.length - 1
                                ? () => provider.retryLastMessage()
                                : null,
                            onRemoveIfCancelled: message.role == 'assistant' && message.isCancelled
                                ? () => provider.removeLastAssistantIfCancelled()
                                : null,
                          );
                        },
                        separatorBuilder: (context, index) => const SizedBox(height: 4),
                      ),
              ),
              MessageInput(
                attachments: provider.pendingMediaFiles,
                onAttachmentsChanged: provider.setPendingMediaFiles,
                onSend: (text, files) {
                  provider.setPendingMediaFiles(files);
                  provider.sendMessage(text, mediaFiles: files);
                  _scrollToBottom();
                },
                onCancel: provider.isLoading ? provider.cancelStreaming : null,
                isEnabled: provider.isConnected && !provider.isLoading,
              ),
            ],
          );
        },
      ),
      floatingActionButton: _showScrollToBottom
          ? FloatingActionButton.small(
              onPressed: _scrollToBottom,
              child: const Icon(Icons.arrow_downward),
            )
          : null,
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 80,
            color: Theme.of(context).colorScheme.secondary.withOpacity(0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'Start a conversation',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Type a message below to begin',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }
}