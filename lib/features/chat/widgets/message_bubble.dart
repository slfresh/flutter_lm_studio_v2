import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import '../../../core/models/chat_message.dart';
import '../../../core/models/media_attachment.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback? onRetry;
  final VoidCallback? onRemoveIfCancelled;

  const MessageBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.onRemoveIfCancelled,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            _buildAvatar(theme, Icons.smart_toy),
            const SizedBox(width: 8),
          ],
          _buildMessageContent(context, theme, isUser),
          if (isUser) ...[
            const SizedBox(width: 8),
            _buildAvatar(theme, Icons.person),
          ],
        ],
      ),
    );
  }

  Widget _buildAvatar(ThemeData theme, IconData icon) {
    return CircleAvatar(
      radius: 16,
      backgroundColor: theme.colorScheme.primaryContainer,
      child: Icon(
        icon,
        size: 16,
        color: theme.colorScheme.onPrimaryContainer,
      ),
    );
  }

  Widget _buildMessageContent(BuildContext context, ThemeData theme, bool isUser) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
        minWidth: 0,
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isUser
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.attachments.isNotEmpty) ...[
              _buildAttachments(context, theme, isUser),
              const SizedBox(height: 8),
            ],
            _buildMessageText(theme, isUser),
            const SizedBox(height: 8),
            _buildMessageFooter(theme, isUser),
            if (!isUser && (onRetry != null || onRemoveIfCancelled != null)) ...[
              const SizedBox(height: 8),
              _buildActionButtons(context, theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMessageText(ThemeData theme, bool isUser) {
    if (isUser) {
      return Text(
        message.content,
        style: TextStyle(
          color: theme.colorScheme.onPrimaryContainer,
          height: 1.4,
        ),
      );
    } else {
      return MarkdownWidget(
        data: message.content,
        selectable: true,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        config: MarkdownConfig(
          configs: [
            const PConfig(
              textStyle: TextStyle(height: 1.4),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildMessageFooter(ThemeData theme, bool isUser) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          _formatTime(message.timestamp),
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withOpacity(0.6),
          ),
        ),
        if (!isUser && (message.elapsedMs != null || message.isCancelled))
          _buildMetrics(theme),
      ],
    );
  }

  Widget _buildMetrics(ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (message.elapsedMs != null && message.tokenCount != null)
          Text(
            '${(message.elapsedMs! / 1000).toStringAsFixed(1)}s • ~${message.tokenCount} tok' +
                (message.tokensPerSecond != null 
                    ? ' • ${message.tokensPerSecond!.toStringAsFixed(1)} tok/s' 
                    : ''),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withOpacity(0.6),
            ),
          ),
        if (message.isCancelled) ...[
          const SizedBox(width: 8),
          Chip(
            label: const Text('Cancelled'),
            backgroundColor: theme.colorScheme.errorContainer,
            labelStyle: TextStyle(color: theme.colorScheme.onErrorContainer),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ],
    );
  }

  Widget _buildActionButtons(BuildContext context, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onRetry != null)
          IconButton(
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: onRetry,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
            tooltip: 'Retry',
          ),
        IconButton(
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: message.content));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Copied to clipboard'),
                duration: Duration(seconds: 2),
              ),
            );
          },
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: const EdgeInsets.all(4),
          tooltip: 'Copy',
        ),
        if (message.isCancelled && onRemoveIfCancelled != null)
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18),
            onPressed: onRemoveIfCancelled,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
            tooltip: 'Delete',
          ),
      ],
    );
  }

  Widget _buildAttachments(BuildContext context, ThemeData theme, bool isUser) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: message.attachments.map((attachment) {
        switch (attachment.type) {
          case MessageMediaType.image:
            return _buildImageAttachment(context, theme, attachment);
          case MessageMediaType.video:
            return _buildFileAttachment(context, theme, attachment, Icons.movie, isUser);
          case MessageMediaType.audio:
            return _buildFileAttachment(context, theme, attachment, Icons.audiotrack, isUser);
          case MessageMediaType.document:
          case MessageMediaType.none:
            return _buildFileAttachment(context, theme, attachment, Icons.insert_drive_file, isUser);
        }
      }).toList(),
    );
  }

  Widget _buildImageAttachment(BuildContext context, ThemeData theme, MediaAttachment attachment) {
    return GestureDetector(
      onTap: () => _openAttachment(context, attachment),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: attachment.thumbnailPath != null
              ? Image.file(
                  File(attachment.thumbnailPath!),
                  fit: BoxFit.cover,
                )
              : Container(
                  color: theme.colorScheme.surfaceVariant,
                  child: const Center(child: Icon(Icons.image, size: 32)),
                ),
        ),
      ),
    );
  }

  Widget _buildFileAttachment(BuildContext context, ThemeData theme, MediaAttachment attachment, IconData icon, bool isUser) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isUser
            ? theme.colorScheme.primaryContainer.withOpacity(0.8)
            : theme.colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          SizedBox(
            width: 160,
            child: Text(
              attachment.fileName,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(_formatFileSize(attachment.fileSize)),
          IconButton(
            icon: const Icon(Icons.open_in_new, size: 18),
            tooltip: 'Open attachment',
            onPressed: () => _openAttachment(context, attachment),
          ),
        ],
      ),
    );
  }

  Future<void> _openAttachment(BuildContext context, MediaAttachment attachment) async {
    final uri = Uri.file(attachment.filePath);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _formatFileSize(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB'];
    var size = bytes.toDouble();
    var unitIndex = 0;

    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex++;
    }

    return '${size.toStringAsFixed(1)} ${units[unitIndex]}';
  }
}

String _twoDigits(int n) => n.toString().padLeft(2, '0');

String _formatTime(DateTime ts) {
  final h = _twoDigits(ts.hour);
  final m = _twoDigits(ts.minute);
  return '$h:$m';
}

class LoadingMessageBubble extends StatelessWidget {
  const LoadingMessageBubble({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Icon(
              Icons.smart_toy,
              size: 16,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Shimmer.fromColors(
              baseColor: theme.colorScheme.surfaceContainerHighest,
              highlightColor: theme.colorScheme.surface,
              child: Container(
                height: 20,
                width: 100,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}