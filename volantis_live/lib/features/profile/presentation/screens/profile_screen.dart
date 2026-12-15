import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/widgets/live_ui.dart';
import '../../../../services/review_manager.dart';
import '../../../../services/share_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../downloads/presentation/providers/downloads_provider.dart';

/// The account, what is downloaded, and the settings that do something
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final email = context.select<AuthProvider, String>(
      (auth) => auth.user?.email ?? '',
    );
    final downloads = context.watch<DownloadsProvider>();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          // Room for the mini player
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            _AccountCard(email: email),
            _Row(
              icon: Icons.download_rounded,
              title: 'Downloads',
              subtitle: _downloadsLine(downloads),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textTertiary,
              ),
              onTap: () => context.push('/downloads'),
            ),
            MergeSemantics(
              child: _Row(
                icon: Icons.wifi_rounded,
                title: 'Download on Wi-Fi only',
                subtitle: downloads.wifiOnly
                    ? 'Downloads wait until you are on Wi-Fi'
                    : 'Downloads can use mobile data',
                trailing: Switch(
                  value: downloads.wifiOnly,
                  onChanged: downloads.setWifiOnly,
                  activeThumbColor: AppColors.onPrimary,
                  activeTrackColor: AppColors.primary,
                  inactiveThumbColor: AppColors.textTertiary,
                  inactiveTrackColor: AppColors.surfaceVariant,
                ),
                onTap: () => downloads.setWifiOnly(!downloads.wifiOnly),
              ),
            ),
            const _Gap(),
            _Row(
              icon: Icons.ios_share_rounded,
              title: 'Share the app',
              onTap: () => ShareService().shareApp(),
            ),
            _Row(
              icon: Icons.star_outline_rounded,
              title: 'Rate the app',
              onTap: () => ReviewManager().openStoreListing(),
            ),
            const _Gap(),
            _Row(
              icon: Icons.logout_rounded,
              title: 'Log out',
              onTap: () => _logOut(context),
            ),
            _Row(
              icon: Icons.delete_outline_rounded,
              title: 'Delete account',
              color: AppColors.error,
              onTap: () => _deleteAccount(context),
            ),
          ],
        ),
      ),
    );
  }

  static String _downloadsLine(DownloadsProvider provider) {
    final active = provider.activeDownloads.length;
    final count = provider.downloads.length;
    final parts = [
      if (active > 0) '$active on the way',
      if (count > 0)
        '$count ${count == 1 ? 'recording' : 'recordings'}, '
            '${DownloadsProvider.formatSize(provider.totalStorageUsed)}',
    ];
    return parts.isEmpty ? 'Nothing downloaded yet' : parts.join(', ');
  }

  Future<void> _logOut(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final router = GoRouter.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('Your downloads stay on this phone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await auth.logout();
    router.go('/login');
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (confirmed != true) return;
    final deleted = await auth.deleteAccount();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          deleted
              ? 'Your account was deleted'
              : 'Your account could not be deleted. Check your connection '
                    'and try again.',
        ),
      ),
    );
    if (deleted) router.go('/login');
  }
}

class _AccountCard extends StatelessWidget {
  final String email;
  const _AccountCard({required this.email});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 148),
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Stack(
        alignment: Alignment.bottomLeft,
        children: [
          const Positioned.fill(
            child: BroadcastArcs(
              active: false,
              origin: Alignment(0.95, 0.5),
              innerRadius: 34,
              gap: 24,
              strokeWidth: 8,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Profile',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    email,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 16,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => const Divider(
    height: 25,
    thickness: 1,
    indent: 20,
    endIndent: 20,
    color: AppColors.divider,
  );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? color;
  final VoidCallback onTap;

  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: color ?? AppColors.textSecondary, size: 24),
      title: Text(
        title,
        style: TextStyle(
          color: color ?? AppColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
      trailing: trailing,
    );
  }
}

/// Asks to type a phrase, as there is no way back
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This deletes your account and its data for good. Type '
              '"${AppStrings.confirmDeleteAccount}" to confirm.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _typed,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: AppStrings.confirmDeleteAccount,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ValueListenableBuilder(
          valueListenable: _typed,
          builder: (context, value, _) => TextButton(
            onPressed: value.text.trim() == AppStrings.confirmDeleteAccount
                ? () => Navigator.pop(context, true)
                : null,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete account'),
          ),
        ),
      ],
    );
  }
}
