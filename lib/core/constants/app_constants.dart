class AppConstants {
  AppConstants._();

  static const String appName = 'Zapi';
  static const String appTagline = 'Mensagens rápidas, limpas e seguras.';
  static const String defaultAbout = 'Olá! Estou usando o Zapi.';

  static const String usersCollection = 'users';
  static const String usernamesCollection = 'usernames';
  static const String publicIdsCollection = 'publicIds';
  static const String privateSubcollection = 'private';
  static const String privateAccountDoc = 'account';
  static const String privatePreferencesDoc = 'preferences';
  static const String contactsSubcollection = 'contacts';
  static const String chatsCollection = 'chats';
  static const String messagesSubcollection = 'messages';
  static const String mediaSubcollection = 'media';
  static const String mediaChunksSubcollection = 'chunks';
  static const String stickersSubcollection = 'stickers';
  static const String statusesCollection = 'statuses';
  static const String statusViewsSubcollection = 'views';
  static const String appConfigCollection = 'appConfig';
  static const String assistantConfigDoc = 'assistant';

  // Caminho para presença em tempo real
  static const String rtdbPresencePath = 'presence';

  // Canais de notificação Android para mensagens (combinações de som e vibração)
  static const String messagesChannelSoundVibrateId = 'zapi_messages_sv';
  static const String messagesChannelSoundOnlyId = 'zapi_messages_s';
  static const String messagesChannelVibrateOnlyId = 'zapi_messages_v';
  static const String messagesChannelSilentId = 'zapi_messages_silent';
  static const String messagesNotificationChannelName = 'Mensagens';
  static const String messagesNotificationChannelDesc =
      'Notificações de novas mensagens recebidas.';

  static String notificationChannelId({
    required bool sound,
    required bool vibration,
  }) {
    if (sound && vibration) return messagesChannelSoundVibrateId;
    if (sound) return messagesChannelSoundOnlyId;
    if (vibration) return messagesChannelVibrateOnlyId;
    return messagesChannelSilentId;
  }

  // Paginação e limites de chat
  static const int messagesPageSize = 30;
  static const int maxMessageLength = 4000;
  static const Duration typingTimeout = Duration(seconds: 5);

  // Limites internos de mídia e perfil
  static const int maxProfilePhotoDimension = 256;
  static const int maxProfilePhotoBytes = 100 * 1024;
  static const int maxProfileBannerWidth = 960;
  static const int maxProfileBannerBytes = 320 * 1024;
  static const int maxProfileBannerBase64Chars = 440000;
  static const int maxDisplayNameLength = 50;
  static const int maxAboutLength = 140;

  static const int maxImageDimension = 1280;
  static const int imageJpegQuality = 82;
  static const int thumbnailMaxDimension = 320;
  static const int thumbnailJpegQuality = 72;
  static const int maxThumbnailBytes = 26 * 1024;
  static const int maxChatImagePreferredBytes = 700 * 1024;
  static const int maxChatImageBytes = 1400 * 1024;

  // Limites de Status (expiração em 24h)
  static const int maxStatusTextLength = 500;
  static const int maxStatusImageBytes = 450 * 1024;
  static const int maxStatusImageBase64Chars = 620000;
  static const int maxStatusVideoBytes = 700 * 1024;
  static const int maxStatusVideoBase64Chars = 960000;
  static const Duration maxStatusVideoDuration = Duration(seconds: 30);
  static const int statusDurationHours = 24;

  static const String defaultBannerPreset = 'aurora';

  static const int audioBitRate = 64000;
  static const int audioSampleRate = 44100;
  static const Duration maxAudioDuration = Duration(minutes: 4);
  static const int maxChatAudioBytes = 2 * 1024 * 1024;
  static const int maxChatFileBytes = 4 * 1024 * 1024;
  static const int maxChatVideoBytes = 3500 * 1024;

  // Fatiamento de mídia no Firestore Spark: mantém 1 doc quando <= 880 KB em base64
  // e divide mídias maiores em blocos de 700 KB (até ~4 MB binário / ~5.6 MB base64).
  static const int firestoreMediaSingleDocMaxBase64Chars = 880000;
  static const int firestoreMediaChunkSizeChars = 700000;
  static const int firestoreMediaMaxChunks = 10;
  static const int maxFirestoreMediaBase64Chars =
      firestoreMediaChunkSizeChars * firestoreMediaMaxChunks;

  static const int stickerSizePx = 512;
  static const int maxStickerBytes = 100 * 1024;
}
