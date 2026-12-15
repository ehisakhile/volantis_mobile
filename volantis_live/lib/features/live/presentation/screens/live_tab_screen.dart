import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/widgets/live_ui.dart';
import '../../../../core/widgets/loading_shimmer.dart';
import '../../../home/data/models/company_model.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../../../recordings/presentation/providers/recordings_provider.dart';
import '../../../streams/presentation/open_live_player.dart';
import '../../../streams/presentation/providers/streams_provider.dart';

/// The first screen: who is on air now, the creators you follow, what they
/// recorded, and who else there is.
class LiveTabScreen extends StatefulWidget {
  const LiveTabScreen({super.key});

  @override
  State<LiveTabScreen> createState() => _LiveTabScreenState();
}

class _LiveTabScreenState extends State<LiveTabScreen>
    with WidgetsBindingObserver {
  static const _refreshEvery = Duration(seconds: 20);

  final _search = TextEditingController();
  Timer? _searchDelay;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final home = context.read<HomeProvider>();
      if (home.companies.isEmpty && !home.isLoading) home.init();
      final streams = context.read<StreamsProvider>();
      if (streams.allStreams.isEmpty && !streams.isLoading) streams.init();
    });
    _startRefreshing();
  }

  // New streams appear by themselves, without pulling to refresh
  void _startRefreshing() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(_refreshEvery, (_) {
      if (mounted) context.read<StreamsProvider>().refreshActive();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<StreamsProvider>().refreshActive();
      _startRefreshing();
    } else if (state == AppLifecycleState.paused) {
      _refreshTimer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _searchDelay?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDelay?.cancel();
    _searchDelay = Timer(const Duration(milliseconds: 350), () {
      if (mounted) context.read<HomeProvider>().searchCompanies(value.trim());
    });
  }

  void _clearSearch() {
    _searchDelay?.cancel();
    _search.clear();
    FocusScope.of(context).unfocus();
    context.read<HomeProvider>().clearSearch();
  }

  Future<void> _refresh() => Future.wait([
    context.read<HomeProvider>().refresh(),
    context.read<StreamsProvider>().refresh(),
  ]);

  void _playRecording(HomeRecording recording) {
    context.read<RecordingsProvider>().openRecording(recording.id);
    final file = recording.s3Url.toLowerCase();
    if (!['.mp4', '.mov', '.webm', '.mkv', '.m4v'].any(file.endsWith)) return;
    context.pushNamed(
      'playlistPlayer',
      pathParameters: {
        'slug': '${recording.id}',
        'playlistSlug': '${recording.id}',
      },
      queryParameters: {'is_recording': 'true'},
    );
  }

  void _openCompany(String slug) => context.push('/company/$slug');

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeProvider>();
    final streams = context.watch<StreamsProvider>();
    final live = streams.liveFollowedFirst;
    final firstLoad = home.isLoading && home.companies.isEmpty;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.primary,
          backgroundColor: AppColors.surface,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(child: _header()),
              if (home.isSearching)
                _searchResults(home)
              else if (firstLoad)
                const SliverToBoxAdapter(child: _LoadingLive())
              else ...[
                SliverToBoxAdapter(child: _onAir(live)),
                if (home.followedCompanies.isNotEmpty)
                  SliverToBoxAdapter(child: _following(home, live)),
                if (home.hasRecordings) ..._recordings(home),
                ..._discover(home),
              ],
              // Room for the mini player
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 20),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 16),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search creators',
                hintStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 16,
                ),
                fillColor: AppColors.surface,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: ValueListenableBuilder(
                  valueListenable: _search,
                  builder: (_, value, _) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Profile',
            onPressed: () => context.go('/profile'),
            icon: const Icon(Icons.account_circle_outlined, size: 30),
          ),
        ],
      ),
    );
  }

  Widget _onAir(List<LiveStream> live) {
    if (live.isEmpty) return const _NobodyLive();
    final rest = live.skip(1).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(live.length == 1 ? 'On air' : 'On air, ${live.length} live'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _OnAirCard(
            stream: live.first,
            onTap: () => openLivePlayer(context, live.first),
          ),
        ),
        for (final stream in rest)
          _Row(
            leading: CreatorAvatar(
              name: stream.companyName,
              logoUrl: stream.companyLogoUrl,
              live: true,
            ),
            title: stream.title,
            subtitle: [
              stream.companyName,
              audienceLabel(stream.viewerCount, video: stream.isVideo),
            ].where((s) => s.isNotEmpty).join(', '),
            trailing: Icon(
              stream.isVideo
                  ? Icons.videocam_rounded
                  : Icons.headphones_rounded,
              color: AppColors.textSecondary,
              semanticLabel: stream.isVideo ? 'Video' : 'Audio',
            ),
            onTap: () => openLivePlayer(context, stream),
          ),
        const SizedBox(height: 28),
      ],
    );
  }

  Widget _following(HomeProvider home, List<LiveStream> live) {
    final bySlug = {for (final stream in live) stream.companySlug: stream};
    final companies = [
      ...home.followedCompanies.where((c) => bySlug.containsKey(c.slug)),
      ...home.followedCompanies.where((c) => !bySlug.containsKey(c.slug)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Following'),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(36) + 78,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: companies.length,
            itemBuilder: (context, index) {
              final company = companies[index];
              final stream = bySlug[company.slug];
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => stream != null
                    ? openLivePlayer(context, stream)
                    : _openCompany(company.slug),
                child: SizedBox(
                  width: 88,
                  child: Column(
                    children: [
                      SizedBox(
                        height: 72,
                        child: Center(
                          child: CreatorAvatar(
                            name: company.name,
                            logoUrl: company.logoUrl,
                            size: 60,
                            live: stream != null,
                          ),
                        ),
                      ),
                      Text(
                        company.name.trim(),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  List<Widget> _recordings(HomeProvider home) {
    final names = {for (final c in home.companies) c.slug: c.name.trim()};
    final recordings = home.homeRecordings.take(8).toList();
    return [
      const SliverToBoxAdapter(child: _SectionTitle('Latest recordings')),
      SliverList.builder(
        itemCount: recordings.length,
        itemBuilder: (context, index) {
          final recording = recordings[index];
          final name = names[recording.companySlug] ?? '';
          return _Row(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: 56,
                child: recording.hasThumbnail
                    ? StreamArtwork(
                        name: name,
                        imageUrl: recording.thumbnailUrl,
                      )
                    : const ColoredBox(
                        color: AppColors.secondary,
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: AppColors.primary,
                          size: 30,
                        ),
                      ),
              ),
            ),
            title: recording.title.replaceFirst(RegExp(r' - Recording$'), ''),
            subtitle: [
              if (recording.durationSeconds != null)
                _length(recording.durationSeconds!),
              DateFormat('d MMM').format(recording.createdAt),
              if (name.isNotEmpty) name,
            ].join(', '),
            onTap: () => _playRecording(recording),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 28)),
    ];
  }

  List<Widget> _discover(HomeProvider home) {
    final others = home.companies
        .where((c) => !home.isCompanySubscribed(c.slug))
        .take(12)
        .toList();
    if (others.isEmpty) return const [];
    return [
      const SliverToBoxAdapter(child: _SectionTitle('Creators to follow')),
      SliverList.builder(
        itemCount: others.length,
        itemBuilder: (context, index) => _companyRow(home, others[index]),
      ),
    ];
  }

  Widget _companyRow(HomeProvider home, CompanyModel company) {
    return _Row(
      leading: CreatorAvatar(name: company.name, logoUrl: company.logoUrl),
      title: company.name.trim(),
      subtitle: (company.description ?? '').trim(),
      trailing: FollowButton(
        following: home.isCompanySubscribed(company.slug),
        onTap: () => toggleFollow(context, company.slug),
      ),
      onTap: () => _openCompany(company.slug),
    );
  }

  Widget _searchResults(HomeProvider home) {
    if (home.isSearchingLoading) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: 64),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (home.searchResults.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            'No creators match "${home.searchQuery}".',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 16,
            ),
          ),
        ),
      );
    }
    return SliverList.builder(
      itemCount: home.searchResults.length,
      itemBuilder: (context, index) =>
          _companyRow(home, home.searchResults[index]),
    );
  }

  static String _length(int seconds) {
    final minutes = (seconds / 60).ceil();
    if (minutes < 60) return '$minutes min';
    final rest = minutes % 60;
    return rest == 0 ? '${minutes ~/ 60} hr' : '${minutes ~/ 60} hr $rest min';
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const _Row({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            SizedBox(width: 56, height: 56, child: Center(child: leading)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
  }
}

class _OnAirCard extends StatelessWidget {
  final LiveStream stream;
  final VoidCallback onTap;

  const _OnAirCard({required this.stream, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final audience = audienceLabel(stream.viewerCount, video: stream.isVideo);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  StreamArtwork(
                    name: stream.companyName,
                    imageUrl: stream.thumbnailUrl,
                    logoUrl: stream.companyLogoUrl,
                    live: true,
                  ),
                  const Positioned(top: 12, left: 12, child: LivePill()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stream.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 19,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          audience.isEmpty
                              ? stream.companyName
                              : '${stream.companyName}, $audience',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.onPrimary,
                      size: 32,
                      semanticLabel: stream.isVideo ? 'Watch' : 'Listen',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NobodyLive extends StatelessWidget {
  const _NobodyLive();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 168,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Stack(
        children: [
          Positioned.fill(
            child: BroadcastArcs(
              active: false,
              origin: Alignment(0.95, 1.1),
              innerRadius: 44,
              gap: 30,
              strokeWidth: 10,
              count: 5,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 130, 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nobody is on air',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Streams show up here as soon as they start.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingLive extends StatelessWidget {
  const _LoadingLive();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          LoadingShimmer(height: 168, borderRadius: 20),
          SizedBox(height: 28),
          LoadingShimmer(height: 64, borderRadius: 14),
          SizedBox(height: 12),
          LoadingShimmer(height: 64, borderRadius: 14),
          SizedBox(height: 12),
          LoadingShimmer(height: 64, borderRadius: 14),
        ],
      ),
    );
  }
}
