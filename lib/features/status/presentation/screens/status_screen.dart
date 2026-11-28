import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/shimmer_skeleton.dart';
import '../../../../core/widgets/zapi_avatar.dart';
import '../../../../core/widgets/zapi_mascot.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../domain/status_item.dart';
import '../providers/status_providers.dart';
import 'create_status_screen.dart';
import 'status_privacy_screen.dart';
import 'status_viewer_screen.dart';

class StatusScreen extends ConsumerWidget {
  const StatusScreen({super.key});

  String _formatUpdatedTime(DateTime time) {
    final day = DateFormatter.formatDaySeparator(time).toLowerCase();
    return '$day às ${DateFormatter.formatTime(time)}';
  }

  void _openCreateStatus(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const CreateStatusScreen(),
      ),
    );
  }

  void _openPrivacy(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const StatusPrivacyScreen(),
      ),
    );
  }

  void _openMyStatuses(
    BuildContext context, {
    required String displayName,
    required String username,
    required String? photoBase64,
    required List<StatusItem> myStatuses,
    required String uid,
  }) {
    if (myStatuses.isEmpty) {
      _openCreateStatus(context);
      return;
    }

    final myGroup = ContactStatusGroup(
      ownerUid: uid,
      displayName: displayName,
      username: username,
      photoBase64: photoBase64,
      statuses: myStatuses,
      hasUnviewed: false,
    );

    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StatusViewerScreen(
          groups: [myGroup],
          initialGroupIndex: 0,
          isMine: true,
        ),
      ),
    );
  }

  void _openContactStatuses(
    BuildContext context, {
    required List<ContactStatusGroup> groups,
    required int initialIndex,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StatusViewerScreen(
          groups: groups,
          initialGroupIndex: initialIndex,
          isMine: false,
        ),
      ),
    );
  }

  Future<void> _showMuteSheet(
    BuildContext context,
    WidgetRef ref,
    ContactStatusGroup group,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  group.isMuted
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_rounded,
                ),
                title: Text(
                  group.isMuted ? 'Reativar status' : 'Silenciar status',
                ),
                subtitle: Text(
                  group.isMuted
                      ? 'As atualizações de ${group.displayName} voltam para o topo na ordem normal.'
                      : 'As atualizações de ${group.displayName} ficam recolhidas no final da lista.',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  ref.read(chatPreferencesProvider.notifier).setStatusMuted(
                        group.ownerUid,
                        !group.isMuted,
                      );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentUserProfileProvider).value;
    final myStatuses = ref.watch(myStatusesProvider);
    final groupsAsync = ref.watch(unifiedStatusGroupsProvider);
    final prefs = ref.watch(chatPreferencesProvider);
    final secondaryText = AppColors.textSecondary(context);
    final borderColor = AppColors.border(context);
    final accentColor = AppColors.accentOf(context);

    final displayName = profile?.displayName ?? 'Meu status';
    final myLatest = myStatuses.isNotEmpty ? myStatuses.last : null;
    final groups = groupsAsync.value ?? const <ContactStatusGroup>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Status',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Novo status',
            onPressed: () => _openCreateStatus(context),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: [
          // Barra horizontal no topo (Meu status + contatos ativos)
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              itemCount: 1 + groups.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return SizedBox(
                    width: 68,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadii.field),
                      onTap: () => _openMyStatuses(
                        context,
                        displayName: displayName,
                        username: profile?.username ?? '',
                        photoBase64: profile?.photoBase64,
                        myStatuses: myStatuses,
                        uid: profile?.uid ?? '',
                      ),
                      onLongPress: () => _openCreateStatus(context),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              _StatusRingAvatar(
                                displayName: displayName,
                                photoBase64: profile?.photoBase64,
                                photoUrl: profile?.photoUrl,
                                segmentsViewed: [
                                  for (var i = 0; i < myStatuses.length; i++)
                                    false,
                                ],
                                accentColor: accentColor,
                                avatarRadius: 24,
                              ),
                              if (myStatuses.isEmpty)
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: accentColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.background(context),
                                        width: 2,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.add_rounded,
                                      size: 14,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Meu status',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final group = groups[index - 1];
                return SizedBox(
                  width: 68,
                  child: Opacity(
                    opacity: group.isMuted ? 0.55 : 1.0,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadii.field),
                      onTap: () => _openContactStatuses(
                        context,
                        groups: groups,
                        initialIndex: index - 1,
                      ),
                      onLongPress: () => _showMuteSheet(context, ref, group),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _StatusRingAvatar(
                            displayName: group.displayName,
                            photoBase64: group.photoBase64,
                            segmentsViewed: [
                              for (final s in group.statuses)
                                group.isMuted || prefs.isStatusViewed(s.id),
                            ],
                            accentColor: accentColor,
                            avatarRadius: 24,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            group.displayName.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Divider(height: 1, color: borderColor),

          // Linha do Meu status + atalho de privacidade
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xs,
            ),
            title: Text(
              myLatest != null
                  ? '${myStatuses.length} status ${myStatuses.length == 1 ? 'ativo' : 'ativos'}'
                  : 'Nenhum status ativo',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              myLatest != null
                  ? 'Atualizado ${_formatUpdatedTime(myLatest.createdAt)}'
                  : 'Toque em + para publicar texto, foto ou vídeo',
              style: TextStyle(fontSize: 12, color: secondaryText),
            ),
            trailing: TextButton(
              onPressed: () => _openPrivacy(context),
              child: const Text('Privacidade'),
            ),
            onTap: () => _openMyStatuses(
              context,
              displayName: displayName,
              username: profile?.username ?? '',
              photoBase64: profile?.photoBase64,
              myStatuses: myStatuses,
              uid: profile?.uid ?? '',
            ),
          ),
          Divider(height: 1, color: borderColor),

          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text(
              'Atualizações',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: secondaryText,
              ),
            ),
          ),

          groupsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: ZapiListSkeleton(showTimestamp: false, itemCount: 4),
            ),
            error: (_, __) => const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(
                child: ZapiMascotWithBubble(
                  mood: ZapiMascotMood.waiting,
                  mascotSize: 88,
                  message: 'Ops! Não consegui carregar os status agora.',
                ),
              ),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.xl,
                    vertical: 40,
                  ),
                  child: Center(
                    child: ZapiMascotWithBubble(
                      mood: ZapiMascotMood.resting,
                      mascotSize: 96,
                      message:
                          'Tudo tranquilo! Quando seus contatos postarem um status, ele aparece aqui por 24h.',
                    ),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    Opacity(
                      opacity: items[i].isMuted ? 0.6 : 1.0,
                      child: _StatusContactTile(
                        group: items[i],
                        segmentsViewed: [
                          for (final s in items[i].statuses)
                            items[i].isMuted || prefs.isStatusViewed(s.id),
                        ],
                        accentColor: accentColor,
                        timeLabel: _formatUpdatedTime(items[i].latest.createdAt),
                        secondaryText: secondaryText,
                        onTap: () => _openContactStatuses(
                          context,
                          groups: items,
                          initialIndex: i,
                        ),
                        onLongPress: () => _showMuteSheet(
                          context,
                          ref,
                          items[i],
                        ),
                      ),
                    ),
                    if (i < items.length - 1)
                      Divider(indent: 84, height: 1, color: borderColor),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatusContactTile extends StatelessWidget {
  const _StatusContactTile({
    required this.group,
    required this.segmentsViewed,
    required this.accentColor,
    required this.timeLabel,
    required this.secondaryText,
    required this.onTap,
    required this.onLongPress,
  });

  final ContactStatusGroup group;
  final List<bool> segmentsViewed;
  final Color accentColor;
  final String timeLabel;
  final Color secondaryText;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final count = group.statuses.length;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: _StatusRingAvatar(
        displayName: group.displayName,
        photoBase64: group.photoBase64,
        segmentsViewed: segmentsViewed,
        accentColor: accentColor,
      ),
      title: Text(
        group.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      ),
      subtitle: Text(
        count > 1 ? '$count atualizações · $timeLabel' : timeLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: secondaryText),
      ),
      trailing: group.isMuted
          ? Icon(
              Icons.notifications_off_rounded,
              size: 16,
              color: secondaryText,
            )
          : null,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

class _StatusRingAvatar extends StatelessWidget {
  const _StatusRingAvatar({
    required this.displayName,
    this.photoBase64,
    this.photoUrl,
    required this.segmentsViewed,
    required this.accentColor,
    this.avatarRadius = 24,
  });

  final String displayName;
  final String? photoBase64;
  final String? photoUrl;
  final List<bool> segmentsViewed;
  final Color accentColor;
  final double avatarRadius;

  @override
  Widget build(BuildContext context) {
    final avatar = ZapiAvatar(
      displayName: displayName,
      photoBase64: photoBase64,
      photoUrl: photoUrl,
      radius: avatarRadius,
    );

    if (segmentsViewed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(4.5),
        child: avatar,
      );
    }

    final viewedColor = AppColors.border(context);

    return CustomPaint(
      painter: _StatusSegmentedRingPainter(
        segmentsViewed: segmentsViewed,
        unviewedColor: accentColor,
        viewedColor: viewedColor,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4.5),
        child: avatar,
      ),
    );
  }
}

class _StatusSegmentedRingPainter extends CustomPainter {
  const _StatusSegmentedRingPainter({
    required this.segmentsViewed,
    required this.unviewedColor,
    required this.viewedColor,
  });

  final List<bool> segmentsViewed;
  final Color unviewedColor;
  final Color viewedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final count = segmentsViewed.length;
    if (count == 0) return;

    const strokeWidth = 2.4;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(strokeWidth / 2);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    if (count == 1) {
      paint.color = segmentsViewed.first ? viewedColor : unviewedColor;
      canvas.drawArc(arcRect, 0, math.pi * 2, false, paint);
      return;
    }

    final gap = count > 8 ? 0.14 : 0.18;
    final totalSweep = math.pi * 2;
    final segmentSweep = (totalSweep - count * gap) / count;
    var startAngle = -math.pi / 2 + gap / 2;

    for (var i = 0; i < count; i++) {
      paint.color = segmentsViewed[i] ? viewedColor : unviewedColor;
      canvas.drawArc(arcRect, startAngle, segmentSweep, false, paint);
      startAngle += segmentSweep + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _StatusSegmentedRingPainter oldDelegate) {
    if (oldDelegate.unviewedColor != unviewedColor ||
        oldDelegate.viewedColor != viewedColor ||
        oldDelegate.segmentsViewed.length != segmentsViewed.length) {
      return true;
    }
    for (var i = 0; i < segmentsViewed.length; i++) {
      if (oldDelegate.segmentsViewed[i] != segmentsViewed[i]) return true;
    }
    return false;
  }
}
