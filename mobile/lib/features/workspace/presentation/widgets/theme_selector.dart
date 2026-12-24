import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../injection_container.dart' as di;
import '../../../auth/data/datasources/profile_avatar_store.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../auth/presentation/widgets/delete_account_button.dart';
import '../pages/business_settings_page.dart';
import 'pou_drawer_3d.dart';
import 'profile_menu_sheet.dart';

/// Round profile photo that opens the side menu.
class ThemeSelector extends StatefulWidget {
  const ThemeSelector({super.key, required this.userId});

  final String userId;

  @override
  State<ThemeSelector> createState() => _ThemeSelectorState();
}

class _ThemeSelectorState extends State<ThemeSelector> {
  String? _path;
  var _loading = false;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
  }

  @override
  void didUpdateWidget(covariant ThemeSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _path = null;
      _loadPhoto();
    }
  }

  Future<void> _loadPhoto() async {
    if (!di.sl.isRegistered<ProfileAvatarStore>()) return;
    final path = await di.sl<ProfileAvatarStore>().pathForUser(widget.userId);
    if (!mounted) return;
    setState(() => _path = path);
  }

  Future<void> _openMenu() async {
    final drawer = PouDrawer3D.maybeOf(context);
    if (drawer != null) {
      drawer.open();
      return;
    }
    await _openProfile();
  }

  Future<void> _openProfile() async {
    if (_loading) return;
    final action = await showProfileMenuSheet(context);
    if (!mounted || action == null) return;
    switch (action) {
      case ProfileMenuAction.changePhoto:
        await _pick();
      case ProfileMenuAction.settings:
        await showBusinessSettingsSheet(context);
      case ProfileMenuAction.logout:
        context.read<AuthBloc>().add(const AuthLogoutRequested());
      case ProfileMenuAction.deleteAccount:
        await confirmDeleteAccount(context);
    }
  }

  Future<void> _pick() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 88,
      );
      if (picked == null) return;
      if (!di.sl.isRegistered<ProfileAvatarStore>()) return;
      final saved = await di.sl<ProfileAvatarStore>().saveFromGallery(
        userId: widget.userId,
        sourcePath: picked.path,
      );
      if (!mounted) return;
      setState(() => _path = saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível atualizar a foto.')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drawer = PouDrawer3D.maybeOf(context);
    final path = drawer != null ? drawer.avatarPath : _path;
    final image = path == null
        ? const AssetImage('assets/header_avatar.jpg')
        : FileImage(File(path)) as ImageProvider;

    return Semantics(
      button: true,
      label: 'Abrir menu',
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('theme_selector'),
            onTap: _loading ? null : _openMenu,
            customBorder: const CircleBorder(),
            child: _Avatar(image: image, loading: _loading),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.image, required this.loading});

  final ImageProvider image;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        key: const Key('profile_avatar'),
        width: 40,
        height: 40,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(image: image, fit: BoxFit.cover),
            if (loading)
              const ColoredBox(
                color: Color(0x66000000),
                child: Center(
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
