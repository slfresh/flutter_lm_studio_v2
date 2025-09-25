import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class MessageInput extends StatefulWidget {
  final Function(String, List<File>) onSend;
  final bool isEnabled;
  final VoidCallback? onCancel;
  final List<File> attachments;
  final void Function(List<File>)? onAttachmentsChanged;
  
  const MessageInput({
    super.key,
    required this.onSend,
    required this.isEnabled,
    this.onCancel,
    this.attachments = const [],
    this.onAttachmentsChanged,
  });
  
  @override
  State<MessageInput> createState() => _MessageInputState();
}

class _MessageInputState extends State<MessageInput> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _canSend = false;
  late List<File> _selectedFiles;
  
  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _selectedFiles = List<File>.from(widget.attachments);
  }
  
  @override
  void didUpdateWidget(covariant MessageInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachments != widget.attachments) {
      _selectedFiles = List<File>.from(widget.attachments);
    }
  }
  
  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    final hasAttachments = _selectedFiles.isNotEmpty;
    final canSend = hasText || hasAttachments;
    if (canSend != _canSend) {
      setState(() {
        _canSend = canSend;
      });
    }
  }
  
  Future<void> _pickAttachments() async {
    if (!widget.isEnabled) return;
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: false,
    );

    if (result != null) {
      final files = result.paths.whereType<String>().map((path) => File(path)).toList();
      if (files.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(files);
        });
        widget.onAttachmentsChanged?.call(List<File>.from(_selectedFiles));
        _onTextChanged();
      }
    }
  }
  
  void _removeAttachment(File file) {
    setState(() {
      _selectedFiles.remove(file);
    });
    widget.onAttachmentsChanged?.call(List<File>.from(_selectedFiles));
    _onTextChanged();
  }
  
  void _handleSend() {
    if (!_canSend || !widget.isEnabled) return;
    final text = _controller.text.trim();

    if (text.isNotEmpty || _selectedFiles.isNotEmpty) {
      widget.onSend(text, List<File>.from(_selectedFiles));
      _controller.clear();
      _selectedFiles.clear();
      widget.onAttachmentsChanged?.call(List<File>.from(_selectedFiles));
      _focusNode.requestFocus();
      _onTextChanged();
    }
  }
  
  Widget _buildAttachmentPreview() {
    if (_selectedFiles.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _selectedFiles.map((file) {
          final fileName = file.path.split(Platform.pathSeparator).last;
          return Chip(
            label: SizedBox(
              width: 120,
              child: Text(
                fileName,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            onDeleted: () => _removeAttachment(file),
            avatar: Icon(
              _iconForFile(fileName),
              size: 16,
            ),
          );
        }).toList(),
      ),
    );
  }

  IconData _iconForFile(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.gif')) {
      return Icons.image;
    }
    if (lower.endsWith('.mp4') || lower.endsWith('.mov') || lower.endsWith('.avi') || lower.endsWith('.mkv')) {
      return Icons.movie;
    }
    if (lower.endsWith('.mp3') || lower.endsWith('.wav') || lower.endsWith('.m4a')) {
      return Icons.audiotrack;
    }
    if (lower.endsWith('.pdf')) {
      return Icons.picture_as_pdf;
    }
    return Icons.insert_drive_file;
  }
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            offset: const Offset(0, -2),
            blurRadius: 4,
            color: theme.shadowColor.withOpacity(0.1),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildAttachmentPreview(),
              Row(
                children: [
                  IconButton(
                    onPressed: widget.isEnabled ? _pickAttachments : null,
                    icon: const Icon(Icons.attach_file),
                    tooltip: 'Attach files',
                  ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      enabled: widget.isEnabled,
                      maxLines: 5,
                      minLines: 1,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _handleSend(),
                      decoration: InputDecoration(
                        hintText: widget.isEnabled 
                            ? 'Type your message...' 
                            : 'Connecting...',
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHighest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.onCancel == null)
                    IconButton.filled(
                      onPressed: _canSend && widget.isEnabled ? _handleSend : null,
                      icon: const Icon(Icons.send),
                      style: IconButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(12),
                      ),
                    )
                  else
                    IconButton.filled(
                      onPressed: widget.onCancel,
                      icon: const Icon(Icons.stop),
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(12),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }
}