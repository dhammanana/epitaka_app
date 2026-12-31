// lib/features/annotations/widgets/account_sync_tile.dart
//
// Settings tile showing the signed-in account + sync status, with Google
// sign-in / sign-out. Cloud sync is optional: without an account every
// annotation feature still works fully offline.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/app_localizations.dart';
import '../../community/services/chat_service.dart';
import '../../community/services/suggestion_service.dart';
import '../providers/annotations_provider.dart';
import '../services/auth_service.dart';

class AccountSyncTile extends ConsumerStatefulWidget {
  const AccountSyncTile({super.key});

  @override
  ConsumerState<AccountSyncTile> createState() => _AccountSyncTileState();
}

class _AccountSyncTileState extends ConsumerState<AccountSyncTile> {
  bool _busy = false;

  /// Shown under the tile after a browser sign-in finished: Google's page
  /// keeps its progress bar, so the user is told the tab can be closed.
  bool _browserTabNotice = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    final ok = await ref.read(authServiceProvider).signInWithGoogle();
    if (mounted) {
      setState(() => _busy = false);
      // The user cancelled the account picker or the exchange failed.
      // Surface it so a configuration problem isn't a silent no-op.
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).signInFailed)),
        );
      }
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).signOut();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The website's data first: it can only be reached while the account
  /// still exists.
  Future<void> _deleteAccount(String userId) async {
    final loc = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(loc.t('Delete account?')),
        content: Text(
          loc.t(
            'Your account, your synced notes and your chat messages will be '
            'deleted for good. Notes on this device stay.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(loc.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(loc.t('Delete account')),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await SuggestionService.instance.deleteWebsiteAccount();
      await const ChatService().deleteAccount();
      await SuggestionService.instance.forget(userId);
      await ref.read(authServiceProvider).signOut();
      messenger.showSnackBar(
        SnackBar(content: Text(loc.t('Your account was deleted.'))),
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            loc.t('The account could not be deleted. Please try again.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final auth = ref.watch(authProvider);

    ref.listen<AsyncValue<AuthState>>(authProvider, (prev, next) {
      final service = ref.read(authServiceProvider);
      final signedIn = next.valueOrNull?.isSignedIn ?? false;
      final wasSignedIn = prev?.valueOrNull?.isSignedIn ?? false;
      if (!signedIn) {
        if (_browserTabNotice) setState(() => _browserTabNotice = false);
        return;
      }
      if (!service.browserSignInWaiting || wasSignedIn) return;
      service.browserSignInWaiting = false;
      setState(() => _browserTabNotice = true);
    });

    final authState = auth.valueOrNull ??
        const AuthState(status: AuthStatus.unknown);

    final card = Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // Avatar / icon
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: authState.isSignedIn
                    ? colors.primary.withValues(alpha: 0.12)
                    : colors.surfaceContainerHighest,
              ),
              child: authState.isSignedIn
                  ? (authState.avatarUrl != null
                        ? ClipOval(
                            child: Image.network(
                              authState.avatarUrl!,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.person),
                            ),
                          )
                        : const Icon(Icons.person, color: Colors.white))
                  : Icon(Icons.cloud_outlined, color: colors.onSurfaceVariant),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    authState.isSignedIn
                        ? (authState.displayName ?? authState.email ?? '')
                        : loc.signInTitle,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    authState.isSignedIn
                        ? loc.syncActive
                        : loc.syncDisabled,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              FilledButton.tonal(
                onPressed: authState.isSignedIn ? _signOut : _signIn,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  authState.isSignedIn ? loc.signOut : loc.signIn,
                ),
              ),
          ],
        ),
      ),
    );

    final user = authState.isSignedIn ? authState.user : null;
    if (!_browserTabNotice && user == null) return card;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        card,
        if (_browserTabNotice) ...[
          const SizedBox(height: 8),
          _BrowserTabNotice(
            text: loc.signedInCloseBrowserTab,
            onClose: () => setState(() => _browserTabNotice = false),
          ),
        ],
        if (user != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _busy ? null : () => _deleteAccount(user.id),
              style: TextButton.styleFrom(foregroundColor: colors.error),
              child: Text(loc.t('Delete account')),
            ),
          ),
      ],
    );
  }
}

/// A card under the account tile, in the tile's own shape and the theme's
/// accent colours, so it is seen on the Account page where the user looks.
class _BrowserTabNotice extends StatelessWidget {
  const _BrowserTabNotice({required this.text, required this.onClose});

  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 22,
              color: colors.onPrimaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
            IconButton(
              onPressed: onClose,
              icon: Icon(Icons.close, size: 18, color: colors.onPrimaryContainer),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}
