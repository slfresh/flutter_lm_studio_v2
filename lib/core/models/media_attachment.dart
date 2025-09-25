import 'package:equatable/equatable.dart';

enum MessageMediaType {
  none,
  image,
  video,
  audio,
  document,
}

class MediaAttachment extends Equatable {
  final String id;
  final String fileName;
  final String filePath;
  final String? thumbnailPath;
  final int fileSize;
  final String mimeType;
  final MessageMediaType type;
  final int? duration;

  const MediaAttachment({
    required this.id,
    required this.fileName,
    required this.filePath,
    this.thumbnailPath,
    required this.fileSize,
    required this.mimeType,
    required this.type,
    this.duration,
  });

  factory MediaAttachment.fromMap(Map<String, dynamic> map) {
    return MediaAttachment(
      id: map['id'] as String,
      fileName: map['file_name'] as String,
      filePath: map['file_path'] as String,
      thumbnailPath: map['thumbnail_path'] as String?,
      fileSize: map['file_size'] as int,
      mimeType: map['mime_type'] as String,
      type: MessageMediaType.values[map['type'] as int],
      duration: map['duration'] as int?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'file_name': fileName,
      'file_path': filePath,
      'thumbnail_path': thumbnailPath,
      'file_size': fileSize,
      'mime_type': mimeType,
      'type': type.index,
      'duration': duration,
    };
  }

  @override
  List<Object?> get props => [
        id,
        fileName,
        filePath,
        thumbnailPath,
        fileSize,
        mimeType,
        type,
        duration,
      ];
}
