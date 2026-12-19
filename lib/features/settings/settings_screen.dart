import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../core/app_audio.dart';
import '../../main.dart' show appName, appVersion;
import '../../shared/app_logo.dart';
import '../legal/legal_content.dart';
import '../legal/legal_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.storeOf(context);
    final t = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xl,
              Space.lg,
              Space.xxl,
            ),
            children: [
              Text('Settings', style: t.headlineMedium),
              const SizedBox(height: Space.lg),
              const _PromiseCard(),
              const _Group('Sound'),
              _Card(
                children: [
                  SwitchListTile(
                    title: const Text('Sound effects'),
                    subtitle: const Text('Taps, moves and wins'),
                    secondary: const Icon(Icons.volume_up_outlined),
                    value: store.soundOn,
                    onChanged: (v) async {
                      await store.setSound(v);
                      // Let the player hear what they just turned on.
                      if (v) AppAudio.instance.play(Sound.good);
                    },
                  ),
                  const _Divider(),
                  SwitchListTile(
                    title: const Text('Background music'),
                    subtitle: const Text('A calm loop while you play'),
                    secondary: const Icon(Icons.music_note_outlined),
                    value: store.musicOn,
                    onChanged: store.setMusic,
                  ),
                  const _Divider(),
                  SwitchListTile(
                    title: const Text('Haptic feedback'),
                    subtitle: const Text('Gentle vibration on taps'),
                    secondary: const Icon(Icons.vibration_rounded),
                    value: store.hapticsOn,
                    onChanged: store.setHaptics,
                  ),
                ],
              ),
              const _Group('Appearance'),
              _Card(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.palette_outlined,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(width: Space.lg),
                            Text('Theme', style: t.titleMedium),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<String>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: 'dark',
                                icon: Icon(Icons.dark_mode_outlined),
                                label: Text('Dark'),
                              ),
                              ButtonSegment(
                                value: 'light',
                                icon: Icon(Icons.light_mode_outlined),
                                label: Text('Light'),
                              ),
                              ButtonSegment(
                                value: 'system',
                                icon: Icon(Icons.brightness_auto_outlined),
                                label: Text('System'),
                              ),
                            ],
                            selected: {store.themeMode},
                            onSelectionChanged: (s) =>
                                store.setThemeMode(s.first),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const _Group('Your data'),
              _Card(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.error,
                    ),
                    title: Text(
                      'Reset all progress',
                      style: TextStyle(color: AppColors.error),
                    ),
                    subtitle: const Text(
                      'Scores, saved games, favorites and settings',
                    ),
                    onTap: () => _confirmReset(context),
                  ),
                ],
              ),
              const _Group('Legal'),
              _Card(
                children: [
                  _Link(
                    icon: Icons.shield_outlined,
                    title: privacyPolicy.title,
                    onTap: () =>
                        Navigator.of(context)
                            .push(LegalScreen.route(privacyPolicy)),
                  ),
                  const _Divider(),
                  _Link(
                    icon: Icons.description_outlined,
                    title: termsOfService.title,
                    onTap: () =>
                        Navigator.of(context)
                            .push(LegalScreen.route(termsOfService)),
                  ),
                ],
              ),
              const _Group('About'),
              _Card(
                children: [
                  _Link(
                    icon: Icons.info_outline_rounded,
                    title: 'About $appName',
                    onTap: () => showAboutDialog(
                      context: context,
                      applicationName: appName,
                      applicationVersion: appVersion,
                      applicationIcon: const AppLogo(size: 48),
                      children: const [
                        Text(
                          'A collection of classic and original games that '
                          'work fully offline. No ads, no accounts, no '
                          'tracking.',
                        ),
                      ],
                    ),
                  ),
                  const _Divider(),
                  const ListTile(
                    leading: Icon(Icons.mail_outline_rounded),
                    title: Text('Contact'),
                    subtitle: SelectableText(kSupportEmail),
                  ),
                  const _Divider(),
                  const ListTile(
                    leading: Icon(Icons.tag_rounded),
                    title: Text('Version'),
                    trailing: Text(appVersion),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Reset all progress?'),
        content: const Text(
          'This deletes every best score, saved game, favorite and setting on '
          'this device. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.resetAll();
    messenger.showSnackBar(
      const SnackBar(content: Text('All progress was reset')),
    );
  }
}

/// The app's privacy promise, stated where people look for it.
class _PromiseCard extends StatelessWidget {
  const _PromiseCard();

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppColors.gold),
        const SizedBox(width: Space.xs),
        Text(
          text,
          style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.emerald.withValues(alpha: 0.2), AppColors.card],
        ),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppLogo(size: 40),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  'Private by design',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Text(
            'Everything stays on this device. Nothing is collected or sent '
            'anywhere.',
            style: TextStyle(color: AppColors.textMuted, height: 1.45),
          ),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.lg,
            runSpacing: Space.sm,
            children: [
              chip(Icons.wifi_off_rounded, 'Works offline'),
              chip(Icons.block_rounded, 'No ads'),
              chip(Icons.person_off_outlined, 'No accounts'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, indent: 56, color: AppColors.outline);
}

class _Group extends StatelessWidget {
  const _Group(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.xs, Space.xl, 0, Space.sm),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: AppColors.textMuted, letterSpacing: 1.2),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.card,
    borderRadius: BorderRadius.circular(Radii.lg),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}
