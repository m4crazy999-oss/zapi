import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_exceptions.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/rich_message_text.dart';
import '../../../../core/widgets/zapi_mascot.dart';
import '../../../assistant/data/zapinho_ai_service.dart';
import '../../domain/chat_message.dart';

enum ChatZapinhoAction {
  summarize,
  suggest,
  translate,
  explain,
}

Future<String?> showChatZapinhoSheet({
  required BuildContext context,
  required ChatZapinhoAction action,
  required List<ChatMessage> messages,
  required String myUid,
  required String peerName,
  ChatMessage? focusMessage,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ChatZapinhoSheet(
      action: action,
      messages: messages,
      myUid: myUid,
      peerName: peerName,
      focusMessage: focusMessage,
    ),
  );
}

class _ChatZapinhoSheet extends ConsumerStatefulWidget {
  const _ChatZapinhoSheet({
    required this.action,
    required this.messages,
    required this.myUid,
    required this.peerName,
    this.focusMessage,
  });

  final ChatZapinhoAction action;
  final List<ChatMessage> messages;
  final String myUid;
  final String peerName;
  final ChatMessage? focusMessage;

  @override
  ConsumerState<_ChatZapinhoSheet> createState() => _ChatZapinhoSheetState();
}

class _ChatZapinhoSheetState extends ConsumerState<_ChatZapinhoSheet> {
  bool _loading = true;
  String? _error;
  String? _textResult;
  List<String> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_runAction());
  }

  List<String> _buildRecentTranscript(int limit) {
    final relevant = widget.messages
        .where(
          (m) =>
              !m.deletedForEveryone &&
              !m.isViewOnce &&
              m.quotePreviewText.trim().isNotEmpty,
        )
        .take(limit)
        .toList()
        .reversed
        .toList();

    return relevant.map((m) {
      final author = m.senderId == widget.myUid ? 'Você' : widget.peerName;
      final content = m.text.trim().isNotEmpty ? m.text.trim() : m.quotePreviewText;
      return '$author: $content';
    }).toList();
  }

  Future<void> _runAction() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final service = ref.read(zapinhoAiServiceProvider);

    try {
      switch (widget.action) {
        case ChatZapinhoAction.summarize:
          final transcript = _buildRecentTranscript(30);
          final summary = await service.summarizeMessages(transcript);
          if (!mounted) return;
          setState(() {
            _textResult = summary;
            _loading = false;
          });
        case ChatZapinhoAction.suggest:
          final recent = _buildRecentTranscript(10);
          final replies = await service.suggestReplies(recent);
          if (!mounted) return;
          setState(() {
            _suggestions = replies;
            _loading = false;
          });
        case ChatZapinhoAction.translate:
          final targetText = widget.focusMessage?.text.trim() ?? '';
          if (targetText.isEmpty) {
            throw const AppException('Esta mensagem não possui texto para traduzir.');
          }
          final out = await service.translateOrExplain(
            text: targetText,
            explain: false,
          );
          if (!mounted) return;
          setState(() {
            _textResult = out;
            _loading = false;
          });
        case ChatZapinhoAction.explain:
          final targetText = widget.focusMessage?.text.trim() ?? '';
          if (targetText.isEmpty) {
            throw const AppException('Esta mensagem não possui texto para explicar.');
          }
          final out = await service.translateOrExplain(
            text: targetText,
            explain: true,
          );
          if (!mounted) return;
          setState(() {
            _textResult = out;
            _loading = false;
          });
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Não consegui falar com o Zapinho agora.';
        _loading = false;
      });
    }
  }

  String get _title {
    switch (widget.action) {
      case ChatZapinhoAction.summarize:
        return 'Resumo da conversa';
      case ChatZapinhoAction.suggest:
        return 'Sugestões de resposta';
      case ChatZapinhoAction.translate:
        return 'Tradução do Zapinho';
      case ChatZapinhoAction.explain:
        return 'Explicação do Zapinho';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ZapiMascot(
                    size: 40,
                    mood: _loading
                        ? ZapiMascotMood.thinking
                        : (_error != null
                            ? ZapiMascotMood.waiting
                            : ZapiMascotMood.excited),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _title,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        Text(
                          'Assistente Zapinho IA',
                          style: TextStyle(fontSize: 12, color: secondaryText),
                        ),
                      ],
                    ),
                  ),
                  if (!_loading)
                    IconButton(
                      tooltip: 'Gerar novamente',
                      onPressed: _runAction,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    children: [
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Zapinho está pensando...',
                        style: TextStyle(color: secondaryText, fontSize: 13.5),
                      ),
                    ],
                  ),
                )
              else if (_error != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .error
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _runAction,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Tentar novamente'),
                    ),
                  ],
                )
              else if (widget.action == ChatZapinhoAction.suggest) ...[
                Text(
                  'Toque em uma sugestão para colocar no campo de mensagem:',
                  style: TextStyle(fontSize: 12.5, color: secondaryText),
                ),
                const SizedBox(height: 10),
                for (final suggestion in _suggestions) ...[
                  Material(
                    color: isDark
                        ? AppColors.darkSurfaceAlt
                        : AppColors.lightSurfaceAlt,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(context, suggestion),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                suggestion,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: AppColors.emerald,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ] else if (_textResult != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceAlt
                        : AppColors.lightSurfaceAlt,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: RichMessageText(
                    text: _textResult!,
                    isDark: isDark,
                    selectable: true,
                    baseStyle: TextStyle(
                      fontSize: 14.5,
                      height: 1.42,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _textResult!),
                        );
                        unawaited(HapticFeedback.selectionClick());
                        if (!context.mounted) return;
                        ZapiToast.showInfo(
                          context,
                          'Texto copiado.',
                          bottomOffset: 80,
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copiar'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
