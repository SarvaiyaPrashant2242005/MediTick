import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/utils/auth_validators.dart';
import 'package:meditick/core/widgets/blur_validated_field.dart';
import 'package:meditick/features/auth/widgets/guest_upgrade_banner.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';

class PickedProfilePhoto {
  const PickedProfilePhoto({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

typedef ProfileImagePickCallback = Future<PickedProfilePhoto?> Function();

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.onPickProfileImage});

  final ProfileImagePickCallback? onPickProfileImage;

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
  String? _savedLocalPhotoB64;
  Uint8List? _pendingLocalPhotoBytes;
  String? _photoPickError;

  bool get _isDirty =>
      _initializedFields &&
      (_nameCtrl.text != _savedName ||
          _photoCtrl.text != _savedPhoto ||
          _pendingLocalPhotoBytes != null);

  void _discardChanges() {
    setState(() {
      _nameCtrl.text = _savedName;
      _photoCtrl.text = _savedPhoto;
      _pendingLocalPhotoBytes = null;
      _photoPickError = null;
    });
  }

  Future<void> _pickAndValidatePhoto() async {
    setState(() => _photoPickError = null);
    PickedProfilePhoto? picked;
    try {
      if (widget.onPickProfileImage != null) {
        picked = await widget.onPickProfileImage!();
      } else {
        final xFile = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 82,
        );
        if (xFile != null) {
          final bytes = await xFile.readAsBytes();
          picked = PickedProfilePhoto(fileName: xFile.name, bytes: bytes);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _photoPickError = 'Unable to pick image: $e');
      }
      return;
    }

    if (picked == null || !mounted) return;
    final validationError = AuthValidators.validateProfileImageFile(
      fileName: picked.fileName,
      byteLength: picked.bytes.length,
    );
    if (validationError != null) {
      setState(() => _photoPickError = validationError);
      return;
    }

    setState(() {
      _pendingLocalPhotoBytes = picked!.bytes;
      _photoPickError = null;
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
      final uid = ref.read(authControllerProvider).uid;
      if (uid != null &&
          _pendingLocalPhotoBytes != null &&
          ref.read(databaseServiceProvider).isInitialized) {
        final b64 = base64Encode(_pendingLocalPhotoBytes!);
        await ref
            .read(settingsRepositoryProvider)
            .setProfilePhotoBase64(uid, b64);
        _savedLocalPhotoB64 = b64;
      }

      final ok = await ref
          .read(authControllerProvider.notifier)
          .updateProfile(fullName: _nameCtrl.text, photoUrl: _photoCtrl.text);
      if (mounted) {
        if (ok) {
          setState(() {
            _savedName = _nameCtrl.text.trim();
            _savedPhoto = _photoCtrl.text.trim();
            _pendingLocalPhotoBytes = null;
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
      if (ref.read(databaseServiceProvider).isInitialized) {
        _savedLocalPhotoB64 = ref
            .read(settingsRepositoryProvider)
            .getProfilePhotoBase64(profile.uid);
      }
      _initializedFields = true;
    }

    final Uint8List? savedLocalBytes = _savedLocalPhotoB64 != null
        ? base64Decode(_savedLocalPhotoB64!)
        : null;
    final avatarUrl = profile?.photoUrl;
    final hasValidAvatarUrl =
        avatarUrl != null &&
        AuthValidators.validateOptionalPhotoUrl(avatarUrl) == null;
    final ImageProvider? headerAvatarProvider = savedLocalBytes != null
        ? MemoryImage(savedLocalBytes)
        : (hasValidAvatarUrl ? NetworkImage(avatarUrl) : null);

    final previewUrl = _photoCtrl.text.trim();
    final hasValidPreviewUrl =
        previewUrl.isNotEmpty &&
        AuthValidators.validateOptionalPhotoUrl(previewUrl) == null;
    final ImageProvider? previewProvider = _pendingLocalPhotoBytes != null
        ? MemoryImage(_pendingLocalPhotoBytes!)
        : (hasValidPreviewUrl
              ? NetworkImage(previewUrl)
              : savedLocalBytes != null
              ? MemoryImage(savedLocalBytes)
              : null);

    final needsVerification =
        !isGuest && authState.user != null && !authState.user!.emailVerified;

    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final createdText = profile == null
        ? '—'
        : DateFormat.yMMMd(localeTag).format(profile.createdAt.toLocal());
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final accentGreen = isDark
        ? const Color(0xFF4ADE80)
        : AppTheme.primaryGreen;
    final badgeBg = isDark ? const Color(0xFF143824) : AppTheme.lightGreen;
    final badgeFg = isDark ? const Color(0xFF6EE7B7) : AppTheme.darkGreen;
    final dangerColor = isDark ? Colors.red.shade300 : AppTheme.errorRed;
    final displayAvatarProvider = previewProvider ?? headerAvatarProvider;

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
        backgroundColor: theme.scaffoldBackgroundColor,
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 22,
                  ),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: (!isGuest && !_saving)
                            ? _pickAndValidatePhoto
                            : null,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            CircleAvatar(
                              radius: 42,
                              backgroundColor: badgeBg,
                              foregroundImage: displayAvatarProvider,
                              onForegroundImageError:
                                  displayAvatarProvider != null
                                  ? (_, _) {}
                                  : null,
                              child: Icon(
                                isGuest
                                    ? Icons.person_outline_rounded
                                    : Icons.verified_user_rounded,
                                color: accentGreen,
                                size: 38,
                              ),
                            ),
                            if (!isGuest)
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: colorScheme.primary,
                                  child: Icon(
                                    Icons.camera_alt_outlined,
                                    size: 14,
                                    color: colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        isGuest
                            ? 'Guest User'
                            : (profile?.fullName ?? 'MediTick User'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isGuest
                            ? 'Local-first guest session'
                            : (profile?.email ?? authState.user?.email ?? ''),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isGuest
                              ? 'Guest Account'
                              : 'Member since $createdText',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: badgeFg,
                          ),
                        ),
                      ),
                      if (!isGuest) ...[
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: _saving ? null : _pickAndValidatePhoto,
                          icon: const Icon(
                            Icons.photo_camera_outlined,
                            size: 18,
                          ),
                          label: const Text('Upload Photo'),
                        ),
                        if (_photoPickError != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _photoPickError!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: dangerColor, fontSize: 12),
                          ),
                        ] else if (_pendingLocalPhotoBytes != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Selected photo preview · Tap Save Profile to apply',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: accentGreen,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              if (needsVerification) ...[
                const SizedBox(height: 16),
                Card(
                  color: isDark
                      ? const Color(0xFF3A2B12)
                      : Colors.amber.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.mark_email_unread_outlined,
                              color: isDark
                                  ? Colors.amber.shade200
                                  : Colors.amber.shade900,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Email Not Verified',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.amber.shade100
                                      : Colors.amber.shade900,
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
                            color: isDark
                                ? Colors.amber.shade100
                                : Colors.amber.shade900,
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
              ],
              const SizedBox(height: 20),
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
                _ProfileSectionHeader('Profile Details'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                          TextFormField(
                            initialValue:
                                profile?.email ?? authState.user?.email ?? '',
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: 'Email Address',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: AuthValidators.validateEmail,
                          ),
                          const SizedBox(height: 12),
                          BlurValidatedField(
                            controller: _photoCtrl,
                            keyboardType: TextInputType.url,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Profile Photo URL (optional)',
                              hintText: 'https://...',
                              prefixIcon: Icon(Icons.link_rounded),
                            ),
                            validator: AuthValidators.validateOptionalPhotoUrl,
                          ),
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
                const SizedBox(height: 20),
                _ProfileSectionHeader('Security & Account'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_reset_rounded),
                        title: const Text('Reset Password'),
                        subtitle: const Text(
                          'Send a password reset link to your email',
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: colorScheme.onSurfaceVariant,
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
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        onTap: _confirmSignOut,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.delete_forever_outlined,
                      color: dangerColor,
                    ),
                    title: Text(
                      'Delete Account',
                      style: TextStyle(
                        color: dangerColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Permanently remove account and all synced data',
                    ),
                    onTap: _confirmDeleteAccount,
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

class _ProfileSectionHeader extends StatelessWidget {
  const _ProfileSectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
