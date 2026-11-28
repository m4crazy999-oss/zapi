import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants/app_constants.dart';
import 'app_lock_service.dart';
import 'notification_service.dart';

class ChatPreferencesState {
  const ChatPreferencesState({
    this.isLoaded = false,
    this.mutedChatIds = const {},
    this.pinnedChatIds = const {},
    this.archivedChatIds = const {},
    this.chatDrafts = const {},
    this.mutedStatusUids = const {},
    this.viewedStatusIds = const {},
    this.statusPrivacyMode = 'all',
    this.statusCustomUids = const {},
    this.notifSoundEnabled = true,
    this.notifVibrationEnabled = true,
    this.notifHidePreview = false,
    this.chatFontSize = 'medium',
    this.enterToSend = false,
    this.autoDownloadMedia = 'always',
    this.appLockEnabled = false,
    this.appLockPinHash,
    this.appLockUseDeviceBiometric = false,
    this.appLockFailedAttempts = 0,
    this.appLockLockoutUntilMs,
  });

  final bool isLoaded;
  final Set<String> mutedChatIds;
  final Set<String> pinnedChatIds;
  final Set<String> archivedChatIds;
  final Map<String, String> chatDrafts;
  final Set<String> mutedStatusUids;
  final Set<String> viewedStatusIds;
  final String statusPrivacyMode;
  final Set<String> statusCustomUids;
  final bool notifSoundEnabled;
  final bool notifVibrationEnabled;
  final bool notifHidePreview;
  final String chatFontSize;
  final bool enterToSend;
  final String autoDownloadMedia;
  final bool appLockEnabled;
  final String? appLockPinHash;
  final bool appLockUseDeviceBiometric;
  final int appLockFailedAttempts;
  final int? appLockLockoutUntilMs;

  bool isMuted(String chatId) => mutedChatIds.contains(chatId);
  bool isPinned(String chatId) => pinnedChatIds.contains(chatId);
  bool isArchived(String chatId) => archivedChatIds.contains(chatId);
  String draftFor(String chatId) => chatDrafts[chatId] ?? '';
  bool isStatusMuted(String uid) => mutedStatusUids.contains(uid);
  bool isStatusViewed(String statusId) => viewedStatusIds.contains(statusId);
  bool get hasAppLockConfigured =>
      appLockEnabled && (appLockPinHash?.isNotEmpty ?? false);

  double get messageFontSize => switch (chatFontSize) {
        'small' => 13.5,
        'large' => 17.0,
        _ => 15.0,
      };

  ChatPreferencesState copyWith({
    bool? isLoaded,
    Set<String>? mutedChatIds,
    Set<String>? pinnedChatIds,
    Set<String>? archivedChatIds,
    Map<String, String>? chatDrafts,
    Set<String>? mutedStatusUids,
    Set<String>? viewedStatusIds,
    String? statusPrivacyMode,
    Set<String>? statusCustomUids,
    bool? notifSoundEnabled,
    bool? notifVibrationEnabled,
    bool? notifHidePreview,
    String? chatFontSize,
    bool? enterToSend,
    String? autoDownloadMedia,
    bool? appLockEnabled,
    String? appLockPinHash,
    bool clearAppLockPin = false,
    bool? appLockUseDeviceBiometric,
    int? appLockFailedAttempts,
    int? appLockLockoutUntilMs,
    bool clearAppLockLockout = false,
  }) {
    return ChatPreferencesState(
      isLoaded: isLoaded ?? this.isLoaded,
      mutedChatIds: mutedChatIds ?? this.mutedChatIds,
      pinnedChatIds: pinnedChatIds ?? this.pinnedChatIds,
      archivedChatIds: archivedChatIds ?? this.archivedChatIds,
      chatDrafts: chatDrafts ?? this.chatDrafts,
      mutedStatusUids: mutedStatusUids ?? this.mutedStatusUids,
      viewedStatusIds: viewedStatusIds ?? this.viewedStatusIds,
      statusPrivacyMode: statusPrivacyMode ?? this.statusPrivacyMode,
      statusCustomUids: statusCustomUids ?? this.statusCustomUids,
      notifSoundEnabled: notifSoundEnabled ?? this.notifSoundEnabled,
      notifVibrationEnabled:
          notifVibrationEnabled ?? this.notifVibrationEnabled,
      notifHidePreview: notifHidePreview ?? this.notifHidePreview,
      chatFontSize: chatFontSize ?? this.chatFontSize,
      enterToSend: enterToSend ?? this.enterToSend,
      autoDownloadMedia: autoDownloadMedia ?? this.autoDownloadMedia,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockPinHash:
          clearAppLockPin ? null : (appLockPinHash ?? this.appLockPinHash),
      appLockUseDeviceBiometric:
          appLockUseDeviceBiometric ?? this.appLockUseDeviceBiometric,
      appLockFailedAttempts:
          appLockFailedAttempts ?? this.appLockFailedAttempts,
      appLockLockoutUntilMs: clearAppLockLockout
          ? null
          : (appLockLockoutUntilMs ?? this.appLockLockoutUntilMs),
    );
  }
}

class ChatPreferencesNotifier extends Notifier<ChatPreferencesState> {
  static const String _fileName = 'zapi_chat_preferences.json';
  bool _loaded = false;
  Future<void>? _loadFuture;
  FirebaseFirestore? _cloudFirestore;
  String? _cloudUid;
  Timer? _cloudSyncTimer;

  @override
  ChatPreferencesState build() {
    ref.onDispose(() {
      _cloudSyncTimer?.cancel();
      _cloudSyncTimer = null;
      _cloudFirestore = null;
      _cloudUid = null;
    });
    if (!_loaded) {
      _loaded = true;
      _loadFuture = _loadFromDisk();
    }
    return const ChatPreferencesState();
  }

  Future<File> _prefsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, _fileName));
  }

  Future<void> _loadFromDisk() async {
    try {
      final secureLock = await AppLockBridge.readSecureLockData();
      final file = await _prefsFile();
      if (!await file.exists()) {
        if (ref.mounted) {
          state = state.copyWith(
            isLoaded: true,
            appLockEnabled: secureLock?['appLockEnabled'] == true,
            appLockPinHash: secureLock?['appLockPinHash'] as String?,
            appLockUseDeviceBiometric:
                secureLock?['appLockUseDeviceBiometric'] == true,
            appLockFailedAttempts:
                (secureLock?['failedAttempts'] as num?)?.toInt() ?? 0,
            appLockLockoutUntilMs:
                (secureLock?['lockoutUntilEpochMs'] as num?)?.toInt(),
          );
        }
        return;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        if (ref.mounted) {
          state = state.copyWith(
            isLoaded: true,
            appLockEnabled: secureLock?['appLockEnabled'] == true,
            appLockPinHash: secureLock?['appLockPinHash'] as String?,
            appLockUseDeviceBiometric:
                secureLock?['appLockUseDeviceBiometric'] == true,
            appLockFailedAttempts:
                (secureLock?['failedAttempts'] as num?)?.toInt() ?? 0,
            appLockLockoutUntilMs:
                (secureLock?['lockoutUntilEpochMs'] as num?)?.toInt(),
          );
        }
        return;
      }
      final rawMuted = decoded['mutedChatIds'];
      final rawPinned = decoded['pinnedChatIds'];
      final rawArchived = decoded['archivedChatIds'];
      final rawDrafts = decoded['chatDrafts'];
      final rawMutedStatus = decoded['mutedStatusUids'];
      final rawViewedStatus = decoded['viewedStatusIds'];
      final rawPrivacyMode = decoded['statusPrivacyMode'];
      final rawCustomUids = decoded['statusCustomUids'];
      final rawSound = decoded['notifSoundEnabled'];
      final rawVibration = decoded['notifVibrationEnabled'];
      final rawHidePreview = decoded['notifHidePreview'];
      final rawFontSize = decoded['chatFontSize'];
      final rawEnterToSend = decoded['enterToSend'];
      final rawAutoDownload = decoded['autoDownloadMedia'];
      final rawLockEnabled = decoded['appLockEnabled'];
      final rawLockPinHash = decoded['appLockPinHash'];
      final rawLockBio = decoded['appLockUseDeviceBiometric'];

      final hasLegacyPin =
          rawLockEnabled == true && rawLockPinHash is String && rawLockPinHash.isNotEmpty;
      final resolvedLockEnabled = secureLock != null
          ? secureLock['appLockEnabled'] == true
          : (rawLockEnabled is bool ? rawLockEnabled : false);
      final resolvedPinHash = secureLock != null
          ? (secureLock['appLockPinHash'] as String?)
          : (rawLockPinHash is String ? rawLockPinHash : null);
      final resolvedLockBio = secureLock != null
          ? secureLock['appLockUseDeviceBiometric'] == true
          : (rawLockBio is bool ? rawLockBio : false);
      final resolvedFailedAttempts =
          (secureLock?['failedAttempts'] as num?)?.toInt() ?? 0;
      final resolvedLockoutUntilMs =
          (secureLock?['lockoutUntilEpochMs'] as num?)?.toInt();

      final drafts = <String, String>{};
      if (rawDrafts is Map) {
        rawDrafts.forEach((key, value) {
          if (key is String && value is String && value.trim().isNotEmpty) {
            drafts[key] = value;
          }
        });
      }

      final nextSound = rawSound is bool ? rawSound : true;
      final nextVibration = rawVibration is bool ? rawVibration : true;
      final nextHidePreview = rawHidePreview is bool ? rawHidePreview : false;

      if (ref.mounted) {
        state = ChatPreferencesState(
          isLoaded: true,
          mutedChatIds: rawMuted is List
              ? rawMuted.whereType<String>().toSet()
              : const {},
          pinnedChatIds: rawPinned is List
              ? rawPinned.whereType<String>().toSet()
              : const {},
          archivedChatIds: rawArchived is List
              ? rawArchived.whereType<String>().toSet()
              : const {},
          chatDrafts: drafts,
          mutedStatusUids: rawMutedStatus is List
              ? rawMutedStatus.whereType<String>().toSet()
              : const {},
          viewedStatusIds: rawViewedStatus is List
              ? rawViewedStatus.whereType<String>().take(300).toSet()
              : const {},
          statusPrivacyMode: rawPrivacyMode is String &&
                  (rawPrivacyMode == 'all' ||
                      rawPrivacyMode == 'favorites' ||
                      rawPrivacyMode == 'custom')
              ? rawPrivacyMode
              : 'all',
          statusCustomUids: rawCustomUids is List
              ? rawCustomUids.whereType<String>().toSet()
              : const {},
          notifSoundEnabled: nextSound,
          notifVibrationEnabled: nextVibration,
          notifHidePreview: nextHidePreview,
          chatFontSize: (rawFontSize == 'small' || rawFontSize == 'large')
              ? rawFontSize as String
              : 'medium',
          enterToSend: rawEnterToSend is bool ? rawEnterToSend : false,
          autoDownloadMedia:
              (rawAutoDownload == 'wifi' || rawAutoDownload == 'never')
                  ? rawAutoDownload as String
                  : 'always',
          appLockEnabled: resolvedLockEnabled,
          appLockPinHash: resolvedPinHash,
          appLockUseDeviceBiometric: resolvedLockBio,
          appLockFailedAttempts: resolvedFailedAttempts,
          appLockLockoutUntilMs: resolvedLockoutUntilMs,
        );
        if (secureLock == null && hasLegacyPin) {
          final migrated = await _saveSecureLock();
          if (migrated) {
            await _saveToDisk();
          }
        } else if (decoded.containsKey('appLockPinHash')) {
          await _saveToDisk();
        }
        await NotificationService.syncNativeSoundVibration(
          sound: nextSound,
          vibration: nextVibration,
          hidePreview: nextHidePreview,
        );
        await NotificationService.syncNativeMutedChats(state.mutedChatIds);
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(isLoaded: true);
      }
    }
  }

  /// Sincroniza preferências portáteis (conversas silenciadas/fixadas/arquivadas,
  /// notificações, fonte, envio com Enter e privacidade de status) com o Firestore
  /// do próprio usuário, mantendo PIN, biometria e rascunhos restritos ao aparelho.
  Future<void> syncWithCloud(FirebaseFirestore firestore, String uid) async {
    if (uid.isEmpty) return;
    _cloudFirestore = firestore;
    _cloudUid = uid;
    await (_loadFuture ?? Future<void>.value());
    if (!ref.mounted || _cloudUid != uid) return;

    try {
      final docRef = firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .collection(AppConstants.privateSubcollection)
          .doc(AppConstants.privatePreferencesDoc);
      final snap = await docRef.get().timeout(const Duration(seconds: 6));
      if (!ref.mounted || _cloudUid != uid) return;

      final data = snap.data();
      if (!snap.exists || data == null) {
        _scheduleCloudSync();
        return;
      }

      final remoteMuted = data['mutedChatIds'] is List
          ? (data['mutedChatIds'] as List).whereType<String>().toSet()
          : state.mutedChatIds;
      final remotePinned = data['pinnedChatIds'] is List
          ? (data['pinnedChatIds'] as List).whereType<String>().toSet()
          : state.pinnedChatIds;
      final remoteArchived = data['archivedChatIds'] is List
          ? (data['archivedChatIds'] as List).whereType<String>().toSet()
          : state.archivedChatIds;
      final remoteMutedStatus = data['mutedStatusUids'] is List
          ? (data['mutedStatusUids'] as List).whereType<String>().toSet()
          : state.mutedStatusUids;
      final remoteCustomStatus = data['statusCustomUids'] is List
          ? (data['statusCustomUids'] as List).whereType<String>().toSet()
          : state.statusCustomUids;
      final rawPrivacy = data['statusPrivacyMode'];
      final remotePrivacy = rawPrivacy is String &&
              (rawPrivacy == 'all' ||
                  rawPrivacy == 'favorites' ||
                  rawPrivacy == 'custom')
          ? rawPrivacy
          : state.statusPrivacyMode;
      final remoteSound = data['notifSoundEnabled'] is bool
          ? data['notifSoundEnabled'] as bool
          : state.notifSoundEnabled;
      final remoteVibration = data['notifVibrationEnabled'] is bool
          ? data['notifVibrationEnabled'] as bool
          : state.notifVibrationEnabled;
      final remoteHidePreview = data['notifHidePreview'] is bool
          ? data['notifHidePreview'] as bool
          : state.notifHidePreview;
      final rawFontSize = data['chatFontSize'];
      final remoteFontSize = (rawFontSize == 'small' || rawFontSize == 'large')
          ? rawFontSize as String
          : (rawFontSize == 'medium' ? 'medium' : state.chatFontSize);
      final remoteEnterToSend = data['enterToSend'] is bool
          ? data['enterToSend'] as bool
          : state.enterToSend;
      final rawAutoDownload = data['autoDownloadMedia'];
      final remoteAutoDownload =
          (rawAutoDownload == 'wifi' || rawAutoDownload == 'never')
              ? rawAutoDownload as String
              : (rawAutoDownload == 'always'
                  ? 'always'
                  : state.autoDownloadMedia);

      state = state.copyWith(
        mutedChatIds: remoteMuted,
        pinnedChatIds: remotePinned,
        archivedChatIds: remoteArchived,
        mutedStatusUids: remoteMutedStatus,
        statusPrivacyMode: remotePrivacy,
        statusCustomUids: remoteCustomStatus,
        notifSoundEnabled: remoteSound,
        notifVibrationEnabled: remoteVibration,
        notifHidePreview: remoteHidePreview,
        chatFontSize: remoteFontSize,
        enterToSend: remoteEnterToSend,
        autoDownloadMedia: remoteAutoDownload,
      );
      await _saveToDisk();
      await NotificationService.syncNativeSoundVibration(
        sound: remoteSound,
        vibration: remoteVibration,
        hidePreview: remoteHidePreview,
      );
      await NotificationService.syncNativeMutedChats(remoteMuted);
    } catch (_) {}
  }

  void clearCloudBinding() {
    _cloudSyncTimer?.cancel();
    _cloudSyncTimer = null;
    _cloudFirestore = null;
    _cloudUid = null;
  }

  void _scheduleCloudSync() {
    final firestore = _cloudFirestore;
    final uid = _cloudUid;
    if (firestore == null || uid == null || uid.isEmpty) return;

    _cloudSyncTimer?.cancel();
    _cloudSyncTimer = Timer(const Duration(milliseconds: 450), () {
      unawaited(_pushCloudPreferences(firestore, uid));
    });
  }

  Future<void> _pushCloudPreferences(
    FirebaseFirestore firestore,
    String uid,
  ) async {
    if (!ref.mounted || _cloudUid != uid) return;
    try {
      await firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .collection(AppConstants.privateSubcollection)
          .doc(AppConstants.privatePreferencesDoc)
          .set({
        'mutedChatIds': state.mutedChatIds.take(500).toList(),
        'pinnedChatIds': state.pinnedChatIds.take(200).toList(),
        'archivedChatIds': state.archivedChatIds.take(500).toList(),
        'mutedStatusUids': state.mutedStatusUids.take(500).toList(),
        'statusPrivacyMode': state.statusPrivacyMode,
        'statusCustomUids': state.statusCustomUids.take(500).toList(),
        'notifSoundEnabled': state.notifSoundEnabled,
        'notifVibrationEnabled': state.notifVibrationEnabled,
        'notifHidePreview': state.notifHidePreview,
        'chatFontSize': state.chatFontSize,
        'enterToSend': state.enterToSend,
        'autoDownloadMedia': state.autoDownloadMedia,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<bool> _saveSecureLock() async {
    if (!state.appLockEnabled && (state.appLockPinHash?.isEmpty ?? true)) {
      await AppLockBridge.clearSecureLockData();
      return true;
    }
    return AppLockBridge.writeSecureLockData({
      'appLockEnabled': state.appLockEnabled,
      'appLockPinHash': state.appLockPinHash,
      'appLockUseDeviceBiometric': state.appLockUseDeviceBiometric,
      'failedAttempts': state.appLockFailedAttempts,
      'lockoutUntilEpochMs': state.appLockLockoutUntilMs,
    });
  }

  Future<void> _saveToDisk() async {
    try {
      final file = await _prefsFile();
      final viewedList = state.viewedStatusIds.toList();
      final trimmedViewed = viewedList.length > 300
          ? viewedList.sublist(viewedList.length - 300)
          : viewedList;
      await file.writeAsString(
        jsonEncode({
          'mutedChatIds': state.mutedChatIds.toList(),
          'pinnedChatIds': state.pinnedChatIds.toList(),
          'archivedChatIds': state.archivedChatIds.toList(),
          'chatDrafts': state.chatDrafts,
          'mutedStatusUids': state.mutedStatusUids.toList(),
          'viewedStatusIds': trimmedViewed,
          'statusPrivacyMode': state.statusPrivacyMode,
          'statusCustomUids': state.statusCustomUids.toList(),
          'notifSoundEnabled': state.notifSoundEnabled,
          'notifVibrationEnabled': state.notifVibrationEnabled,
          'notifHidePreview': state.notifHidePreview,
          'chatFontSize': state.chatFontSize,
          'enterToSend': state.enterToSend,
          'autoDownloadMedia': state.autoDownloadMedia,
          if (!Platform.isAndroid) ...{
            'appLockEnabled': state.appLockEnabled,
            'appLockPinHash': state.appLockPinHash,
            'appLockUseDeviceBiometric': state.appLockUseDeviceBiometric,
          },
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> setChatMuted(String chatId, bool muted) async {
    if (chatId.isEmpty) return;
    final next = Set<String>.from(state.mutedChatIds);
    if (muted) {
      next.add(chatId);
    } else {
      next.remove(chatId);
    }
    state = state.copyWith(mutedChatIds: next);
    await _saveToDisk();
    _scheduleCloudSync();
    await NotificationService.syncNativeMutedChats(next);
  }

  Future<void> setChatPinned(String chatId, bool pinned) async {
    if (chatId.isEmpty) return;
    final next = Set<String>.from(state.pinnedChatIds);
    if (pinned) {
      next.add(chatId);
    } else {
      next.remove(chatId);
    }
    state = state.copyWith(pinnedChatIds: next);
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> setChatArchived(String chatId, bool archived) async {
    if (chatId.isEmpty) return;
    final next = Set<String>.from(state.archivedChatIds);
    if (archived) {
      next.add(chatId);
    } else {
      next.remove(chatId);
    }
    state = state.copyWith(archivedChatIds: next);
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> setChatDraft(String chatId, String draft) async {
    if (chatId.isEmpty) return;
    final trimmed = draft.trimRight();
    final existing = state.chatDrafts[chatId] ?? '';
    if (trimmed.trim().isEmpty) {
      if (!state.chatDrafts.containsKey(chatId)) return;
      final next = Map<String, String>.from(state.chatDrafts)..remove(chatId);
      state = state.copyWith(chatDrafts: next);
      await _saveToDisk();
      return;
    }
    if (existing == trimmed) return;
    final capped =
        trimmed.length > 2000 ? trimmed.substring(0, 2000) : trimmed;
    final next = Map<String, String>.from(state.chatDrafts)
      ..[chatId] = capped;
    state = state.copyWith(chatDrafts: next);
    await _saveToDisk();
  }

  Future<void> setStatusMuted(String uid, bool muted) async {
    if (uid.isEmpty) return;
    final next = Set<String>.from(state.mutedStatusUids);
    if (muted) {
      next.add(uid);
    } else {
      next.remove(uid);
    }
    state = state.copyWith(mutedStatusUids: next);
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> markStatusViewed(String statusId) async {
    if (statusId.isEmpty || state.viewedStatusIds.contains(statusId)) return;
    final next = Set<String>.from(state.viewedStatusIds)..add(statusId);
    state = state.copyWith(viewedStatusIds: next);
    await _saveToDisk();
  }

  Future<void> setStatusPrivacy({
    required String mode,
    Set<String>? customUids,
  }) async {
    final normalized = (mode == 'favorites' || mode == 'custom') ? mode : 'all';
    state = state.copyWith(
      statusPrivacyMode: normalized,
      statusCustomUids: customUids ?? state.statusCustomUids,
    );
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> setNotificationSound(bool enabled) async {
    if (state.notifSoundEnabled == enabled) return;
    state = state.copyWith(notifSoundEnabled: enabled);
    await _saveToDisk();
    _scheduleCloudSync();
    await NotificationService.syncNativeSoundVibration(
      sound: state.notifSoundEnabled,
      vibration: state.notifVibrationEnabled,
      hidePreview: state.notifHidePreview,
    );
  }

  Future<void> setNotificationVibration(bool enabled) async {
    if (state.notifVibrationEnabled == enabled) return;
    state = state.copyWith(notifVibrationEnabled: enabled);
    await _saveToDisk();
    _scheduleCloudSync();
    await NotificationService.syncNativeSoundVibration(
      sound: state.notifSoundEnabled,
      vibration: state.notifVibrationEnabled,
      hidePreview: state.notifHidePreview,
    );
  }

  Future<void> setNotificationHidePreview(bool hidePreview) async {
    if (state.notifHidePreview == hidePreview) return;
    state = state.copyWith(notifHidePreview: hidePreview);
    await _saveToDisk();
    _scheduleCloudSync();
    await NotificationService.syncNativeSoundVibration(
      sound: state.notifSoundEnabled,
      vibration: state.notifVibrationEnabled,
      hidePreview: state.notifHidePreview,
    );
  }

  Future<void> setChatFontSize(String size) async {
    final normalized =
        (size == 'small' || size == 'large') ? size : 'medium';
    if (state.chatFontSize == normalized) return;
    state = state.copyWith(chatFontSize: normalized);
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> setEnterToSend(bool enabled) async {
    if (state.enterToSend == enabled) return;
    state = state.copyWith(enterToSend: enabled);
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> setAutoDownloadMedia(String mode) async {
    final normalized =
        (mode == 'wifi' || mode == 'never') ? mode : 'always';
    if (state.autoDownloadMedia == normalized) return;
    state = state.copyWith(autoDownloadMedia: normalized);
    await _saveToDisk();
    _scheduleCloudSync();
  }

  Future<void> enableAppLock({
    required String pinHash,
    bool? useDeviceBiometric,
  }) async {
    state = state.copyWith(
      appLockEnabled: true,
      appLockPinHash: pinHash,
      appLockUseDeviceBiometric:
          useDeviceBiometric ?? state.appLockUseDeviceBiometric,
      appLockFailedAttempts: 0,
      clearAppLockLockout: true,
    );
    await _saveSecureLock();
    await _saveToDisk();
  }

  Future<void> setAppLockDeviceBiometric(bool enabled) async {
    if (state.appLockUseDeviceBiometric == enabled) return;
    state = state.copyWith(appLockUseDeviceBiometric: enabled);
    await _saveSecureLock();
    await _saveToDisk();
  }

  Future<void> recordAppLockFailure({
    required int attempts,
    int? lockoutUntilMs,
  }) async {
    state = state.copyWith(
      appLockFailedAttempts: attempts,
      appLockLockoutUntilMs: lockoutUntilMs,
      clearAppLockLockout: lockoutUntilMs == null,
    );
    await _saveSecureLock();
  }

  Future<void> clearAppLockFailures() async {
    if (state.appLockFailedAttempts == 0 &&
        state.appLockLockoutUntilMs == null) {
      return;
    }
    state = state.copyWith(
      appLockFailedAttempts: 0,
      clearAppLockLockout: true,
    );
    await _saveSecureLock();
  }

  Future<void> disableAppLock() async {
    state = state.copyWith(
      appLockEnabled: false,
      clearAppLockPin: true,
      appLockUseDeviceBiometric: false,
      appLockFailedAttempts: 0,
      clearAppLockLockout: true,
    );
    await AppLockBridge.clearSecureLockData();
    await _saveToDisk();
  }
}

final chatPreferencesProvider =
    NotifierProvider<ChatPreferencesNotifier, ChatPreferencesState>(
  ChatPreferencesNotifier.new,
);
