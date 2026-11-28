import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_exceptions.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/rich_message_text.dart';
import '../../../../core/widgets/zapi_mascot.dart';
import '../../data/zapinho_ai_service.dart';

class _ZapinhoMessage {
  const _ZapinhoMessage({
    required this.id,
    required this.isUser,
    required this.text,
    this.sources = const [],
    this.usedSearch = false,
    this.isError = false,
  });

  final String id;
  final bool isUser;
  final String text;
  final List<ZapinhoSource> sources;
  final bool usedSearch;
  final bool isError;

  _ZapinhoMessage copyWith({
    String? text,
    List<ZapinhoSource>? sources,
    bool? usedSearch,
    bool? isError,
  }) {
    return _ZapinhoMessage(
      id: id,
      isUser: isUser,
      text: text ?? this.text,
      sources: sources ?? this.sources,
      usedSearch: usedSearch ?? this.usedSearch,
      isError: isError ?? this.isError,
    );
  }
}

const List<String> _kStarterPrompts = [
  'O que o Zapi tem de único?',
  'Me ajude a escrever uma resposta educada',
  'Resuma as novidades de tecnologia hoje',
  'Crie um roteiro rápido de viagem',
];

/// Tela de chat padrão com o assistente virtual Zapinho.
class ZapinhoChatScreen extends ConsumerStatefulWidget {
  const ZapinhoChatScreen({super.key});

  @override
  ConsumerState<ZapinhoChatScreen> createState() => _ZapinhoChatScreenState();
}

class _ZapinhoChatScreenState extends ConsumerState<ZapinhoChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  final List<_ZapinhoMessage> _messages = [];
  Timer? _typingRevealTimer;
  bool _isWaiting = false;
  bool _isSpeaking = false;
  bool _useWebSearch = true;
  String? _lastFailedPrompt;

  static const String _welcomeMessage =
      'Oi! Eu sou o Zapinho, seu assistente com IA no Zapi. Posso conversar, revisar textos, criar ideias ou pesquisar na web para você!';

  @override
  void dispose() {
    _typingRevealTimer?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _clearChat() {
    _typingRevealTimer?.cancel();
    setState(() {
      _messages.clear();
      _isWaiting = false;
      _isSpeaking = false;
      _lastFailedPrompt = null;
    });
  }

  Future<void> _sendMessage([String? overrideText]) async {
    final text = (overrideText ?? _textController.text).trim();
    if (text.isEmpty || _isWaiting || _isSpeaking) return;

    final isRetry =
        overrideText != null && _messages.isNotEmpty && _messages.last.isError;
    if (overrideText == null) {
      _textController.clear();
    }

    final history = _messages
        .where((m) => !m.isError && m.text.trim().isNotEmpty)
        .map(
          (m) => ZapinhoHistoryTurn(
            role: m.isUser ? 'user' : 'model',
            text: m.text,
          ),
        )
        .toList();

    final replyId = 'zapinho-${DateTime.now().microsecondsSinceEpoch}';

    setState(() {
      if (isRetry) {
        _messages.removeLast();
      } else {
        _messages.add(
          _ZapinhoMessage(
            id: 'user-${DateTime.now().microsecondsSinceEpoch}',
            isUser: true,
            text: text,
          ),
        );
      }
      _messages.add(
        _ZapinhoMessage(
          id: replyId,
          isUser: false,
          text: '',
        ),
      );
      _isWaiting = true;
      _isSpeaking = false;
      _lastFailedPrompt = text;
    });
    _scrollToBottom();

    try {
      final service = ref.read(zapinhoAiServiceProvider);
      final reply = await service.ask(
        message: text,
        history: history,
        useSearch: _useWebSearch,
        mode: _useWebSearch ? 'balanced' : 'fast',
      );
      if (!mounted) return;
      _lastFailedPrompt = null;
      _revealReplyWithSpeechAnimation(
        messageId: replyId,
        fullText: reply.text,
        sources: reply.sources,
        usedSearch: reply.usedSearch,
      );
    } on AppException catch (e) {
      if (!mounted) return;
      _setErrorReply(replyId, e.message);
    } catch (_) {
      if (!mounted) return;
      _setErrorReply(
        replyId,
        'Não foi possível falar com o Zapinho agora. Tente novamente.',
      );
    }
  }

  void _setErrorReply(String messageId, String errorText) {
    setState(() {
      _isWaiting = false;
      _isSpeaking = false;
      final index = _messages.indexWhere((m) => m.id == messageId);
      if (index != -1) {
        _messages[index] = _messages[index].copyWith(
          text: errorText,
          isError: true,
        );
      }
    });
    _scrollToBottom();
  }

  void _revealReplyWithSpeechAnimation({
    required String messageId,
    required String fullText,
    required List<ZapinhoSource> sources,
    required bool usedSearch,
  }) {
    _typingRevealTimer?.cancel();
    var cursor = 0;
    final step = (fullText.length / 26).ceil().clamp(3, 22);

    setState(() {
      _isWaiting = false;
      _isSpeaking = true;
    });

    _typingRevealTimer = Timer.periodic(
      const Duration(milliseconds: 30),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        cursor = (cursor + step).clamp(0, fullText.length);
        final done = cursor >= fullText.length;

        setState(() {
          final index = _messages.indexWhere((m) => m.id == messageId);
          if (index != -1) {
            _messages[index] = _messages[index].copyWith(
              text: fullText.substring(0, cursor),
              sources: done ? sources : const [],
              usedSearch: done && usedSearch,
            );
          }
          if (done) {
            _isSpeaking = false;
          }
        });
        _scrollToBottom();

        if (done) {
          timer.cancel();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = Theme.of(context).colorScheme.primary;
    final surfaceColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    final ZapiMascotMood headerMood;
    final String statusText;
    if (_isSpeaking) {
      headerMood = ZapiMascotMood.speaking;
      statusText = 'Respondendo...';
    } else if (_isWaiting) {
      headerMood = ZapiMascotMood.waiting;
      statusText = _useWebSearch ? 'Pesquisando na web...' : 'Pensando rápido...';
    } else if (_messages.isNotEmpty && _messages.last.isError) {
      headerMood = ZapiMascotMood.resting;
      statusText = 'Sem resposta no momento';
    } else {
      headerMood = ZapiMascotMood.happy;
      statusText = _useWebSearch ? 'IA com Pesquisa Web' : 'IA modo rápido';
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            ZapiMascot(
              mood: headerMood,
              size: 40,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Zapinho',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: secondaryText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              avatar: Icon(
                _useWebSearch ? Icons.public_rounded : Icons.bolt_rounded,
                size: 15,
                color: _useWebSearch ? accentColor : secondaryText,
              ),
              label: Text(
                _useWebSearch ? 'Web' : 'Rápido',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _useWebSearch ? accentColor : secondaryText,
                ),
              ),
              side: BorderSide(
                color: _useWebSearch
                    ? accentColor.withValues(alpha: 0.4)
                    : secondaryText.withValues(alpha: 0.25),
              ),
              backgroundColor: _useWebSearch
                  ? accentColor.withValues(alpha: 0.12)
                  : Colors.transparent,
              onPressed: (_isWaiting || _isSpeaking)
                  ? null
                  : () {
                      unawaited(HapticFeedback.selectionClick());
                      setState(() => _useWebSearch = !_useWebSearch);
                    },
            ),
          ),
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Nova conversa',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _clearChat,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ZapiMascotWithBubble(
                            mood: ZapiMascotMood.happy,
                            mascotSize: 128,
                            maxBubbleWidth: 310,
                            message: _welcomeMessage,
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: _kStarterPrompts.map((prompt) {
                              return ActionChip(
                                label: Text(
                                  prompt,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onPressed: () => _sendMessage(prompt),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    itemCount: _messages.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isLast = index == _messages.length - 1;
                      final ZapiMascotMood avatarMood;
                      if (msg.isError) {
                        avatarMood = ZapiMascotMood.resting;
                      } else if (isLast && _isSpeaking) {
                        avatarMood = ZapiMascotMood.speaking;
                      } else if (isLast && _isWaiting) {
                        avatarMood = ZapiMascotMood.waiting;
                      } else {
                        avatarMood = ZapiMascotMood.happy;
                      }

                      return Row(
                        mainAxisAlignment: msg.isUser
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!msg.isUser) ...[
                            ZapiMascot(
                              mood: avatarMood,
                              size: 36,
                              animate: isLast,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: msg.isUser
                                    ? accentColor
                                    : (msg.isError
                                        ? Theme.of(context)
                                            .colorScheme
                                            .error
                                            .withValues(alpha: 0.12)
                                        : surfaceColor),
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(18),
                                  topRight: const Radius.circular(18),
                                  bottomLeft:
                                      Radius.circular(msg.isUser ? 18 : 6),
                                  bottomRight:
                                      Radius.circular(msg.isUser ? 6 : 18),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!msg.isUser &&
                                      msg.text.isEmpty &&
                                      _isWaiting)
                                    Text(
                                      _useWebSearch
                                          ? 'Zapinho pesquisando...'
                                          : 'Zapinho pensando...',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: secondaryText,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    )
                                  else
                                    RichMessageText(
                                      text: msg.text,
                                      isDark: isDark,
                                      selectable: true,
                                      baseStyle: TextStyle(
                                        fontSize: 14.5,
                                        height: 1.4,
                                        color: msg.isUser
                                            ? Colors.white
                                            : (msg.isError
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .error
                                                : (isDark
                                                    ? AppColors.darkTextPrimary
                                                    : AppColors
                                                        .lightTextPrimary)),
                                      ),
                                    ),
                                  if (!msg.isUser &&
                                      !msg.isError &&
                                      msg.text.trim().isNotEmpty &&
                                      !(isLast && _isSpeaking)) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () async {
                                            await Clipboard.setData(
                                              ClipboardData(text: msg.text),
                                            );
                                            if (!context.mounted) return;
                                            ZapiToast.showInfo(
                                              context,
                                              'Resposta copiada.',
                                              bottomOffset: 80,
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 2,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.copy_rounded,
                                                  size: 13,
                                                  color: secondaryText,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Copiar',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: secondaryText,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (msg.usedSearch) ...[
                                          const SizedBox(width: 10),
                                          Icon(
                                            Icons.public_rounded,
                                            size: 13,
                                            color: accentColor,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            'Web',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: accentColor,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                  if (!msg.isUser &&
                                      msg.isError &&
                                      _lastFailedPrompt != null) ...[
                                    const SizedBox(height: 8),
                                    TextButton.icon(
                                      onPressed: () =>
                                          _sendMessage(_lastFailedPrompt),
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Tentar novamente'),
                                    ),
                                  ],
                                  if (!msg.isUser &&
                                      !msg.isError &&
                                      msg.sources.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      'Fontes encontradas',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: accentColor,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final src in msg.sources)
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            onTap: () async {
                                              await Clipboard.setData(
                                                ClipboardData(text: src.uri),
                                              );
                                              if (!context.mounted) return;
                                              ZapiToast.showInfo(
                                                context,
                                                'Link copiado.',
                                                bottomOffset: 80,
                                              );
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? AppColors.darkSurfaceAlt
                                                    : AppColors.lightSurfaceAlt,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                src.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              color: surfaceColor,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Pergunte qualquer coisa ao Zapinho...',
                        filled: true,
                        fillColor: isDark
                            ? AppColors.darkBackground
                            : AppColors.lightBackground,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: FilledButton(
                      onPressed: (_isWaiting || _isSpeaking)
                          ? null
                          : () => _sendMessage(),
                      style: FilledButton.styleFrom(
                        backgroundColor: accentColor,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ),
                      child: const Icon(Icons.send_rounded, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
