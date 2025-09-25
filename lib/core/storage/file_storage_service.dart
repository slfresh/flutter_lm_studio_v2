import 'dart:io';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:mime/mime.dart';
import 'package:image/image.dart' as img;
import 'package:video_thumbnail/video_thumbnail.dart';
import '../models/media_attachment.dart';
import '../models/persistent_chat_message.dart';

class FileStorageService {
  static FileStorageService? _instance;
  static const String _mediaDirectoryName = 'chat_media';
  static const String _thumbnailDirectoryName = 'thumbnails';
  static const int _maxThumbnailSize = 200;

  FileStorageService._internal();

  factory FileStorageService() {
    _instance ??= FileStorageService._internal();
    return _instance!;
  }

  Future<Directory> get _mediaDirectory async {
    final appDir = await getApplicationDocumentsDirectory();
    final mediaDir = Directory(path.join(appDir.path, _mediaDirectoryName));
    if (!await mediaDir.exists()) {
      await mediaDir.create(recursive: true);
    }
    return mediaDir;
  }

  Future<Directory> get _thumbnailDirectory async {
    final appDir = await getApplicationDocumentsDirectory();
    final thumbDir = Directory(path.join(appDir.path, _thumbnailDirectoryName));
    if (!await thumbDir.exists()) {
      await thumbDir.create(recursive: true);
    }
    return thumbDir;
  }

  Future<Directory> _getConversationDirectory(String conversationId) async {
    final mediaDir = await _mediaDirectory;
    final convDir = Directory(path.join(mediaDir.path, conversationId));
    if (!await convDir.exists()) {
      await convDir.create(recursive: true);
    }
    return convDir;
  }

  MessageMediaType _getMediaTypeFromMime(String mimeType) {
    if (mimeType.startsWith('image/')) return MessageMediaType.image;
    if (mimeType.startsWith('video/')) return MessageMediaType.video;
    if (mimeType.startsWith('audio/')) return MessageMediaType.audio;
    return MessageMediaType.document;
  }

  Future<MediaAttachment> saveMediaFile({
    required String conversationId,
    required File sourceFile,
    String? customFileName,
  }) async {
    final uuid = const Uuid();
    final fileId = uuid.v4();

    // Get file info
    final fileName = customFileName ?? path.basename(sourceFile.path);
    final fileSize = await sourceFile.length();
    final mimeType = lookupMimeType(sourceFile.path) ?? 'application/octet-stream';
    final mediaType = _getMediaTypeFromMime(mimeType);

    // Create conversation directory
    final convDir = await _getConversationDirectory(conversationId);

    // Generate unique file name with extension
    final extension = path.extension(fileName);
    final uniqueFileName = '$fileId$extension';
    final targetPath = path.join(convDir.path, uniqueFileName);

    // Copy file to destination
    await sourceFile.copy(targetPath);

    // Generate thumbnail if needed
    String? thumbnailPath;
    if (mediaType == MessageMediaType.image || mediaType == MessageMediaType.video) {
      thumbnailPath = await _generateThumbnail(targetPath, fileId, mediaType);
    }

    // Get duration for video/audio files
    int? duration;
    if (mediaType == MessageMediaType.video) {
      // For video files, we could use video_player or similar to get duration
      // For now, we'll leave it null and implement later if needed
    }

    return MediaAttachment(
      id: fileId,
      fileName: fileName,
      filePath: targetPath,
      thumbnailPath: thumbnailPath,
      fileSize: fileSize,
      mimeType: mimeType,
      type: mediaType,
      duration: duration,
    );
  }

  Future<String?> _generateThumbnail(
    String filePath,
    String fileId,
    MessageMediaType mediaType,
  ) async {
    try {
      final thumbDir = await _thumbnailDirectory;
      final thumbnailPath = path.join(thumbDir.path, '$fileId.jpg');

      if (mediaType == MessageMediaType.image) {
        return await _generateImageThumbnail(filePath, thumbnailPath);
      } else if (mediaType == MessageMediaType.video) {
        return await _generateVideoThumbnail(filePath, thumbnailPath);
      }
    } catch (e) {
      // Log error but don't fail the entire operation
      print('Failed to generate thumbnail: $e');
    }

    return null;
  }

  Future<String?> _generateImageThumbnail(String imagePath, String thumbnailPath) async {
    try {
      final imageFile = File(imagePath);
      final imageBytes = await imageFile.readAsBytes();

      // Decode image
      final image = img.decodeImage(imageBytes);
      if (image == null) return null;

      // Calculate thumbnail size maintaining aspect ratio
      final aspectRatio = image.width / image.height;
      int thumbnailWidth, thumbnailHeight;

      if (aspectRatio > 1) {
        thumbnailWidth = _maxThumbnailSize;
        thumbnailHeight = (_maxThumbnailSize / aspectRatio).round();
      } else {
        thumbnailHeight = _maxThumbnailSize;
        thumbnailWidth = (_maxThumbnailSize * aspectRatio).round();
      }

      // Resize image
      final thumbnail = img.copyResize(
        image,
        width: thumbnailWidth,
        height: thumbnailHeight,
        interpolation: img.Interpolation.linear,
      );

      // Save thumbnail as JPEG
      final thumbnailBytes = img.encodeJpg(thumbnail, quality: 85);
      await File(thumbnailPath).writeAsBytes(thumbnailBytes);

      return thumbnailPath;
    } catch (e) {
      print('Error generating image thumbnail: $e');
      return null;
    }
  }

  Future<String?> _generateVideoThumbnail(String videoPath, String thumbnailPath) async {
    try {
      final thumbnailBytes = await VideoThumbnail.thumbnailData(
        video: videoPath,
        imageFormat: ImageFormat.JPEG,
        maxWidth: _maxThumbnailSize,
        quality: 85,
      );

      if (thumbnailBytes != null) {
        await File(thumbnailPath).writeAsBytes(thumbnailBytes);
        return thumbnailPath;
      }
    } catch (e) {
      print('Error generating video thumbnail: $e');
    }

    return null;
  }

  Future<void> deleteMediaFile(MediaAttachment attachment) async {
    try {
      // Delete main file
      final mainFile = File(attachment.filePath);
      if (await mainFile.exists()) {
        await mainFile.delete();
      }

      // Delete thumbnail if exists
      if (attachment.thumbnailPath != null) {
        final thumbnailFile = File(attachment.thumbnailPath!);
        if (await thumbnailFile.exists()) {
          await thumbnailFile.delete();
        }
      }
    } catch (e) {
      print('Error deleting media file: $e');
    }
  }

  Future<void> deleteConversationMedia(String conversationId) async {
    try {
      final convDir = await _getConversationDirectory(conversationId);
      if (await convDir.exists()) {
        await convDir.delete(recursive: true);
      }
    } catch (e) {
      print('Error deleting conversation media: $e');
    }
  }

  Future<File?> getMediaFile(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        return file;
      }
    } catch (e) {
      print('Error getting media file: $e');
    }

    return null;
  }

  Future<File?> getThumbnailFile(String? thumbnailPath) async {
    if (thumbnailPath == null) return null;

    try {
      final file = File(thumbnailPath);
      if (await file.exists()) {
        return file;
      }
    } catch (e) {
      print('Error getting thumbnail file: $e');
    }

    return null;
  }

  Future<int> getStorageSize() async {
    int totalSize = 0;

    try {
      final mediaDir = await _mediaDirectory;
      final thumbnailDir = await _thumbnailDirectory;

      totalSize += await _getDirectorySize(mediaDir);
      totalSize += await _getDirectorySize(thumbnailDir);
    } catch (e) {
      print('Error calculating storage size: $e');
    }

    return totalSize;
  }

  Future<int> _getDirectorySize(Directory dir) async {
    int size = 0;

    try {
      if (await dir.exists()) {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            size += await entity.length();
          }
        }
      }
    } catch (e) {
      print('Error calculating directory size: $e');
    }

    return size;
  }

  Future<void> clearAllStorage() async {
    try {
      final mediaDir = await _mediaDirectory;
      final thumbnailDir = await _thumbnailDirectory;

      if (await mediaDir.exists()) {
        await mediaDir.delete(recursive: true);
      }

      if (await thumbnailDir.exists()) {
        await thumbnailDir.delete(recursive: true);
      }
    } catch (e) {
      print('Error clearing all storage: $e');
    }
  }
}