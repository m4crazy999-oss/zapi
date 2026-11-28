import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/app_exceptions.dart';
import '../../auth/presentation/providers/auth_providers.dart';

class ZapinhoSource {
  const ZapinhoSource({
    required this.title,
    required this.uri,
  });

  final String title;
  final String uri;
}

class ZapinhoReply {
  const ZapinhoReply({
    required this.text,
    this.sources = const [],
    this.usedSearch = false,
  });

  final String text;
  final List<ZapinhoSource> sources;
  final bool usedSearch;
}

class ZapinhoHistoryTurn {
  const ZapinhoHistoryTurn({
    required this.role,
    required this.text,
  });

  final String role;
  final String text;

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
      };
}

class ZapinhoAiService {
  ZapinhoAiService({
    Dio? dio,
    FirebaseFirestore? firestore,
  })  : _firestore = firestore,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 25),
                receiveTimeout: const Duration(seconds: 45),
                sendTimeout: const Duration(seconds: 20),
                responseType: ResponseType.plain,
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                  'X-Zapi-Client': 'zapi-android',
                },
              ),
            );

  static const String _defaultEndpointUrl = String.fromEnvironment(
    'ZAPI_AI_URL',
    defaultValue:
        'https://ais-pre-exnkwamqko3n4olq4l4fq6-13942783907.us-west2.run.app/api/mascot-chat',
  );

  final Dio _dio;
  final FirebaseFirestore? _firestore;

  String? _cachedRemoteEndpoint;
  DateTime? _endpointCacheExpiry;

  Future<String> _resolveEndpointUrl() async {
    final now = DateTime.now();
    if (_cachedRemoteEndpoint != null &&
        _endpointCacheExpiry != null &&
        now.isBefore(_endpointCacheExpiry!)) {
      return _cachedRemoteEndpoint!;
    }

    final firestore = _firestore;
    if (firestore == null) return _defaultEndpointUrl;

    try {
      final doc = await firestore
          .collection(AppConstants.appConfigCollection)
          .doc(AppConstants.assistantConfigDoc)
          .get()
          .timeout(const Duration(seconds: 3));
      final remote = (doc.data()?['endpointUrl'] as String?)?.trim() ?? '';
      if (remote.startsWith('https://') && remote.length <= 280) {
        _cachedRemoteEndpoint = remote;
        _endpointCacheExpiry = now.add(const Duration(minutes: 10));
        return remote;
      }
    } catch (_) {
      // Silencioso: usa o endpoint padrão compilado se a config remota não existir.
    }

    _cachedRemoteEndpoint = _defaultEndpointUrl;
    _endpointCacheExpiry = now.add(const Duration(minutes: 5));
    return _defaultEndpointUrl;
  }

  Map<String, dynamic>? _decodeJsonObject(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<ZapinhoReply> ask({
    required String message,
    required List<ZapinhoHistoryTurn> history,
    bool useSearch = true,
    String mode = 'balanced',
    String task = 'chat',
  }) async {
    final endpoint = await _resolveEndpointUrl();

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _dio.post<String>(
          endpoint,
          data: jsonEncode({
            'message': message,
            'history': history.map((h) => h.toJson()).toList(),
            'stream': false,
            'useSearch': useSearch,
            'mode': mode,
            'task': task,
          }),
        );

        final data = _decodeJsonObject(response.data);
        if (data == null) {
          throw const AppException(
            'O assistente retornou uma resposta inesperada. Tente novamente.',
          );
        }

        final errorMsg = (data['error'] as String?)?.trim();
        if (errorMsg != null && errorMsg.isNotEmpty) {
          throw AppException(errorMsg);
        }

        final text = (data['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) {
          throw const AppException(
            'Não consegui formular uma resposta desta vez. Tente perguntar de outro jeito.',
          );
        }

        final rawSources = data['sources'];
        final sources = <ZapinhoSource>[];
        if (rawSources is List) {
          for (final item in rawSources) {
            if (item is Map) {
              final uri = (item['uri'] as String?)?.trim() ?? '';
              final title = (item['title'] as String?)?.trim() ?? '';
              if (uri.isNotEmpty) {
                sources.add(
                  ZapinhoSource(
                    title: title.isNotEmpty ? title : uri,
                    uri: uri,
                  ),
                );
              }
            }
          }
        }

        final usedSearch = data['usedSearch'] == true;
        return ZapinhoReply(
          text: text,
          sources: sources,
          usedSearch: usedSearch,
        );
      } on DioException catch (e) {
        final statusCode = e.response?.statusCode ?? 0;
        final isTransient = statusCode == 429 ||
            statusCode >= 500 ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout;

        if (attempt == 0 && isTransient) {
          await Future<void>.delayed(const Duration(milliseconds: 750));
          continue;
        }

        final serverData = _decodeJsonObject(e.response?.data);
        final serverError = (serverData?['error'] as String?)?.trim();
        if (serverError != null && serverError.isNotEmpty) {
          throw AppException(serverError);
        }

        if (statusCode == 429) {
          throw const AppException(
            'Muitas perguntas seguidas para o Zapinho. Aguarde alguns segundos e tente novamente.',
          );
        }

        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.connectionError) {
          throw const AppException(
            'Sem conexão com o assistente no momento. Verifique sua internet e tente novamente.',
          );
        }

        throw AppException(
          statusCode > 0
              ? 'Não foi possível falar com o Zapinho agora (erro $statusCode).'
              : 'Não foi possível falar com o Zapinho agora. Tente novamente em instantes.',
        );
      } on AppException {
        rethrow;
      } catch (_) {
        throw const AppException(
          'Algo deu errado ao falar com o Zapinho. Tente novamente.',
        );
      }
    }

    throw const AppException(
      'Não foi possível falar com o Zapinho agora. Tente novamente em instantes.',
    );
  }

  Future<String> summarizeMessages(List<String> formattedMessages) async {
    if (formattedMessages.isEmpty) {
      throw const AppException('Não há mensagens suficientes para resumir.');
    }
    final transcript = formattedMessages.join('\n');
    final reply = await ask(
      message:
          'Resuma em tópicos curtos os pontos principais e pendências desta conversa:\n\n$transcript',
      history: const [],
      useSearch: false,
      mode: 'fast',
      task: 'summarize',
    );
    return reply.text;
  }

  Future<List<String>> suggestReplies(List<String> recentTurns) async {
    if (recentTurns.isEmpty) {
      return const [
        'Oi! Tudo certo por aí?',
        'Já já eu vejo isso com calma!',
        'Combinado, pode deixar comigo.',
      ];
    }
    final contextText = recentTurns.join('\n');
    final reply = await ask(
      message:
          'Com base nestas últimas mensagens da conversa, sugira 3 respostas naturais e curtas para eu enviar agora (uma por linha, sem numeração):\n\n$contextText',
      history: const [],
      useSearch: false,
      mode: 'fast',
      task: 'suggest',
    );

    final suggestions = reply.text
        .split('\n')
        .map((line) => line.replaceFirst(RegExp(r'^[-*•\d.)\s]+'), '').trim())
        .where((line) => line.isNotEmpty)
        .take(3)
        .toList();

    return suggestions.isEmpty ? [reply.text.trim()] : suggestions;
  }

  Future<String> translateOrExplain({
    required String text,
    bool explain = false,
  }) async {
    final reply = await ask(
      message: explain
          ? 'Explique de forma clara e direta o significado ou contexto desta mensagem:\n\n"$text"'
          : 'Traduza naturalmente para português do Brasil (ou para inglês se já estiver em português):\n\n"$text"',
      history: const [],
      useSearch: false,
      mode: 'fast',
      task: explain ? 'explain' : 'translate',
    );
    return reply.text;
  }
}

final zapinhoAiServiceProvider = Provider<ZapinhoAiService>((ref) {
  return ZapinhoAiService(
    firestore: ref.watch(firebaseFirestoreProvider),
  );
});
