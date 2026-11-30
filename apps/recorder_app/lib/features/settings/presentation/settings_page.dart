import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_recorder/rec_recorder.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../app/providers.dart';
import '../../../l10n/strings_ext.dart';
import '../../../shared/debug_overlay.dart';
import '../../../shared/recording_settings.dart';

/// 后续改为从 package_info 读取。
const _appVersion = '0.1.0';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final operatorName = ref.watch(operatorNameProvider);
    final settings = ref.watch(recordingSettingsProvider);
    final notifier = ref.read(recordingSettingsProvider.notifier);
    const gap = SizedBox(height: AppSpacing.lg);
    return Scaffold(
      appBar: AppBar(title: Text(s.navSettings)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          RecPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RecGroupedList(
                  title: s.settingsOperator,
                  children: [
                    RecListTile(
                      title: s.settingsOperatorName,
                      leading: const RecIconBadge(icon: Icons.badge_outlined),
                      trailing: _ValueText(operatorName),
                      onTap: () => _editOperator(context, ref, operatorName),
                    ),
                  ],
                ),
                gap,
                RecGroupedList(
                  title: s.settingsRecording,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.settingsQuality, style: AppTextStyles.label),
                          const SizedBox(height: AppSpacing.sm),
                          RecSegmented<VideoQuality>(
                            segments: [
                              RecSegment(value: VideoQuality.p720, label: s.quality720),
                              RecSegment(value: VideoQuality.p1080, label: s.quality1080),
                            ],
                            value: settings.quality,
                            onChanged: notifier.setQuality,
                          ),
                        ],
                      ),
                    ),
                    RecListTile(
                      title: s.settingsIdleTimeout,
                      leading: const RecIconBadge(icon: Icons.timer_outlined),
                      trailing: PopupMenuButton<int>(
                        initialValue: settings.idleTimeoutMinutes,
                        onSelected: notifier.setIdleTimeout,
                        itemBuilder: (_) => [
                          for (final m in RecordingSettings.idleTimeoutOptions)
                            PopupMenuItem(value: m, child: Text(s.minutes(m))),
                        ],
                        child: _ValueText(s.minutes(settings.idleTimeoutMinutes)),
                      ),
                    ),
                  ],
                ),
                gap,
                RecGroupedList(
                  title: s.settingsStorage,
                  children: [
                    _ComingSoonTile(icon: Icons.computer_outlined, title: s.settingsLanBackup),
                    _ComingSoonTile(icon: Icons.cloud_outlined, title: s.settingsCloudDrive),
                    _ComingSoonTile(icon: Icons.cleaning_services_outlined, title: s.settingsAutoClean),
                  ],
                ),
                gap,
                RecGroupedList(
                  title: s.settingsDebug,
                  children: [
                    SwitchListTile(
                      value: ref.watch(debugOverlayProvider),
                      onChanged: (v) {
                        ref.read(debugOverlayProvider.notifier).toggle(v);
                        final recorder = ref.read(recorderProvider);
                        if (recorder is PlatformRecorder) {
                          recorder.setDebugOverlay(v);
                        }
                      },
                      title: Text(s.settingsDebugOverlay),
                      subtitle: Text(s.settingsDebugOverlayDesc),
                    ),
                  ],
                ),
                gap,
                RecGroupedList(
                  title: s.settingsEvidence,
                  children: [
                    RecListTile(
                      title: s.settingsFingerprint,
                      subtitle: Text(s.settingsFingerprintDesc),
                      leading: const RecIconBadge(
                        icon: Icons.fingerprint_rounded,
                        tone: RecTone.success,
                      ),
                      trailing: RecTag(label: s.enabled, tone: RecTone.success),
                    ),
                  ],
                ),
                gap,
                RecGroupedList(
                  title: s.settingsAbout,
                  children: [
                    RecListTile(
                      title: s.settingsVersion,
                      leading: const RecIconBadge(icon: Icons.info_outline_rounded),
                      trailing: const _ValueText(_appVersion),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editOperator(BuildContext context, WidgetRef ref, String current) async {
    final s = context.s;
    final name = await showRecTextInputDialog(
      context,
      title: s.editOperatorTitle,
      initialValue: current,
      confirmLabel: s.confirm,
      cancelLabel: s.cancel,
    );
    if (name != null) {
      await ref.read(operatorNameProvider.notifier).rename(name);
    }
  }
}

class _ValueText extends StatelessWidget {
  const _ValueText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: AppTextStyles.label.copyWith(color: context.colors.textSecondary),
      );
}

class _ComingSoonTile extends StatelessWidget {
  const _ComingSoonTile({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => RecListTile(
        title: title,
        leading: RecIconBadge(icon: icon),
        trailing: RecTag(label: context.s.comingSoon),
      );
}
