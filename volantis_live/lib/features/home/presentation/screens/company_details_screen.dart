import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/navigation/safe_back.dart';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart';
import 'package:volantis_live/features/streams/presentation/providers/streams_provider.dart';
import '../../../streams/presentation/open_live_player.dart';
import '../../../streams/presentation/widgets/live_stream_mini_player.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/widgets/live_ui.dart';
import '../../../../core/widgets/loading_shimmer.dart';
import '../../../../services/api_service.dart';
import '../../../../services/subscriptions_service.dart';
import '../../../recordings/presentation/widgets/recordings_section.dart';
import '../../../recordings/presentation/widgets/mini_player.dart';
import '../../../recordings/presentation/providers/recordings_provider.dart';
import '../../../streams/data/models/company_live_stream_model.dart';
import '../../data/models/company_model.dart';
import '../../data/models/playlist_model.dart';
import '../../data/models/subscription_model.dart';
import '../providers/home_provider.dart';

/// Company details screen — VolantisLive dark glass design
/// Handles deep links from creator share links (e.g., volantislive.com/creator_slug)
class CompanyDetailsScreen extends StatefulWidget {
  final String companySlug;
  final bool isFromDeepLink;

  /// A recording to open on arrival, from a shared recording link
  final int? recordingId;

  const CompanyDetailsScreen({
    super.key,
    required this.companySlug,
    this.isFromDeepLink = false,
    this.recordingId,
  });

  @override
  State<CompanyDetailsScreen> createState() => _CompanyDetailsScreenState();
}

class _CompanyDetailsScreenState extends State<CompanyDetailsScreen> {
  CompanyModel? _company;
  bool _isLoading = true;
  bool _isLoadingStreams = true;
  String? _error;

  List<CompanyStream> _allStreams = [];
  List<CompanyStream> _activeStreams = [];
  List<CompanyStream> _inactiveStreams = [];

  static const int _streamsPageSize = 3;
  int _currentStreamsPage = 0;
  bool _isLoadingMoreStreams = false;

  CompanyStatsModel? _companyStats;
  bool _isLoadingStats = true;

  List<PlaylistModel> _playlists = [];
  bool _isLoadingPlaylists = true;

  // ── Design tokens ─────────────────────────────────────────────────────────
  static const _bg = Color(0xFF070E1C);
  static const _glassCard = Color(0xFF101A2E);
  static const _surfaceHigh = Color(0xFF1A2740);
  static const _primary = Color(0xFF1FA8FF);
  static const _primaryCont = Color(0xFF1FA8FF);
  static const _onPrimary = Color(0xFF04162B);
  static const _onSurface = Color(0xFFF3F7FD);
  static const _onVariant = Color(0xFFA9B8CF);
  static const _outline = Color(0xFF7C8DA8);
  static const _outlineVar = Color(0xFF26375A);

  @override
  void initState() {
    super.initState();
    _loadCompanyDetails();
    _loadPlaylists();
  }

  Future<void> _loadPlaylists() async {
    setState(() => _isLoadingPlaylists = true);

    try {
      final response = await ApiService.instance.get(
        ApiConstants.getCompanyPlaylistsEndpoint(widget.companySlug),
      );

      if (response.data is List) {
        _playlists = (response.data as List)
            .map((json) => PlaylistModel.fromJson(json as Map<String, dynamic>))
            .toList();
      } else if (response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final playlists = data['playlists'] as List<dynamic>? ?? [];
        _playlists = playlists
            .map((json) => PlaylistModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }
    } on DioException catch (e) {
      print('API: Error loading playlists - ${e.message}');
    } catch (e) {
      print('API: Error loading playlists - $e');
    }

    setState(() => _isLoadingPlaylists = false);
  }

  Future<void> _loadCompanyDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final apiService = ApiService.instance;
      final response = await apiService.get('/${widget.companySlug}');

      if (response.statusCode == 200 && response.data != null) {
        final companyData = response.data['company'];
        final livestreamData = response.data['livestream'];

        final company = CompanyModel(
          id: companyData['id'],
          name: companyData['name'],
          slug: companyData['slug'],
          logoUrl: companyData['logo_url'],
          description: companyData['description'],
        );

        setState(() {
          _company = company;
          _isLoading = false;
        });

        await Future.wait([_loadCompanyStreams(), _loadCompanyStats()]);
      } else {
        throw Exception('Company not found');
      }
    } catch (e) {
      setState(() {
        _error = 'Company not found';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadCompanyStreams() async {
    setState(() => _isLoadingStreams = true);

    try {
      final apiService = ApiService.instance;
      final response = await apiService.get(
        ApiConstants.getCompanyStreamsEndpoint(
          widget.companySlug,
          includeInactive: true,
        ),
      );

      if (response.data is List) {
        final streams = (response.data as List)
            .map((json) => CompanyStream.fromJson(json as Map<String, dynamic>))
            .toList();

        final active = streams.where((s) => s.isActive).toList();
        final inactive = streams.where((s) => !s.isActive).toList();
        inactive.sort(
          (a, b) => (b.createdAt ?? DateTime.now()).compareTo(
            a.createdAt ?? DateTime.now(),
          ),
        );

        setState(() {
          _allStreams = streams;
          _activeStreams = active;
          _inactiveStreams = inactive;
          _currentStreamsPage = 0;
          _isLoadingStreams = false;
        });
      }
    } on DioException catch (e) {
      print('API: Error loading company streams - ${e.message}');
      setState(() => _isLoadingStreams = false);
    }
  }

  Future<void> _loadCompanyStats() async {
    setState(() => _isLoadingStats = true);

    try {
      final subscriptionsService = SubscriptionsService.instance;
      final stats = await subscriptionsService.getCompanyStats(
        widget.companySlug,
      );
      setState(() {
        _companyStats = stats;
        _isLoadingStats = false;
      });
    } catch (e) {
      print('Error loading company stats: $e');
      setState(() => _isLoadingStats = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(backgroundColor: _bg, body: LoadingShimmer());
    }

    if (_error != null || _company == null) {
      return Scaffold(
        backgroundColor: _bg,
        body: SafeArea(child: _buildErrorState()),
      );
    }

    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // ── Collapsing hero header ─────────────────────────
              SliverAppBar(
                expandedHeight: 220,
                pinned: true,
                backgroundColor: _bg,
                leading: GestureDetector(
                  onTap: () => context.popOrHome(),
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: _onSurface,
                      size: 16,
                    ),
                  ),
                ),
                flexibleSpace: FlexibleSpaceBar(
                  background: _buildHeader(),
                  collapseMode: CollapseMode.parallax,
                ),
              ),

              // ── Company info ─────────────────────────────────
              SliverToBoxAdapter(child: _buildCompanyInfo()),

              // ── Live Now header ──────────────────────────────
              SliverToBoxAdapter(
                child: _activeStreams.isEmpty
                    ? const SizedBox.shrink()
                    : _buildSectionHeader('Live now'),
              ),

              // ── Live streams content ──────────────────────────
              SliverToBoxAdapter(child: _buildContent()),

              // ── Recordings section ────────────────────────────
              SliverToBoxAdapter(
                child: RecordingsSection(
                  companySlug: widget.companySlug,
                  openRecordingId: widget.recordingId,
                ),
              ),

              // ── Previous streams ──────────────────────────────
              if (_inactiveStreams.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _buildSectionHeader(
                    'Previous streams',
                    count: _inactiveStreams.length,
                  ),
                ),
                SliverToBoxAdapter(child: _buildPreviousStreamsSection()),
              ],

              // ── Playlists ───────────────────────────────────────
              _buildPlaylistsSection(),

              const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
            ],
          ),

          // ── Mini player ───────────────────────────────────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Consumer<RecordingsProvider>(
              builder: (context, recordingsProvider, _) {
                if (!recordingsProvider.isPlayerOpen ||
                    recordingsProvider.isFullScreen) {
                  return const SizedBox.shrink();
                }
                return const MiniPlayer();
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 8,
            child: const LiveStreamMiniPlayer(),
          ),
        ],
      ),
    );
  }

  // ── Header (hero banner) ──────────────────────────────────────────────────

  Widget _buildHeader() {
    final live = _activeStreams.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        BroadcastArcs(
          active: live,
          innerRadius: 62,
          gap: 22,
          origin: const Alignment(0, 0.45),
        ),
        Align(
          alignment: const Alignment(0, 0.6),
          child: CreatorAvatar(
            name: _company!.name,
            logoUrl: _company!.logoUrl,
            size: 88,
            live: live,
          ),
        ),
      ],
    );
  }

  /// "12 followers, 30 streams", leaving out anything still at zero
  String get _statsLine {
    final stats = _companyStats;
    if (stats == null) return '';
    String count(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
    return [
      if (stats.subscriberCount > 0) count(stats.subscriberCount, 'follower'),
      if (stats.totalStreams > 0) count(stats.totalStreams, 'stream'),
    ].join(', ');
  }

  // ── Company info ──────────────────────────────────────────────────────────

  Widget _buildCompanyInfo() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  _company!.name,
                  style: const TextStyle(
                    color: _onSurface,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Consumer<HomeProvider>(
                builder: (context, home, _) => FollowButton(
                  following: home.isCompanySubscribed(_company!.slug),
                  onTap: () => toggleFollow(context, _company!.slug),
                ),
              ),
            ],
          ),
          if (_statsLine.isNotEmpty)
            Text(
              _statsLine,
              style: const TextStyle(color: _onVariant, fontSize: 14),
            ),

          // Description
          if (_company!.description != null &&
              _company!.description!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _company!.description!,
              style: const TextStyle(
                color: _onVariant,
                fontSize: 15,
                height: 1.5,
              ),
            ),
          ],

          const SizedBox(height: 4),
        ],
      ),
    );
  }

  // ── Section header ────────────────────────────────────────────────────────

  Widget _buildSectionHeader(String title, {int count = 0}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _onSurface,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: _primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Active streams ────────────────────────────────────────────────────────

  Widget _buildContent() {
    if (_isLoadingStreams) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(
          child: CircularProgressIndicator(color: _primary, strokeWidth: 2),
        ),
      );
    }

    if (_activeStreams.isNotEmpty) {
      return Column(
        children: _activeStreams
            .map((stream) => _buildStreamCard(stream))
            .toList(),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Consumer<HomeProvider>(
        builder: (context, home, _) => Text(
          home.isCompanySubscribed(_company!.slug)
              ? 'Not live right now. They show first on your Live tab when they start.'
              : 'Not live right now. Follow to see them first when they start.',
          style: const TextStyle(color: _onVariant, fontSize: 15, height: 1.5),
        ),
      ),
    );
  }

  // ── Stream card ───────────────────────────────────────────────────────────

  Widget _buildStreamCard(CompanyStream stream, {bool isClickable = true}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: GestureDetector(
        onTap: isClickable ? () => _playStream(stream) : null,
        child: Container(
          decoration: BoxDecoration(
            color: _glassCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withOpacity(0.04)),
          ),
          child: Row(
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(14),
                ),
                child: Stack(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      color: _surfaceHigh,
                      child: stream.thumbnailUrl != null
                          ? Image.network(
                              stream.thumbnailUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Center(
                                child: Icon(
                                  Icons.live_tv_rounded,
                                  color: _primary,
                                  size: 28,
                                ),
                              ),
                            )
                          : const Center(
                              child: Icon(
                                Icons.live_tv_rounded,
                                color: _primary,
                                size: 28,
                              ),
                            ),
                    ),
                    if (stream.isActive)
                      Positioned(bottom: 6, left: 6, child: const LivePill()),
                  ],
                ),
              ),

              // Info
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stream.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _onSurface,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (stream.isActive)
                        Row(
                          children: [
                            const Icon(
                              Icons.visibility_rounded,
                              size: 11,
                              color: _outline,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${stream.totalViews} views',
                              style: const TextStyle(
                                color: _outline,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        )
                      else ...[
                        Text(
                          stream.formattedDate,
                          style: const TextStyle(
                            color: _onVariant,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          stream.formattedDuration,
                          style: const TextStyle(color: _outline, fontSize: 11),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Past streams can't be played, so only live ones get a button
              if (stream.isActive)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: stream.isActive
                          ? const LinearGradient(
                              colors: [_primary, _primaryCont],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      color: stream.isActive ? null : _surfaceHigh,
                      shape: BoxShape.circle,
                      boxShadow: stream.isActive
                          ? [
                              BoxShadow(
                                color: _primary.withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: stream.isActive ? _onPrimary : _onVariant,
                      size: 19,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Pagination helpers ────────────────────────────────────────────────────

  List<CompanyStream> get _paginatedStreams {
    final startIndex = _currentStreamsPage * _streamsPageSize;
    final endIndex = startIndex + _streamsPageSize;
    if (startIndex >= _inactiveStreams.length) return [];
    return _inactiveStreams.sublist(
      0,
      endIndex > _inactiveStreams.length ? _inactiveStreams.length : endIndex,
    );
  }

  bool get _hasMoreStreams {
    final loadedCount = (_currentStreamsPage + 1) * _streamsPageSize;
    return loadedCount < _inactiveStreams.length;
  }

  void _loadMoreStreams() {
    if (_isLoadingMoreStreams || !_hasMoreStreams) return;

    setState(() {
      _isLoadingMoreStreams = true;
      _currentStreamsPage++;
    });

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _isLoadingMoreStreams = false);
    });
  }

  Widget _buildPreviousStreamsSection() {
    if (_isLoadingStreams) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(
          child: CircularProgressIndicator(color: _primary, strokeWidth: 2),
        ),
      );
    }

    if (_inactiveStreams.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        ..._paginatedStreams.map(
          (stream) => _buildStreamCard(stream, isClickable: false),
        ),
        if (_hasMoreStreams) ...[
          const SizedBox(height: 12),
          _isLoadingMoreStreams
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(
                    color: _primary,
                    strokeWidth: 2,
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GestureDetector(
                    onTap: _loadMoreStreams,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _glassCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _outlineVar.withOpacity(0.5),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.expand_more_rounded,
                            color: _primary,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Load More (${_inactiveStreams.length - (_currentStreamsPage + 1) * _streamsPageSize} more)',
                            style: const TextStyle(
                              color: _primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  // ── Error state ───────────────────────────────────────────────────────────

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 32,
                color: Colors.redAccent,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _onVariant,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () => context.popOrHome(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _outlineVar),
                ),
                child: const Text(
                  'Go Back',
                  style: TextStyle(
                    color: _onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _playStream(CompanyStream stream) {
    final liveStream = LiveStream(
      id: stream.id,
      title: stream.title,
      slug: stream.slug,
      companyId: _company!.id,
      companySlug: _company!.slug,
      companyName: _company!.name,
      companyLogoUrl: _company!.logoUrl,
      isLive: stream.isActive,
      isVideo: stream.streamType == 'video',
      viewerCount: stream.viewerCount,
      totalViews: stream.totalViews,
      thumbnailUrl: stream.thumbnailUrl,
      startedAt: stream.createdAt,
    );
    openLivePlayer(context, liveStream);
  }

  Widget _buildPlaylistsSection() {
    if (_isLoadingPlaylists) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: CircularProgressIndicator(color: _primary, strokeWidth: 2),
          ),
        ),
      );
    }

    if (_playlists.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Playlists', count: _playlists.length),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _playlists.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return _buildPlaylistCard(_playlists[index]);
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildPlaylistCard(PlaylistModel playlist) {
    final hasThumbnail = (playlist.thumbnailUrl ?? '').trim().isNotEmpty;

    final metaParts = <String>[
      '${playlist.itemCount} ${playlist.itemCount == 1 ? 'item' : 'items'}',
      if (playlist.formattedTotalDuration.isNotEmpty)
        playlist.formattedTotalDuration,
    ];
    final metaLine = metaParts.join(' • ');

    return Semantics(
      button: true,
      excludeSemantics: true,
      label:
          '${playlist.title}. $metaLine'
          '${playlist.isPublic ? '' : '. Private playlist'}',
      child: SizedBox(
        width: 160,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _glassCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withOpacity(0.06)),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => context.push(
                '/company/${widget.companySlug}/playlist/${playlist.id}',
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildPlaylistThumbnail(playlist, hasThumbnail),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          playlist.title.isNotEmpty
                              ? playlist.title
                              : 'Untitled playlist',
                          style: const TextStyle(
                            color: _onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          metaLine,
                          style: const TextStyle(color: _outline, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (playlist.updatedAt != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Updated ${_timeAgo(playlist.updatedAt!)}',
                            style: TextStyle(
                              color: _outline.withOpacity(0.65),
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaylistThumbnail(PlaylistModel playlist, bool hasThumbnail) {
    return SizedBox(
      height: 96,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          hasThumbnail
              ? Image.network(
                  playlist.thumbnailUrl!,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : _thumbnailFallback(),
                  errorBuilder: (context, error, stackTrace) =>
                      _thumbnailFallback(),
                )
              : _thumbnailFallback(),
          // Scrim so the badges stay legible over arbitrary cover art
          if (hasThumbnail)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black.withOpacity(0.35)],
                  stops: const [0.55, 1],
                ),
              ),
            ),
          Positioned(
            top: 8,
            right: 8,
            child: _PlaylistBadge(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.queue_music_rounded,
                    size: 10,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${playlist.itemCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!playlist.isPublic)
            Positioned(
              top: 8,
              left: 8,
              child: _PlaylistBadge(
                child: const Icon(
                  Icons.lock_rounded,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _thumbnailFallback() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_primary.withOpacity(0.18), _primaryCont.withOpacity(0.08)],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.queue_music_rounded,
        color: _primary.withOpacity(0.9),
        size: 34,
      ),
    );
  }

  String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inDays >= 365) return '${(diff.inDays / 365).floor()}y ago';
    if (diff.inDays >= 30) return '${(diff.inDays / 30).floor()}mo ago';
    if (diff.inDays >= 1) return '${diff.inDays}d ago';
    if (diff.inHours >= 1) return '${diff.inHours}h ago';
    if (diff.inMinutes >= 1) return '${diff.inMinutes}m ago';
    return 'just now';
  }
}

class _PlaylistBadge extends StatelessWidget {
  const _PlaylistBadge({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}
