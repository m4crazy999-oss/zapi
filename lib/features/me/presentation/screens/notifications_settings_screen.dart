import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/theme/app_colors.dart';

class NotificationsSettingsScreen extends ConsumerWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatPrefs = ref.watch(chatPreferencesProvider);
    final prefsNotifier = ref.read(chatPreferencesProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Notificações')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.volume_up_rounded),
                      title: const Text('Som nas notificações'),
                      subtitle: const Text(
                        'Tocar som ao receber novas mensagens',
                      ),
                      value: chatPrefs.notifSoundEnabled,
                      onChanged: prefsNotifier.setNotificationSound,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.vibration_rounded),
                      title: const Text('Vibração'),
                      subtitle: const Text(
                        'Vibrar ao receber novas mensagens',
                      ),
                      value: chatPrefs.notifVibrationEnabled,
                      onChanged: prefsNotifier.setNotificationVibration,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.visibility_off_rounded),
                      title: const Text('Ocultar conteúdo nas notificações'),
                      subtitle: const Text(
                        'Exibe apenas o nome de quem enviou na tela bloqueada.',
                      ),
                      value: chatPrefs.notifHidePreview,
                      onChanged: prefsNotifier.setNotificationHidePreview,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
