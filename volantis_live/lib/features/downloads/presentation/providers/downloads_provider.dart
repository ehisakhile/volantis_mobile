import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../../recordings/data/models/recording_download.dart';
import '../../../recordings/data/services/recordings_downloads_service.dart';
import '../../../../services/download_manager.dart';

class ActiveDownload {
  final int recordingId;
  final String title;
  final String? thumbnailUrl;
  double progress = 0;
  DownloadStatus status;

  ActiveDownload({
    required this.recordingId,
    required this.title,
    required this.status,
    this.thumbnailUrl,
  });
}

/// What is on the phone, what is on its way, and the Wi-Fi setting
class DownloadsProvider extends ChangeNotifier {
  final RecordingsDownloadsService _service;
  final DownloadManager _manager;
  late final List<StreamSubscription> _subscriptions;

  List<RecordingDownload> _downloads = [];
  final List<ActiveDownload> _active = [];
  int _storageUsed = 0;
  bool _loaded = false;

  DownloadsProvider(this._service, this._manager) {
    _subscriptions = [
      _manager.downloadProgressStream.listen(_onProgress),
      _manager.downloadStatusStream.listen(_onStatus),
    ];
    for (final task in _manager.pending) {
      _active.add(
        ActiveDownload(
          recordingId: task.id,
          title: task.recording.displayTitle,
          thumbnailUrl: task.recording.thumbnailUrl,
          status: DownloadStatus.queued,
        ),
      );
    }
    loadDownloads();
  }

  List<RecordingDownload> get downloads => _downloads;
  List<ActiveDownload> get activeDownloads => _active;
  int get totalStorageUsed => _storageUsed;
  bool get isLoading => !_loaded;

  bool get wifiOnly => _manager.wifiOnly.value;

  Future<void> setWifiOnly(bool value) {
    final saved = _manager.setWifiOnly(value);
    notifyListeners();
    return saved;
  }

  /// Why a queued download isn't moving, or null when it only waits its turn
  String? get waitingReason {
    if (_manager.networkAllowed) return null;
    return wifiOnly ? 'Waiting for Wi-Fi' : 'Waiting for a connection';
  }

  void _onProgress(DownloadProgress update) {
    for (final download in _active) {
      if (download.recordingId != update.recordingId) continue;
      download.progress = update.progress;
      notifyListeners();
    }
  }

  void _onStatus(DownloadStatusUpdate update) {
    final index = _active.indexWhere(
      (d) => d.recordingId == update.recordingId,
    );
    if (update.status.isDownloading) {
      if (index >= 0) {
        _active[index]
          ..status = update.status
          ..progress = 0;
      } else {
        _active.add(
          ActiveDownload(
            recordingId: update.recordingId,
            title: update.title ?? '',
            thumbnailUrl: update.thumbnailUrl,
            status: update.status,
          ),
        );
      }
      notifyListeners();
      return;
    }
    if (index >= 0) _active.removeAt(index);
    notifyListeners();
    loadDownloads();
  }

  Future<void> loadDownloads() async {
    try {
      _downloads = await _service.getDownloadedRecordings();
      _storageUsed = await _service.getTotalStorageUsed();
    } catch (e) {
      debugPrint('Error loading downloads: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> deleteDownload(int recordingId) {
    // Straight away, as the row has already been swiped off the screen
    _downloads = [
      for (final d in _downloads)
        if (d.recordingId != recordingId) d,
    ];
    notifyListeners();
    return _manager.deleteDownload(recordingId);
  }

  Future<void> clearAllDownloads() => _manager.deleteAll();

  void cancelDownload(int recordingId) => _manager.cancelDownload(recordingId);

  static String formatSize(int bytes) {
    const mb = 1024 * 1024;
    if (bytes < mb) return '${(bytes / 1024).ceil()} KB';
    if (bytes < 1024 * mb) return '${(bytes / mb).round()} MB';
    return '${(bytes / (1024 * mb)).toStringAsFixed(1)} GB';
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
