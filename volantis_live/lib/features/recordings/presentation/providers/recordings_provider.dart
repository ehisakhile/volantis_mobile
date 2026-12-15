import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import '../../../../services/audio_manager.dart';
import '../../data/models/recording_model.dart';
import '../../data/models/recording_download.dart';
import '../../data/services/recordings_service.dart';
import '../../data/services/recordings_downloads_service.dart';
import '../../../../services/download_manager.dart';
import '../../../home/data/models/playlist_model.dart';
import '../../../home/presentation/providers/playlist_provider.dart';

class RecordingsProvider extends ChangeNotifier {
  final RecordingsService _service;
  final PlaylistPlayerProvider? _playlistPlayerProvider;

  List<Recording> recordings = [];
  bool isLoadingList = false;
  bool hasMore = true;
  int _offset = 0;
  static const _limit = 20;

  String? _currentCompanySlug;

  Recording? currentRecording;
  bool isPlayerOpen = false;
  bool isFullScreen = true;
  bool isCompleted = false;

  Timer? _positionTimer;

  List<WatchHistoryItem> watchHistory = [];
  bool isLoadingHistory = false;

  String? errorMessage;

  final Map<int, DownloadStatus> _downloadStatuses = {};
  final Map<int, double> _downloadProgress = {};

  StreamSubscription? _downloadStatusSubscription;
  StreamSubscription? _downloadProgressSubscription;
  StreamSubscription<AudioState>? _audioManagerSubscription;

  RecordingsProvider(this._service, [this._playlistPlayerProvider]) {
    _initialize();
  }

  void _initialize() {
    _initAudioSession();
    _loadExistingDownloads();
    _listenToDownloadUpdates();
    _syncFromAudioManager();

    _audioManagerSubscription =
        AudioManager.instance.stateStream.listen(_onAudioStateChanged);
  }

  void _onAudioStateChanged(AudioState state) {
    if (state.sourceType == AudioSourceType.recording) {
      final now = DateTime.now();
      if (state.isPlaying) {
        // Also while playing: the phone can close the app at any time
        if (now.difference(_positionSavedAt).inSeconds >= 10) _savePosition();
      } else if (currentRecording != null) {
        _onPlaybackInterrupted();
      }
      if (state.isPlaying && isCompleted) {
        isCompleted = false;
      }
    }
    notifyListeners();
  }

  void _onPlaybackInterrupted() {
    if (currentRecording != null) {
      _savePosition();
    }
  }

  void _syncFromAudioManager() {
    final state = AudioManager.instance.currentState;
    if (state.sourceType == AudioSourceType.recording &&
        state.sourceId != null) {
      _findAndSetCurrentRecording(state.sourceId!);
    }
  }

  void _findAndSetCurrentRecording(int recordingId) {
    try {
      final recording = recordings.firstWhere((r) => r.id == recordingId);
      currentRecording = recording;
      isPlayerOpen = true;
    } catch (_) {
      debugPrint('Recording not found in list: $recordingId');
    }
  }

  Future<void> _initAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (e) {
      debugPrint('Error initializing audio session: $e');
    }
  }

  Future<void> _loadExistingDownloads() async {
    try {
      final downloadsService = RecordingsDownloadsService.instance;
      final downloads = await downloadsService.getAllDownloads();
      for (final download in downloads) {
        _downloadStatuses[download.recordingId] = download.status;
        _downloadProgress[download.recordingId] = download.downloadProgress;
      }
      for (final task in DownloadManager.instance.pending) {
        _downloadStatuses[task.id] = DownloadStatus.queued;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading existing downloads: $e');
    }
  }

  void _listenToDownloadUpdates() {
    final downloadManager = DownloadManager.instance;
    _downloadStatusSubscription =
        downloadManager.downloadStatusStream.listen((update) {
      _downloadStatuses[update.recordingId] = update.status;
      _downloadProgress[update.recordingId] =
          update.status == DownloadStatus.downloaded ? 1.0 : 0.0;
      notifyListeners();
    });

    _downloadProgressSubscription =
        downloadManager.downloadProgressStream.listen((progress) {
      _downloadProgress[progress.recordingId] = progress.progress;
      notifyListeners();
    });
  }

  Future<void> loadRecordings(
    String companySlug, {
    bool refresh = false,
  }) async {
    if (_currentCompanySlug != companySlug) {
      refresh = true;
    }

    if (refresh) {
      recordings = [];
      _offset = 0;
      hasMore = true;
      _currentCompanySlug = companySlug;
    }

    if (isLoadingList || !hasMore) return;

    isLoadingList = true;
    errorMessage = null;
    notifyListeners();

    try {
      final batch = await _service.getRecordings(
        companySlug,
        limit: _limit,
        offset: _offset,
      );
      recordings.addAll(batch);
      _offset += batch.length;
      hasMore = batch.length == _limit;
    } catch (e) {
      errorMessage = 'Failed to load recordings: ${e.toString()}';
      debugPrint(errorMessage);
    } finally {
      isLoadingList = false;
      notifyListeners();
    }
  }

  /// A recording by id, loaded or not, or null when it can't be fetched
  Future<Recording?> findRecording(int id) async {
    for (final recording in recordings) {
      if (recording.id == id) return recording;
    }
    try {
      return await _service.getRecording(id);
    } catch (e) {
      debugPrint('Recording $id not available: $e');
      return null;
    }
  }

  Future<void> loadWatchHistory({bool refresh = false}) async {
    if (refresh) {
      watchHistory = [];
    }

    if (isLoadingHistory) return;

    isLoadingHistory = true;
    notifyListeners();

    try {
      final history = await _service.getWatchHistory();
      watchHistory = history;
    } catch (e) {
      debugPrint('Failed to load watch history: $e');
    } finally {
      isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> openRecording(int id, {int? startPosition}) async {
    debugPrint('[RecordingsProvider] openRecording($id)');

    bool isSameRecording = currentRecording?.id == id;

    if (isSameRecording && AudioManager.instance.isRecordingActive) {
      await AudioManager.instance.togglePlayPause();
      return;
    }

    // No need to use data, or to have any, for what is on the phone
    if (getDownloadStatus(id) == DownloadStatus.downloaded &&
        await playDownloadedRecording(id, startPosition: startPosition)) {
      return;
    }

    try {
      // Fully stop any active playlist playback first — the playlist provider
      // owns its own VideoPlayerController which AudioManager.stop() won't
      // dispose, so we must call closePlayer() to release it.
      await _playlistPlayerProvider?.closePlayer();

      await AudioManager.instance.stop();
      await Future.delayed(const Duration(milliseconds: 100));

      final recording = await _service.getRecording(id);
      currentRecording = recording;
      isPlayerOpen = true;
      isFullScreen = true;
      isCompleted = false;
      errorMessage = null;
      notifyListeners();

      // Route video recordings through PlaylistPlayerProvider for PiP support
      if (recording.isVideo && _playlistPlayerProvider != null) {
        await _playVideoRecording(recording, startPosition: startPosition);
        return;
      }

      final url = _service.getStreamingUrl(recording.streamingUrl);

      await AudioManager.instance.playRecording(
        recordingId: recording.id,
        title: recording.title,
        artist: recording.description ?? 'Volantis Live',
        artworkUrl: recording.thumbnailUrl,
        audioUrl: url,
        duration: recording.durationSeconds != null
            ? Duration(seconds: recording.durationSeconds!)
            : null,
        startPosition: startPosition != null
            ? Duration(seconds: startPosition)
            : null,
      );
    } catch (e) {
      errorMessage = 'Failed to play recording: ${e.toString()}';
      debugPrint(errorMessage);
      isPlayerOpen = false;
      notifyListeners();
    }
  }

  Future<void> _playVideoRecording(
    Recording recording, {
    int? startPosition,
  }) async {
    final playlist = PlaylistModel(
      id: -recording.id,
      slug: 'recording-${recording.id}',
      title: recording.title,
      description: recording.description,
      itemCount: 1,
      isPublic: true,
      items: [
        PlaylistItemModel(
          id: recording.id,
          title: recording.title,
          description: recording.description,
          thumbnailUrl: recording.thumbnailUrl,
          s3Url: recording.s3Url,
          streamingUrl: recording.streamingUrl,
          durationSeconds: recording.durationSeconds,
          mediaType: 'recording',
        ),
      ],
    );

    final startIndex = 0;
    await _playlistPlayerProvider!.loadStandalonePlaylist(
      playlist: playlist,
      startIndex: startIndex,
    );

    // Close the recordings player sheet since we're now on playlist player screen
    isPlayerOpen = false;
    currentRecording = null;
    notifyListeners();
  }

  void minimize() {
    isFullScreen = false;
    notifyListeners();
  }

  void expand() {
    isFullScreen = true;
    notifyListeners();
  }

  void closePlayer() {
    _savePosition();
    AudioManager.instance.stop();
    isPlayerOpen = false;
    isFullScreen = true;
    currentRecording = null;
    isCompleted = false;
    notifyListeners();
  }

  /// Hide the player because something else is taking over the sound. Doesn't
  /// stop the audio itself, which would also stop whatever just started.
  void yieldPlayback() {
    if (!isPlayerOpen) return;
    _savePosition();
    isPlayerOpen = false;
    isFullScreen = true;
    currentRecording = null;
    isCompleted = false;
    notifyListeners();
  }

  Future<void> stopAndClose() async {
    _savePosition();
    await AudioManager.instance.stop();
    isPlayerOpen = false;
    isFullScreen = true;
    currentRecording = null;
    isCompleted = false;
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    await AudioManager.instance.togglePlayPause();
  }

  Future<void> seek(Duration position) async {
    await AudioManager.instance.seek(position);
  }

  Future<void> skipBack(int seconds) async {
    await AudioManager.instance.skipBack(seconds);
  }

  Future<void> skipForward(int seconds) async {
    await AudioManager.instance.skipForward(seconds);
  }

  Future<void> setSpeed(double speed) async {
    await AudioManager.instance.setSpeed(speed);
  }

  Future<void> markComplete() async {
    if (currentRecording == null || isCompleted) return;
    try {
      await _service.markComplete(currentRecording!.id);
      isCompleted = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to mark complete: $e');
    }
  }

  int? getReplayCount(int recordingId) {
    try {
      final recording = recordings.firstWhere((r) => r.id == recordingId);
      return recording.replayCount;
    } catch (_) {
      return null;
    }
  }

  WatchHistoryItem? getWatchHistoryItem(int recordingId) {
    try {
      return watchHistory.firstWhere((item) => item.recordingId == recordingId);
    } catch (_) {
      return null;
    }
  }

  DownloadStatus getDownloadStatus(int recordingId) {
    return _downloadStatuses[recordingId] ?? DownloadStatus.notDownloaded;
  }

  double getDownloadProgress(int recordingId) {
    return _downloadProgress[recordingId] ?? 0.0;
  }

  Future<void> downloadRecording(
    Recording recording, {
    required String downloadUrl,
    String? companyName,
  }) async {
    final recordingId = recording.id;

    final status = getDownloadStatus(recordingId);
    if (status.isDownloading || status == DownloadStatus.downloaded) {
      return;
    }

    _downloadStatuses[recordingId] = DownloadStatus.queued;
    _downloadProgress[recordingId] = 0.0;
    notifyListeners();

    await DownloadManager.instance.queueDownload(
      recording: recording,
      downloadUrl: downloadUrl,
      companyName: companyName,
      fileType: recording.isVideo ? 'video' : 'audio',
    );
  }

  /// Plays the copy on the phone, from where it was left. False when it can't.
  Future<bool> playDownloadedRecording(
    int recordingId, {
    int? startPosition,
  }) async {
    final downloads = RecordingsDownloadsService.instance;
    if (currentRecording?.id == recordingId &&
        AudioManager.instance.isRecordingActive) {
      if (!isPlaying) await AudioManager.instance.resume();
      return true;
    }
    try {
      // Takes a few seconds for a long recording, so before anything stops
      final filePath = await downloads.getDecryptedFilePath(recordingId);
      final download = (await downloads.getDownload(recordingId))!;

      if (AudioManager.instance.isRecordingActive) _savePosition();
      await _playlistPlayerProvider?.closePlayer();
      await AudioManager.instance.stop();
      await Future.delayed(const Duration(milliseconds: 100));

      final recording = Recording(
        id: recordingId,
        companyId: 0,
        title: download.title,
        description: download.description,
        s3Url: filePath,
        streamingUrl: filePath,
        durationSeconds: download.durationSeconds,
        thumbnailUrl: download.thumbnailUrl,
        createdAt: download.downloadedAt,
      );
      currentRecording = recording;
      errorMessage = null;

      if (download.isVideo && _playlistPlayerProvider != null) {
        await _playVideoRecording(recording);
        return true;
      }

      isPlayerOpen = true;
      isFullScreen = true;
      isCompleted = false;
      notifyListeners();

      await AudioManager.instance.playRecording(
        recordingId: recordingId,
        title: download.title,
        artist: download.companyName ?? 'Volantis Live',
        artworkUrl: download.thumbnailUrl,
        audioUrl: filePath,
        duration: download.durationSeconds != null
            ? Duration(seconds: download.durationSeconds!)
            : null,
        startPosition: Duration(seconds: startPosition ?? download.lastPosition),
      );
      return AudioManager.instance.isRecordingActive;
    } catch (e) {
      errorMessage = 'Failed to play downloaded recording: $e';
      debugPrint(errorMessage);
      notifyListeners();
      return false;
    }
  }

  void cancelDownload(int recordingId) =>
      DownloadManager.instance.cancelDownload(recordingId);

  Stream<Duration> get positionStream =>
      AudioManager.instance.positionStream.map((d) => d ?? Duration.zero);
  Stream<Duration?> get durationStream => AudioManager.instance.durationStream;
  Stream<double> get speedStream => AudioManager.instance.speedStream;

  Stream<PlayerState> get playerStateStream =>
      AudioManager.instance.stateStream.map((state) {
        final processingState = state.isConnecting
            ? ProcessingState.loading
            : state.isPlaying
                ? ProcessingState.ready
                : ProcessingState.idle;
        final playing = state.isPlaying && state.sourceType == AudioSourceType.recording;
        return PlayerState(playing, processingState);
      });

  bool get isPlaying =>
      AudioManager.instance.isPlaying &&
      AudioManager.instance.currentSourceType == AudioSourceType.recording;

  PlayerState get playerState {
    final state = AudioManager.instance.currentState;
    final processingState = state.isConnecting
        ? ProcessingState.loading
        : state.isPlaying
            ? ProcessingState.ready
            : ProcessingState.idle;
    final playing =
        state.isPlaying && state.sourceType == AudioSourceType.recording;
    return PlayerState(playing, processingState);
  }

  Duration get position => AudioManager.instance.position;
  Duration? get duration => AudioManager.instance.duration;

  double get progress => AudioManager.instance.progress;
  bool get isLoading => isLoadingList;
  bool get hasActivePlayer => isPlayerOpen && currentRecording != null;

  DateTime _positionSavedAt = DateTime.now();

  void _savePosition() {
    final id = currentRecording?.id;
    // Nothing is loaded yet at zero, so it would erase the real position
    if (id == null || position == Duration.zero) return;
    _positionSavedAt = DateTime.now();
    // Fails without internet; the phone keeps its own note below
    _service.updatePosition(id, position.inSeconds).ignore();

    // Start over next time when it was as good as finished
    final length = duration;
    final finished =
        length != null && length - position < const Duration(seconds: 10);
    unawaited(
      RecordingsDownloadsService.instance.updatePosition(
        id,
        finished ? 0 : position.inSeconds,
      ),
    );
  }

  @override
  void dispose() {
    _positionTimer?.cancel();
    _downloadStatusSubscription?.cancel();
    _downloadProgressSubscription?.cancel();
    _audioManagerSubscription?.cancel();
    super.dispose();
  }
}