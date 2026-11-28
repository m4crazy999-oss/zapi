import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_exceptions.dart';
import '../../../../core/utils/chat_id_helper.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/shimmer_skeleton.dart';
import '../../../../core/widgets/zapi_avatar.dart';
import '../../../../core/widgets/zapi_mascot.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/app_contact.dart';
import '../providers/contacts_providers.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _searchController = TextEditingController();
  bool _isSearching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        ref.read(contactsSearchQueryProvider.notifier).setQuery('');
      }
    });
  }

  void _openChat(AppContact contact) {
    final myUid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (myUid == null) return;
    final chatId = ChatIdHelper.buildDirectChatId(myUid, contact.contactUid);
    context.push('/chats/$chatId');
  }

  Future<void> _openPeerProfile(AppContact contact) async {
    final myUid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (myUid == null) return;
    final chatId = ChatIdHelper.buildDirectChatId(myUid, contact.contactUid);
    final action = await context.push<String>('/chats/$chatId/profile');
    if (action == 'open_chat' && mounted) {
      unawaited(context.push('/chats/$chatId'));
    }
  }

  Future<void> _toggleFavorite(AppContact contact) async {
    try {
      await ref.read(contactsControllerProvider.notifier).setFavorite(
            contactUid: contact.contactUid,
            isFavorite: !contact.isFavorite,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    }
  }

  String _sectionLetterFor(AppContact contact) {
    final trimmed = contact.effectiveName.trim();
    if (trimmed.isEmpty) return '#';
    final first = trimmed.substring(0, 1).toUpperCase();
    return RegExp(r'[A-ZÀ-ÖØ-Ý]').hasMatch(first) ? first : '#';
  }

  @override
  Widget build(BuildContext context) {
    final contactsAsync = ref.watch(filteredContactsProvider);
    final query = ref.watch(contactsSearchQueryProvider);
    final secondaryText = AppColors.textSecondary(context);
    final borderColor = AppColors.border(context);

    return PopScope(
      canPop: !_isSearching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSearching) {
          _toggleSearch();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _isSearching
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: _toggleSearch,
                )
              : null,
          title: _isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => ref
                      .read(contactsSearchQueryProvider.notifier)
                      .setQuery(value),
                  decoration: InputDecoration(
                    hintText: 'Buscar por nome ou @usuário...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () {
                              _searchController.clear();
                              ref
                                  .read(contactsSearchQueryProvider.notifier)
                                  .setQuery('');
                            },
                          )
                        : null,
                  ),
                )
              : const Text(
                  'Contatos',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                ),
          actions: [
            if (!_isSearching) ...[
              IconButton(
                tooltip: 'Pesquisar contatos',
                icon: const Icon(Icons.search_rounded),
                onPressed: _toggleSearch,
              ),
              IconButton(
                tooltip: 'Adicionar contato',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => context.push('/contacts/add'),
              ),
            ],
          ],
        ),
        body: contactsAsync.when(
          loading: () => const ZapiListSkeleton(showTimestamp: false),
          error: (_, __) => const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: ZapiMascotWithBubble(
                mood: ZapiMascotMood.waiting,
                mascotSize: 88,
                message: 'Ops! Não consegui carregar seus contatos agora.',
              ),
            ),
          ),
          data: (contacts) {
            if (contacts.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ZapiMascotWithBubble(
                        mood: query.isNotEmpty
                            ? ZapiMascotMood.excited
                            : ZapiMascotMood.waiting,
                        mascotSize: 96,
                        message: query.isNotEmpty
                            ? 'Nenhum contato combina com "$query".'
                            : 'Sua lista está vazia! Toque em + para adicionar alguém.',
                      ),
                      if (query.isEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton.icon(
                          onPressed: () => context.push('/contacts/add'),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Adicionar contato'),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            final sorted = [...contacts]..sort(
                (a, b) => a.effectiveName
                    .toLowerCase()
                    .compareTo(b.effectiveName.toLowerCase()),
              );

            final rows = <({String? header, AppContact? contact, bool divider})>[];
            String? lastLetter;
            for (var i = 0; i < sorted.length; i++) {
              final contact = sorted[i];
              final letter = _sectionLetterFor(contact);
              if (letter != lastLetter) {
                rows.add((header: letter, contact: null, divider: false));
                lastLetter = letter;
              }
              final nextLetter = i + 1 < sorted.length
                  ? _sectionLetterFor(sorted[i + 1])
                  : null;
              rows.add((
                header: null,
                contact: contact,
                divider: nextLetter == letter,
              ));
            }

            return ListView.builder(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final entry = rows[index];
                if (entry.header != null) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.xs,
                    ),
                    child: Text(
                      entry.header!,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: secondaryText,
                      ),
                    ),
                  );
                }

                final contact = entry.contact!;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xs,
                      ),
                      leading: ZapiAvatar(
                        displayName: contact.effectiveName,
                        photoBase64: contact.photoBase64,
                        photoUrl: contact.photoUrl,
                        radius: 24,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              contact.effectiveName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '@${contact.username}',
                            style: TextStyle(
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        contact.about.trim().isNotEmpty
                            ? contact.about
                            : 'Sem recado',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: secondaryText, fontSize: 12),
                      ),
                      trailing: IconButton(
                        tooltip: contact.isFavorite
                            ? 'Remover dos favoritos'
                            : 'Marcar como favorito',
                        onPressed: () => _toggleFavorite(contact),
                        icon: Icon(
                          contact.isFavorite
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: contact.isFavorite
                              ? AppColors.warning
                              : secondaryText,
                        ),
                      ),
                      onTap: () => _openChat(contact),
                      onLongPress: () => _openPeerProfile(contact),
                    ),
                    if (entry.divider)
                      Divider(indent: 76, height: 1, color: borderColor),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
