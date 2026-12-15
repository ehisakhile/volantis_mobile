import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../features/recordings/data/models/recording_download.dart';
import '../features/recordings/data/services/recordings_downloads_service.dart';
import '../features/recordings/data/models/recording_model.dart';
import 'connectivity_service.dart';

class DownloadTask {
  final Recording recording;
  final String downloadUrl;
  final String fileType;
  final String? companyName;
  int attempts = 0;

  DownloadTask({
    required this.recording,
    required this.downloadUrl,
    required this.fileType,
    this.companyName,
  });

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
    recording: Recording.fromJson(json['recording'] as Map<String, dynamic>),
    downloadUrl: json['url'] as String,
    fileType: json['type'] as String,
    companyName: json['company'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'recording': recording.toJson(),
    'url': downloadUrl,
    'type': fileType,
    'company': companyName,
  };

  int get id => recording.id;
}

/// Downloads recordings one at a time, and only on the networks the user
/// allows. A download that loses its network goes back to the front of the
/// queue and starts again when there is one. What is still to be downloaded is
/// remembered, so closing the app doesn't lose it.
class DownloadManager {
  static DownloadManager? _instance;
  static const _maxAttempts = 3;

  final RecordingsDownloadsService _downloadsService;
  final ConnectivityService _connectivityService;

  final List<DownloadTask> _queue = [];
  DownloadTask? _currentTask;
  CancelToken? _cancelToken;

  final _progressController = StreamController<DownloadProgress>.broadcast();
  final _statusController = StreamController<DownloadStatusUpdate>.broadcast();

  final ValueNotifier<bool> _wifiOnly = ValueNotifier(true);

  DownloadManager._(this._downloadsService, this._connectivityService) {
    _connectivityService.onConnectivityResultChanged.listen(
      (_) => _applyNetworkRule(),
    );
  }

  static DownloadManager get instance {
    _instance ??= throw Exception(
      'DownloadManager not initialized. Call init() first.',
    );
    return _instance!;
  }

  static Future<DownloadManager> init() async {
    final service = RecordingsDownloadsService.instance;
    final manager = DownloadManager._(service, ConnectivityService());
    manager._wifiOnly.value = await service.loadWifiOnly();
    try {
      final saved = jsonDecode(await service.loadQueue() ?? '[]') as List;
      manager._queue.addAll(
        saved.map((t) => DownloadTask.fromJson(t as Map<String, dynamic>)),
      );
    } catch (e) {
      debugPrint('Saved download queue not readable: $e');
    }
    unawaited(manager._startNext());
    return _instance = manager;
  }

  Stream<DownloadProgress> get downloadProgressStream =>
      _progressController.stream;

  Stream<DownloadStatusUpdate> get downloadStatusStream =>
      _statusController.stream;

  /// Running or waiting, in order
  List<DownloadTask> get pending => {?_currentTask, ..._queue}.toList();

  Future<void> _saveQueue() => _downloadsService.saveQueue(jsonEncode(pending));

  /// Whether mobile data may be used. Remembered between launches.
  ValueListenable<bool> get wifiOnly => _wifiOnly;

  Future<void> setWifiOnly(bool value) async {
    _wifiOnly.value = value;
    _applyNetworkRule();
    await _downloadsService.saveWifiOnly(value);
  }

  bool get networkAllowed => isNetworkAllowed(
    _connectivityService.currentConnectivityResults ?? const [],
    wifiOnly: _wifiOnly.value,
  );

  @visibleForTesting
  static bool isNetworkAllowed(
    List<ConnectivityResult> networks, {
    required bool wifiOnly,
  }) {
    if (networks.contains(ConnectivityResult.wifi) ||
        networks.contains(ConnectivityResult.ethernet)) {
      return true;
    }
    return !wifiOnly && networks.any((n) => n != ConnectivityResult.none);
  }

  void _applyNetworkRule() {
    if (networkAllowed) {
      _startNext();
      return;
    }
    final task = _currentTask;
    if (task == null || (_cancelToken?.isCancelled ?? true)) return;
    _queue.insert(0, task);
    _cancelToken!.cancel();
  }

  Future<void> queueDownload({
    required Recording recording,
    required String downloadUrl,
    String? companyName,
    String? fileType,
  }) async {
    final alreadyRunning =
        _currentTask?.id == recording.id &&
        !(_cancelToken?.isCancelled ?? false);
    if (alreadyRunning || _queue.any((t) => t.id == recording.id)) return;

    if (await _downloadsService.isRecordingDownloaded(recording.id)) {
      _emit(recording, DownloadStatus.downloaded);
      return;
    }

    _queue.add(
      DownloadTask(
        recording: recording,
        downloadUrl: downloadUrl,
        fileType: fileType ?? 'audio',
        companyName: companyName,
      ),
    );
    unawaited(_saveQueue());
    _emit(recording, DownloadStatus.queued);
    _startNext();
  }

  Future<void> _startNext() async {
    if (_currentTask != null || _queue.isEmpty || !networkAllowed) return;

    final task = _currentTask = _queue.removeAt(0);
    final token = _cancelToken = CancelToken();
    final recording = task.recording;
    var percent = -1;
    _emit(recording, DownloadStatus.downloading);

    try {
      await _downloadsService.startDownload(
        recordingId: recording.id,
        title: recording.displayTitle,
        description: recording.description,
        thumbnailUrl: recording.thumbnailUrl,
        downloadUrl: task.downloadUrl,
        fileSizeBytes: recording.fileSizeBytes,
        companyName: task.companyName,
        durationSeconds: recording.durationSeconds,
        fileType: task.fileType,
        cancelToken: token,
        onProgress: (progress) {
          final now = (progress * 100).floor();
          if (now == percent || token.isCancelled) return;
          percent = now;
          _progressController.add(
            DownloadProgress(recordingId: recording.id, progress: progress),
          );
        },
      );
      _emit(recording, DownloadStatus.downloaded);
    } catch (e) {
      if (token.isCancelled) {
        // Either waiting for a network again, or dropped by the user
        _emit(
          recording,
          _queue.contains(task)
              ? DownloadStatus.queued
              : DownloadStatus.notDownloaded,
        );
      } else if (_canRetry(e) && ++task.attempts < _maxAttempts) {
        // Typically the phone put the app to sleep halfway
        _queue.insert(0, task);
        _emit(recording, DownloadStatus.queued);
        await Future.delayed(const Duration(seconds: 2));
      } else {
        debugPrint('Download of ${recording.id} failed: $e');
        _emit(recording, DownloadStatus.failed, error: e.toString());
      }
    } finally {
      _currentTask = null;
      _cancelToken = null;
    }
    unawaited(_saveQueue());
    unawaited(_startNext());
  }

  static bool _canRetry(Object error) =>
      error is DioException && error.type != DioExceptionType.badResponse;

  void _emit(Recording recording, DownloadStatus status, {String? error}) {
    _statusController.add(
      DownloadStatusUpdate(
        recordingId: recording.id,
        status: status,
        title: recording.displayTitle,
        thumbnailUrl: recording.thumbnailUrl,
        error: error,
      ),
    );
  }

  void cancelDownload(int recordingId) {
    final waiting = _queue.where((t) => t.id == recordingId).firstOrNull;
    _queue.removeWhere((t) => t.id == recordingId);
    if (_currentTask?.id == recordingId) _cancelToken?.cancel();
    unawaited(_saveQueue());
    if (waiting != null) {
      _emit(waiting.recording, DownloadStatus.notDownloaded);
    }
  }

  Future<void> deleteDownload(int recordingId) async {
    await _downloadsService.deleteDownload(recordingId);
    _statusController.add(
      DownloadStatusUpdate(
        recordingId: recordingId,
        status: DownloadStatus.notDownloaded,
      ),
    );
  }

  Future<void> deleteAll() async {
    for (final d in await _downloadsService.getDownloadedRecordings()) {
      await deleteDownload(d.recordingId);
    }
  }
}

class DownloadProgress {
  final int recordingId;
  final double progress;

  DownloadProgress({required this.recordingId, required this.progress});
}

class DownloadStatusUpdate {
  final int recordingId;
  final DownloadStatus status;
  final String? title;
  final String? thumbnailUrl;
  final String? error;

  DownloadStatusUpdate({
    required this.recordingId,
    required this.status,
    this.title,
    this.thumbnailUrl,
    this.error,
  });
}
