package com.zapi.chat

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentChange
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.QuerySnapshot

object ZapiMessageNotifier {
    const val CHANNEL_MESSAGES_SV_ID = "zapi_messages_sv"
    const val CHANNEL_MESSAGES_S_ID = "zapi_messages_s"
    const val CHANNEL_MESSAGES_V_ID = "zapi_messages_v"
    const val CHANNEL_MESSAGES_SILENT_ID = "zapi_messages_silent"
    const val CHANNEL_MESSAGES_NAME = "Mensagens"
    const val CHANNEL_MESSAGES_DESC = "Notificações de novas mensagens recebidas."

    const val CHANNEL_SERVICE_ID = "zapi_bg_service"
    const val CHANNEL_SERVICE_NAME = "Conexão em segundo plano"
    const val CHANNEL_SERVICE_DESC =
        "Mantém o recebimento de mensagens ativo com o aplicativo fechado."

    const val SERVICE_NOTIFICATION_ID = 9001
    const val SYNC_JOB_ID = 9002
    const val EXTRA_CHAT_ID = "zapi_chat_id"

    private const val PREFS_NAME = "zapi_bg_prefs"
    private const val KEY_BG_ENABLED = "bg_enabled"
    private const val KEY_NOTIF_SOUND = "notif_sound"
    private const val KEY_NOTIF_VIBRATION = "notif_vibration"
    private const val KEY_HIDE_PREVIEW = "notif_hide_preview"
    private const val KEY_APP_FOREGROUND = "app_foreground"
    private const val KEY_ACTIVE_CHAT_ID = "active_chat_id"
    private const val KEY_MUTED_CHAT_IDS = "muted_chat_ids"
    private const val KEY_LAST_NOTIFIED_PREFIX = "last_notified_"

    @Volatile
    var isAppForegroundVolatile: Boolean = false

    @Volatile
    var activeChatIdVolatile: String? = null

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isBackgroundEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_BG_ENABLED, true)
    }

    fun setBackgroundEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_BG_ENABLED, enabled).apply()
    }

    fun isSoundEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_NOTIF_SOUND, true)
    }

    fun isVibrationEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_NOTIF_VIBRATION, true)
    }

    fun isHidePreviewEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_HIDE_PREVIEW, false)
    }

    fun setSoundAndVibration(
        context: Context,
        sound: Boolean,
        vibration: Boolean,
        hidePreview: Boolean? = null
    ) {
        val editor = prefs(context).edit()
            .putBoolean(KEY_NOTIF_SOUND, sound)
            .putBoolean(KEY_NOTIF_VIBRATION, vibration)
        if (hidePreview != null) {
            editor.putBoolean(KEY_HIDE_PREVIEW, hidePreview)
        }
        editor.apply()
    }

    fun setMutedChatIds(context: Context, chatIds: List<String>) {
        val cleanSet = HashSet<String>(chatIds.filter { it.isNotBlank() })
        prefs(context).edit().putStringSet(KEY_MUTED_CHAT_IDS, cleanSet).apply()
    }

    fun isChatMuted(context: Context, chatId: String): Boolean {
        val saved = prefs(context).getStringSet(KEY_MUTED_CHAT_IDS, null) ?: return false
        return saved.contains(chatId)
    }

    private fun selectedMessageChannelId(context: Context): String {
        val sound = isSoundEnabled(context)
        val vibration = isVibrationEnabled(context)
        return when {
            sound && vibration -> CHANNEL_MESSAGES_SV_ID
            sound -> CHANNEL_MESSAGES_S_ID
            vibration -> CHANNEL_MESSAGES_V_ID
            else -> CHANNEL_MESSAGES_SILENT_ID
        }
    }

    fun isAppForeground(context: Context): Boolean {
        if (isAppForegroundVolatile) return true
        val persisted = prefs(context).getBoolean(KEY_APP_FOREGROUND, false)
        if (!persisted) return false

        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager
            ?: return false
        val myPid = android.os.Process.myPid()
        val actuallyInForeground = am.runningAppProcesses?.any {
            it.pid == myPid &&
                it.importance == android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
        } == true
        if (!actuallyInForeground) {
            prefs(context).edit().putBoolean(KEY_APP_FOREGROUND, false).apply()
        }
        return actuallyInForeground
    }

    fun setAppForeground(context: Context, isForeground: Boolean) {
        isAppForegroundVolatile = isForeground
        prefs(context).edit().putBoolean(KEY_APP_FOREGROUND, isForeground).apply()
    }

    fun getActiveChatId(context: Context): String? {
        return activeChatIdVolatile ?: prefs(context).getString(KEY_ACTIVE_CHAT_ID, null)
    }

    fun setActiveChatId(context: Context, chatId: String?) {
        activeChatIdVolatile = chatId
        val editor = prefs(context).edit()
        if (chatId.isNullOrEmpty()) {
            editor.remove(KEY_ACTIVE_CHAT_ID)
        } else {
            editor.putString(KEY_ACTIVE_CHAT_ID, chatId)
        }
        editor.apply()
        if (!chatId.isNullOrEmpty()) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.cancel(chatId.hashCode())
        }
    }

    fun markMessageNotified(context: Context, chatId: String, messageId: String) {
        if (chatId.isEmpty() || messageId.isEmpty()) return
        prefs(context).edit()
            .putString(KEY_LAST_NOTIFIED_PREFIX + chatId, messageId)
            .apply()
    }

    private fun getLastNotifiedMessageId(context: Context, chatId: String): String? {
        return prefs(context).getString(KEY_LAST_NOTIFIED_PREFIX + chatId, null)
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return

        val svChannel = NotificationChannel(
            CHANNEL_MESSAGES_SV_ID,
            CHANNEL_MESSAGES_NAME,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = CHANNEL_MESSAGES_DESC
            enableVibration(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(svChannel)

        val soundOnlyChannel = NotificationChannel(
            CHANNEL_MESSAGES_S_ID,
            "Mensagens (somente som)",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = CHANNEL_MESSAGES_DESC
            enableVibration(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(soundOnlyChannel)

        val vibrateOnlyChannel = NotificationChannel(
            CHANNEL_MESSAGES_V_ID,
            "Mensagens (somente vibração)",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = CHANNEL_MESSAGES_DESC
            setSound(null, null)
            enableVibration(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(vibrateOnlyChannel)

        val silentChannel = NotificationChannel(
            CHANNEL_MESSAGES_SILENT_ID,
            "Mensagens (silencioso)",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = CHANNEL_MESSAGES_DESC
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(silentChannel)

        val bgChannel = NotificationChannel(
            CHANNEL_SERVICE_ID,
            CHANNEL_SERVICE_NAME,
            NotificationManager.IMPORTANCE_MIN
        ).apply {
            description = CHANNEL_SERVICE_DESC
            setShowBadge(false)
            enableVibration(false)
            setSound(null, null)
        }
        manager.createNotificationChannel(bgChannel)
    }

    fun buildServiceNotification(context: Context): Notification {
        ensureChannels(context)

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            SERVICE_NOTIFICATION_ID,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_SERVICE_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_MIN)
        }

        return builder
            .setSmallIcon(R.drawable.ic_stat_zapi)
            .setContentTitle("Zapi ativo")
            .setContentText("Recebendo mensagens em segundo plano")
            .setColor(0xFF00A884.toInt())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .build()
    }

    fun handleSnapshot(
        context: Context,
        currentUid: String,
        snapshot: QuerySnapshot,
        isInitialSeed: Boolean
    ) {
        if (isInitialSeed) {
            val nowMs = System.currentTimeMillis()
            for (doc in snapshot.documents) {
                evaluateDoc(
                    context = context,
                    currentUid = currentUid,
                    doc = doc,
                    allowNotifyIfUnseen = true,
                    onlyIfFreshForFirstSeed = true,
                    nowMs = nowMs
                )
            }
            return
        }

        val nowMs = System.currentTimeMillis()
        for (change in snapshot.documentChanges) {
            if (change.type == DocumentChange.Type.REMOVED) continue
            evaluateDoc(
                context = context,
                currentUid = currentUid,
                doc = change.document,
                allowNotifyIfUnseen = true,
                onlyIfFreshForFirstSeed = false,
                nowMs = nowMs
            )
        }
    }

    fun handleFetchedDocs(
        context: Context,
        currentUid: String,
        docs: List<DocumentSnapshot>
    ) {
        val nowMs = System.currentTimeMillis()
        for (doc in docs) {
            evaluateDoc(
                context = context,
                currentUid = currentUid,
                doc = doc,
                allowNotifyIfUnseen = true,
                onlyIfFreshForFirstSeed = false,
                nowMs = nowMs
            )
        }
    }

    private fun evaluateDoc(
        context: Context,
        currentUid: String,
        doc: DocumentSnapshot,
        allowNotifyIfUnseen: Boolean,
        onlyIfFreshForFirstSeed: Boolean,
        nowMs: Long
    ) {
        if (doc.metadata.hasPendingWrites()) return

        val chatId = doc.id
        val msgId = doc.getString("lastMessageId") ?: return
        if (msgId.isEmpty()) return

        val senderId = doc.getString("lastMessageSenderId") ?: return
        val lastNotified = getLastNotifiedMessageId(context, chatId)
        if (lastNotified == msgId) return

        val unreadMap = doc.get("unreadCount") as? Map<*, *>
        val unread = (unreadMap?.get(currentUid) as? Number)?.toLong() ?: 0L

        if (senderId == currentUid || unread <= 0L) {
            markMessageNotified(context, chatId, msgId)
            return
        }

        if (onlyIfFreshForFirstSeed && lastNotified == null) {
            val ts = doc.get("lastMessageAt") as? Timestamp
            val msgTimeMs = ts?.toDate()?.time
                ?: (doc.get("lastMessageClientAt") as? Number)?.toLong()
            val isFresh = msgTimeMs != null && kotlin.math.abs(nowMs - msgTimeMs) <= 15L * 60L * 1000L
            if (!isFresh) {
                markMessageNotified(context, chatId, msgId)
                return
            }
        }

        markMessageNotified(context, chatId, msgId)

        if (!allowNotifyIfUnseen) return
        if (isChatMuted(context, chatId)) return

        val inForeground = isAppForeground(context)
        val activeChat = getActiveChatId(context)

        // Quando o app está aberto na tela, o listener do Flutter já exibe os avisos
        // para evitar notificações duplicadas.
        if (inForeground) return
        if (activeChat == chatId) return

        val profiles = doc.get("participantProfiles") as? Map<*, *>
        val senderProfile = profiles?.get(senderId) as? Map<*, *>
        val title = (senderProfile?.get("displayName") as? String)
            ?.takeIf { it.isNotBlank() }
            ?: "Nova mensagem"
        val hidePreview = isHidePreviewEnabled(context)
        val body = if (hidePreview) {
            "Nova mensagem"
        } else {
            doc.getString("lastMessage")
                ?.takeIf { it.isNotBlank() }
                ?: "Nova mensagem"
        }

        showMessageNotification(
            context = context,
            chatId = chatId,
            title = title,
            body = body
        )
    }

    fun showMessageNotification(
        context: Context,
        chatId: String,
        title: String,
        body: String
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            if (!granted) return
        }

        ensureChannels(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return

        val openChatIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_CHAT_ID, chatId)
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            chatId.hashCode(),
            openChatIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, selectedMessageChannelId(context))
        } else {
            val sound = isSoundEnabled(context)
            val vibration = isVibrationEnabled(context)
            var defaults = Notification.DEFAULT_LIGHTS
            if (sound) defaults = defaults or Notification.DEFAULT_SOUND
            if (vibration) defaults = defaults or Notification.DEFAULT_VIBRATE
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(
                    if (!sound && !vibration) Notification.PRIORITY_LOW else Notification.PRIORITY_HIGH
                )
                .setDefaults(defaults)
        }

        val hidePreview = isHidePreviewEnabled(context)
        val displayBody = if (hidePreview) "Nova mensagem" else body
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_zapi)
            .setContentTitle(title)
            .setContentText(displayBody)
            .setStyle(Notification.BigTextStyle().bigText(displayBody))
            .setColor(0xFF00A884.toInt())
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setVisibility(
                if (hidePreview) Notification.VISIBILITY_PRIVATE else Notification.VISIBILITY_PUBLIC
            )
            .setContentIntent(pendingIntent)
            .build()

        manager.notify(chatId.hashCode(), notification)
    }

    fun schedulePeriodicSyncJob(context: Context) {
        if (!isBackgroundEnabled(context)) return
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
            ?: return

        val existing = scheduler.allPendingJobs.any { it.id == SYNC_JOB_ID }
        if (existing) return

        val jobInfo = JobInfo.Builder(
            SYNC_JOB_ID,
            ComponentName(context, ZapiSyncJobService::class.java)
        )
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPeriodic(15L * 60L * 1000L)
            .setPersisted(true)
            .build()

        try {
            scheduler.schedule(jobInfo)
        } catch (_: Exception) {
        }
    }

    fun cancelPeriodicSyncJob(context: Context) {
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
            ?: return
        scheduler.cancel(SYNC_JOB_ID)
    }
}
