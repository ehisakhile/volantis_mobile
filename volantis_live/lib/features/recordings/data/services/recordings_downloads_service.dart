import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../services/encryption_service.dart';
import '../models/recording_download.dart';

/// Service for managing recording downloads with client-side encryption
class RecordingsDownloadsService {
  static RecordingsDownloadsService? _instance;
  Database? _database;
  final Dio _dio;
  final EncryptionService _encryptionService;
  late final String _downloadsDir;

  static const String _dbName = 'volantis_recordings_downloads.db';
  static const String _tableName = 'recording_downloads';
  static const String _wifiOnlyKey = 'download_over_wifi_only';
  static const String _queueKey = 'download_queue';

  RecordingsDownloadsService._(this._dio, this._encryptionService);

  static RecordingsDownloadsService get instance {
    _instance ??= throw Exception(
      'RecordingsDownloadsService not initialized. Call init() first.',
    );
    return _instance!;
  }

  /// Initialize the service with dependencies
  static Future<RecordingsDownloadsService> init(Dio dio) async {
    final encryptionService = EncryptionService.instance;
    await encryptionService.init();

    _instance = RecordingsDownloadsService._(dio, encryptionService);
    await _instance!._initDatabase();
    await _instance!._removeBroken();
    return _instance!;
  }

  /// Initialize database
  Future<void> _initDatabase() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = path.join(dir.path, _dbName);

    _database = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            recording_id INTEGER NOT NULL UNIQUE,
            title TEXT NOT NULL,
            description TEXT,
            thumbnail_url TEXT,
            local_path TEXT NOT NULL,
            file_size_bytes INTEGER NOT NULL,
            downloaded_at INTEGER NOT NULL,
            expires_at INTEGER,
            last_position INTEGER DEFAULT 0,
            status INTEGER DEFAULT 4,
            download_progress REAL DEFAULT 0.0,
            company_name TEXT,
            company_slug TEXT,
            duration_seconds INTEGER,
            file_type TEXT DEFAULT 'audio'
          )
        ''');

        // Create index for faster lookups
        await db.execute(
          'CREATE INDEX idx_recording_id ON $_tableName (recording_id)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE $_tableName ADD COLUMN file_type TEXT DEFAULT 'audio'",
          );
        }
      },
    );
  }

  /// Get database
  Database get db {
    if (_database == null) {
      throw Exception('RecordingsDownloadsService not initialized');
    }
    return _database!;
  }

  /// iOS moves the app's folder on every update, so the folder of a saved path
  /// can't be trusted, only the file name.
  RecordingDownload _fromRow(Map<String, dynamic> row) {
    final download = RecordingDownload.fromJson(row);
    return download.copyWith(
      localPath: path.join(_downloadsDir, path.basename(download.localPath)),
    );
  }

  /// Clears what an interrupted download left behind. It would show as
  /// downloading for ever and could not be started again.
  Future<void> _removeBroken() async {
    final dir = await getApplicationDocumentsDirectory();
    _downloadsDir = path.join(dir.path, 'recordings_downloads');
    final folder = Directory(_downloadsDir);
    await folder.create(recursive: true);

    final kept = <String>{};
    for (final download in await getAllDownloads()) {
      if (download.status == DownloadStatus.downloaded &&
          File(download.localPath).existsSync()) {
        kept.add(path.basename(download.localPath));
      } else {
        await deleteDownload(download.recordingId);
      }
    }
    await for (final file in folder.list()) {
      if (file is File && !kept.contains(path.basename(file.path))) {
        await file.delete();
      }
    }
  }

  /// Download and store a recording. Leaves nothing behind when it fails or is
  /// cancelled.
  Future<RecordingDownload> startDownload({
    required int recordingId,
    required String title,
    String? description,
    String? thumbnailUrl,
    required String downloadUrl,
    int? fileSizeBytes,
    String? companyName,
    String? companySlug,
    int? durationSeconds,
    String? fileType,
    Function(double)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (await isRecordingDownloaded(recordingId)) {
      return (await getDownload(recordingId))!;
    }
    await deleteDownload(recordingId);

    final fileName =
        'recording_${recordingId}_${DateTime.now().millisecondsSinceEpoch}.enc';
    final localPath = path.join(_downloadsDir, fileName);
    final tempPath = path.join(_downloadsDir, 'temp_$fileName');

    try {
      await _insertDownload(
        recordingId: recordingId,
        title: title,
        description: description,
        thumbnailUrl: thumbnailUrl,
        localPath: localPath,
        fileSizeBytes: fileSizeBytes ?? 0,
        status: DownloadStatus.downloading,
        companyName: companyName,
        companySlug: companySlug,
        durationSeconds: durationSeconds,
        fileType: fileType,
      );

      await _dio.download(
        downloadUrl,
        tempPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) onProgress?.call(received / total);
        },
      );
      await _encryptionService.encryptFile(tempPath, localPath);
      if (cancelToken?.isCancelled ?? false) throw cancelToken!.cancelError!;

      await _updateDownloadStatus(
        recordingId,
        DownloadStatus.downloaded,
        fileSizeBytes: await File(localPath).length(),
      );
      return (await getDownload(recordingId))!;
    } catch (_) {
      await deleteDownload(recordingId);
      rethrow;
    } finally {
      final temp = File(tempPath);
      if (await temp.exists()) await temp.delete();
    }
  }

  /// Insert a new download record
  Future<int> _insertDownload({
    required int recordingId,
    required String title,
    String? description,
    String? thumbnailUrl,
    required String localPath,
    required int fileSizeBytes,
    required DownloadStatus status,
    String? companyName,
    String? companySlug,
    int? durationSeconds,
    String? fileType,
  }) async {
    return db.insert(_tableName, {
      'recording_id': recordingId,
      'title': title,
      'description': description,
      'thumbnail_url': thumbnailUrl,
      'local_path': localPath,
      'file_size_bytes': fileSizeBytes,
      'downloaded_at': DateTime.now().millisecondsSinceEpoch,
      'status': status.index,
      'download_progress': 0.0,
      'company_name': companyName,
      'company_slug': companySlug,
      'duration_seconds': durationSeconds,
      'file_type': fileType ?? 'audio',
    });
  }

  /// Update download status
  Future<void> _updateDownloadStatus(
    int recordingId,
    DownloadStatus status, {
    String? localPath,
    int? fileSizeBytes,
  }) async {
    final updateData = <String, dynamic>{'status': status.index};

    if (localPath != null) {
      updateData['local_path'] = localPath;
    }

    if (fileSizeBytes != null) {
      updateData['file_size_bytes'] = fileSizeBytes;
    }

    await db.update(
      _tableName,
      updateData,
      where: 'recording_id = ?',
      whereArgs: [recordingId],
    );
  }

  /// Get a single download by recording ID
  Future<RecordingDownload?> getDownload(int recordingId) async {
    final results = await db.query(
      _tableName,
      where: 'recording_id = ?',
      whereArgs: [recordingId],
    );

    if (results.isEmpty) return null;
    return _fromRow(results.first);
  }

  /// Get all downloads
  Future<List<RecordingDownload>> getAllDownloads({
    DownloadStatus? status,
  }) async {
    List<Map<String, dynamic>> results;

    if (status != null) {
      results = await db.query(
        _tableName,
        where: 'status = ?',
        whereArgs: [status.index],
        orderBy: 'downloaded_at DESC',
      );
    } else {
      results = await db.query(_tableName, orderBy: 'downloaded_at DESC');
    }

    return results.map(_fromRow).toList();
  }

  /// Get downloaded recordings only
  Future<List<RecordingDownload>> getDownloadedRecordings() async {
    return getAllDownloads(status: DownloadStatus.downloaded);
  }

  /// Check if recording is downloaded
  Future<bool> isRecordingDownloaded(int recordingId) async {
    final download = await getDownload(recordingId);
    if (download == null) return false;

    // Check if status is downloaded and file exists
    if (download.status != DownloadStatus.downloaded) return false;

    final file = File(download.localPath);
    return file.existsSync();
  }

  /// Get download status for a recording
  Future<DownloadStatus> getDownloadStatus(int recordingId) async {
    final download = await getDownload(recordingId);
    return download?.status ?? DownloadStatus.notDownloaded;
  }

  /// Get decrypted file path for playback
  Future<String> getDecryptedFilePath(int recordingId) async {
    final download = await getDownload(recordingId);
    if (download == null) {
      throw Exception('Recording not downloaded');
    }

    if (download.status != DownloadStatus.downloaded) {
      throw Exception('Recording download not complete');
    }

    // Check if file exists
    final file = File(download.localPath);
    if (!file.existsSync()) {
      throw Exception('Downloaded file not found');
    }

    final temp = (await getTemporaryDirectory()).path;
    for (final ext in _playbackExtensions) {
      final ready = File(path.join(temp, 'playback_$recordingId$ext'));
      if (await ready.exists()) return ready.path;
    }

    final working = File(path.join(temp, 'playback_$recordingId.part'));
    await _encryptionService.decryptFile(download.localPath, working.path);
    final ext = await _extensionOf(working, video: download.isVideo);
    final ready = await working.rename(
      path.join(temp, 'playback_$recordingId$ext'),
    );
    return ready.path;
  }

  static const _playbackExtensions = [
    '.mp3',
    '.m4a',
    '.mp4',
    '.webm',
    '.ogg',
    '.wav',
  ];

  /// iOS refuses to play a file whose name doesn't match what is in it
  static Future<String> _extensionOf(File file, {required bool video}) async {
    final reader = await file.open();
    final head = await reader.read(8);
    await reader.close();
    final text = String.fromCharCodes(head);
    if (text.startsWith('OggS')) return '.ogg';
    if (text.startsWith('RIFF')) return '.wav';
    if (head.length > 3 && head[0] == 0x1A && head[1] == 0x45) return '.webm';
    if (video) return '.mp4';
    return text.length == 8 && text.substring(4) == 'ftyp' ? '.m4a' : '.mp3';
  }

  /// Update playback position
  Future<void> updatePosition(int recordingId, int positionSeconds) async {
    await db.update(
      _tableName,
      {'last_position': positionSeconds},
      where: 'recording_id = ?',
      whereArgs: [recordingId],
    );
  }

  /// Delete a download
  Future<void> deleteDownload(int recordingId) async {
    final temp = (await getTemporaryDirectory()).path;
    for (final ext in _playbackExtensions) {
      final copy = File(path.join(temp, 'playback_$recordingId$ext'));
      if (await copy.exists()) await copy.delete();
    }
    final download = await getDownload(recordingId);

    if (download != null) {
      // Delete the encrypted file
      final file = File(download.localPath);
      if (await file.exists()) {
        await file.delete();
      }
    }

    await db.delete(
      _tableName,
      where: 'recording_id = ?',
      whereArgs: [recordingId],
    );
  }

  /// Delete all downloads
  Future<void> deleteAllDownloads() async {
    for (final download in await getDownloadedRecordings()) {
      await deleteDownload(download.recordingId);
    }
  }

  /// Get total storage used by downloads
  Future<int> getTotalStorageUsed() async {
    final downloads = await getDownloadedRecordings();
    int total = 0;
    for (final download in downloads) {
      final file = File(download.localPath);
      if (await file.exists()) {
        total += await file.length();
      }
    }
    return total;
  }

  /// Get download count
  Future<int> getDownloadCount() async {
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $_tableName WHERE status = ?',
      [DownloadStatus.downloaded.index],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<bool> loadWifiOnly() async =>
      (await SharedPreferences.getInstance()).getBool(_wifiOnlyKey) ?? true;

  Future<void> saveWifiOnly(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_wifiOnlyKey, value);

  Future<String?> loadQueue() async =>
      (await SharedPreferences.getInstance()).getString(_queueKey);

  Future<void> saveQueue(String value) async =>
      (await SharedPreferences.getInstance()).setString(_queueKey, value);

  /// Dispose
  Future<void> dispose() async {
    await _database?.close();
    _instance = null;
  }
}
