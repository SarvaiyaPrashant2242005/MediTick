import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/utils/auth_validators.dart';
import 'package:meditick/core/widgets/blur_validated_field.dart';
import 'package:meditick/features/auth/widgets/guest_upgrade_banner.dart';
import 'package:meditick/providers/auth_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _photoCtrl = TextEditingController();
  bool _saving = false;
  bool _initializedFields = false;
  String _savedName = '';
  String _savedPhoto = '';

  bool get _isDirty =>
      _initializedFields &&
      (_nameCtrl.text != _savedName || _photoCtrl.text != _savedPhoto);

  void _discardChanges() {
    setState(() {
      _nameCtrl.text = _savedName;
      _photoCtrl.text = _savedPhoto;
    });
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_isDirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard Unsaved Changes?'),
        content: const Text(
          'You have unsaved edits to your profile. Discard them and leave?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _photoCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final ok = await ref
          .read(authControllerProvider.notifier)
          .updateProfile(fullName: _nameCtrl.text, photoUrl: _photoCtrl.text);
      if (mounted) {
        if (ok) {
          setState(() {
            _savedName = _nameCtrl.text.trim();
            _savedPhoto = _photoCtrl.text.trim();
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Profile updated.'
                  : (ref.read(authControllerProvider).errorMessage ??
                        'Unable to update profile.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out?'),
        content: const Text(
          'Your locally saved medicines remain safely on this device while you are signed out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account Permanently?'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your MediTick cloud profile, medicines, dose records, device tokens, and local data on this device. This action cannot be undone.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm Password',
                ),
                validator: AuthValidators.validateLoginPassword,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );

    final password = passCtrl.text;
    passCtrl.dispose();

    if (confirmed == true) {
      final deleted = await ref
          .read(authControllerProvider.notifier)
          .deleteAccount(password: password);
      if (!deleted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.read(authControllerProvider).errorMessage ??
                  'Account deletion failed.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final profile = authState.profile;
    final isGuest = authState.isGuest;

    if (!_initializedFields && profile != null && !isGuest) {
      _savedName = profile.fullName;
      _savedPhoto = profile.photoUrl ?? '';
      _nameCtrl.text = _savedName;
      _photoCtrl.text = _savedPhoto;
      _initializedFields = true;
    }

    final avatarUrl = profile?.photoUrl;
    final hasValidAvatarUrl =
        avatarUrl != null &&
        AuthValidators.validateOptionalPhotoUrl(avatarUrl) == null;
    final previewUrl = _photoCtrl.text.trim();
    final hasValidPreviewUrl =
        previewUrl.isNotEmpty &&
        AuthValidators.validateOptionalPhotoUrl(previewUrl) == null;
    final needsVerification =
        !isGuest && authState.user != null && !authState.user!.emailVerified;

    final createdText = profile == null
        ? '—'
        : DateFormat.yMMMd().format(profile.createdAt.toLocal());

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldLeave = await _confirmDiscardIfDirty();
        if (shouldLeave && context.mounted) {
          _discardChanges();
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/home');
          }
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () async {
              final shouldLeave = await _confirmDiscardIfDirty();
              if (!shouldLeave || !context.mounted) return;
              _discardChanges();
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            },
          ),
          title: const Text('Profile'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: AppTheme.lightGreen,
                        foregroundImage: hasValidAvatarUrl
                            ? NetworkImage(avatarUrl)
                            : null,
                        onForegroundImageError: hasValidAvatarUrl
                            ? (_, _) {}
                            : null,
                        child: Icon(
                          isGuest
                              ? Icons.person_outline_rounded
                              : Icons.verified_user_rounded,
                          color: AppTheme.primaryGreen,
                          size: 30,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isGuest
                                  ? 'Guest User'
                                  : (profile?.fullName ?? 'MediTick User'),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isGuest
                                  ? 'Local-first guest session'
                                  : (profile?.email ??
                                        authState.user?.email ??
                                        ''),
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.secondaryText,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.lightGreen,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                isGuest
                                    ? 'Guest Account'
                                    : 'Registered · Since $createdText',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.darkGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (needsVerification) ...[
                Card(
                  color: Colors.amber.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.mark_email_unread_outlined,
                              color: Colors.amber.shade900,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Email Not Verified',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Verify your email address to protect account recovery.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.amber.shade900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () async {
                                await ref
                                    .read(authControllerProvider.notifier)
                                    .sendEmailVerification();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Verification email sent.'),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Resend Link'),
                            ),
                            TextButton(
                              onPressed: () async {
                                final verified = await ref
                                    .read(authControllerProvider.notifier)
                                    .refreshEmailVerificationStatus();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        verified
                                            ? 'Email verified!'
                                            : 'Still unverified. Check your inbox.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Refresh Status'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (isGuest) ...[
                GuestUpgradeBanner(
                  onCreateAccount: () => context.push('/register'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/login',
                    extra: {'preserveGuestForMerge': true},
                  ),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Sign In to Existing Account'),
                ),
              ] else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Edit Profile',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 14),
                          BlurValidatedField(
                            controller: _nameCtrl,
                            textCapitalization: TextCapitalization.words,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Full Name',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                            validator: AuthValidators.validateFullName,
                          ),
                          const SizedBox(height: 12),
                          BlurValidatedField(
                            controller: _photoCtrl,
                            keyboardType: TextInputType.url,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Profile Photo URL (optional)',
                              prefixIcon: Icon(Icons.image_outlined),
                            ),
                            validator: AuthValidators.validateOptionalPhotoUrl,
                          ),
                          if (hasValidPreviewUrl) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: AppTheme.lightGreen,
                                  foregroundImage: NetworkImage(previewUrl),
                                  onForegroundImageError: (_, _) {},
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                    color: AppTheme.primaryGreen,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Photo URL preview',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              if (_isDirty) ...[
                                OutlinedButton(
                                  onPressed: _saving ? null : _discardChanges,
                                  child: const Text('Cancel'),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: FilledButton(
                                  onPressed: _saving ? null : _saveProfile,
                                  child: _saving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text('Save Profile'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_reset_rounded),
                        title: const Text('Reset Password'),
                        subtitle: const Text(
                          'Send a password reset email to your address',
                        ),
                        onTap: () async {
                          final email = profile?.email ?? authState.user?.email;
                          if (email == null) return;
                          try {
                            await ref
                                .read(authControllerProvider.notifier)
                                .sendPasswordResetEmail(email);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Password reset email sent.'),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(e.toString())),
                              );
                            }
                          }
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.logout_rounded),
                        title: const Text('Sign Out'),
                        onTap: _confirmSignOut,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.delete_forever_outlined,
                          color: AppTheme.errorRed,
                        ),
                        title: const Text(
                          'Delete Account',
                          style: TextStyle(color: AppTheme.errorRed),
                        ),
                        onTap: _confirmDeleteAccount,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
