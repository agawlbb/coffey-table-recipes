package com.coffeytable.coffey_table_recipes

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.media.*
import android.net.Uri
import android.os.*
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

object RecipeTimers {
    @Volatile var foreground = false
    private var preview: Ringtone? = null
    private val previewHandler = Handler(Looper.getMainLooper())
    private val previewStop = Runnable { stopPreview() }
    fun stopPreview() {
        previewHandler.removeCallbacks(previewStop)
        preview?.stop()
        preview = null
    }
    fun previewTone(c: Context, value: String) {
        stopPreview()
        val uri = if (value.isEmpty()) RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) else Uri.parse(value)
        val sound = RingtoneManager.getRingtone(c, uri) ?: error("This sound is unavailable")
        sound.audioAttributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        if (Build.VERSION.SDK_INT >= 28) sound.isLooping = false
        preview = sound
        sound.play()
        previewHandler.postDelayed(previewStop, 1000)
    }
    private fun prefs(c: Context) = c.getSharedPreferences("recipe_timers", Context.MODE_PRIVATE)
    fun rows(c: Context): JSONObject = JSONObject(prefs(c).getString("timers", "{}")!!)
    fun save(c: Context, rows: JSONObject) { check(prefs(c).edit().putString("timers", rows.toString()).commit()) }
    fun tone(c: Context): String = prefs(c).getString("tone", "")!!
    fun setTone(c: Context, uri: String) { prefs(c).edit().putString("tone", uri).apply() }
    fun intent(c: Context, key: String): PendingIntent = PendingIntent.getBroadcast(c, 0,
        Intent(c, RecipeTimerReceiver::class.java).setAction("timer").setData(Uri.parse("recipe-timer://alarm/" + Uri.encode(key))).putExtra("key", key),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    fun reconcileNotifications(c: Context) {
        val all = rows(c)
        all.keys().forEach { key ->
            if (!NotificationPreferences.allowed(c, "timers")) {
                c.getSystemService(AlarmManager::class.java).cancel(intent(c, key))
                RecipeTimerService.stopTimer(c, key)
            } else if (all.getJSONObject(key).getLong("deadline") > System.currentTimeMillis()) {
                try { schedule(c, key, all.getJSONObject(key).getLong("deadline")) } catch (_: Exception) { /* Explicit timer starts report permission failures. */ }
            }
        }
    }
    fun schedule(c: Context, key: String, deadline: Long) {
        if (!NotificationPreferences.allowed(c, "timers")) return
        val alarms = c.getSystemService(AlarmManager::class.java)
        check(Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) { "Allow Alarms & reminders in settings, then start the timer again." }
        val show = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        alarms.setAlarmClock(AlarmManager.AlarmClockInfo(deadline, show), intent(c, key))
    }
    fun cancel(c: Context, key: String) {
        c.getSystemService(AlarmManager::class.java).cancel(intent(c, key))
        val all = rows(c); all.remove(key); save(c, all)
        RecipeTimerService.stopTimer(c, key)
    }
    fun showExtraOffer(c: Context, key: String) {
        if (!NotificationPreferences.allowed(c, "timers")) return
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val row = rows(c).optJSONObject(key) ?: return
        val extra = row.optInt("extra_offer_seconds", 0)
        if (extra <= 0) return
        val manager = c.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel("cooking_extra", "Extra cooking timers", NotificationManager.IMPORTANCE_LOW).apply { setSound(null, null) })
        fun action(value: String) = PendingIntent.getBroadcast(c, 0, Intent(c, RecipeTimerReceiver::class.java)
            .setAction(value).setData(Uri.parse("recipe-timer://$value/" + Uri.encode(key) + "/" + row.getLong("deadline")))
            .putExtra("key", key).putExtra("deadline", row.getLong("deadline")), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, "cooking_extra") else Notification.Builder(c)
        manager.notify(key, 1, builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setContentTitle(row.optString("title"))
            .setContentText("Extra timer ready").setContentIntent(open).setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, TimerActions.label(extra).replaceFirst("Add ", "Start ") + " timer", action("start_extra")).build())
            .addAction(Notification.Action.Builder(null, "Cancel", action("cancel")).build()).build())
    }

    fun tones(c: Context): List<Map<String, String>> {
        val result = mutableListOf(mapOf("value" to "", "label" to "Default alarm"))
        val manager = RingtoneManager(c); manager.setType(RingtoneManager.TYPE_ALARM)
        val cursor = manager.cursor
        try { while (cursor.moveToNext()) result.add(mapOf("value" to manager.getRingtoneUri(cursor.position).toString(), "label" to cursor.getString(RingtoneManager.TITLE_COLUMN_INDEX))) }
        finally { cursor.close() }
        return result
    }
    fun register(activity: Activity, channel: MethodChannel) {
        TimerSyncNative.register(channel)
        channel.setMethodCallHandler { call, result ->
            synchronized(TimerSyncNative) {
            try {
                when (call.method) {
                    "configureSync" -> { TimerSyncNative.configure(activity, call.arguments as Map<*, *>); result.success(null) }
                    "resetSyncCache" -> {
                        PendingSaveNotifications.clearAll(activity)
                        check(activity.getSharedPreferences("timer_sync", Context.MODE_PRIVATE).edit().remove("actions").remove("revisions").commit())
                        result.success(null)
                    }
                    "pendingActions" -> result.success(TimerActions.rows(activity))
                    "acknowledgeAction" -> {
                        if (call.argument<String>("account_uid") != activity.getSharedPreferences("timer_sync", Context.MODE_PRIVATE).getString("uid", "")) { result.success(null); return@setMethodCallHandler }
                        (call.argument<List<Map<String, Any?>>>("timers") ?: emptyList()).forEach { timer ->
                            TimerSyncNative.recordRevision(activity, timer["timer_id"] as String, (timer["revision"] as Number).toLong())
                        }
                        TimerActions.acknowledge(activity, call.argument<String>("account_uid")!!, call.argument<String>("operation_id")!!); result.success(null) }
                    "syncActions" -> { TimerActions.sync(activity); result.success(null) }
                    "syncRevision" -> result.success(TimerSyncNative.revision(activity, call.argument<String>("timer_id")!!))
                    "recordSyncRevision" -> { TimerSyncNative.recordRevision(activity, call.argument<String>("timer_id")!!, call.argument<Number>("revision")!!.toLong()); result.success(null) }
                    "forgetSyncRevision" -> { TimerSyncNative.recordRevision(activity, call.argument<String>("timer_id")!!, null); result.success(null) }
                    "timerAction" -> {
                        val key = call.argument<String>("key")!!
                        val all = rows(activity)
                        if (!all.has(key)) {
                            val fallback = call.argument<Map<String, Any?>>("timer")
                            if (fallback != null && fallback["deadline"] is Number) {
                                all.put(key, JSONObject(fallback)); save(activity, all)
                            }
                        }
                        val row = all.optJSONObject(key)
                        if (row != null) TimerActions.action(activity, key, row.getLong("deadline"), call.argument<String>("action")!!)
                        result.success(null)
                    }
                    "applyRemote" -> { TimerSyncNative.apply(activity, JSONObject(call.arguments as Map<*, *>)); result.success(null) }
                    "requestTimerPermissions" -> {
                        val manager = activity.getSystemService(AlarmManager::class.java)
                        if ((NotificationPreferences.enabled(activity, "timers") || call.argument<Boolean>("force") == true) && Build.VERSION.SDK_INT >= 31 && !manager.canScheduleExactAlarms()) {
                            activity.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + activity.packageName)))
                            result.error("permission", "Allow Alarms & reminders in phone settings, then try again.", null)
                        } else { result.success(null) }
                    }
                    "list" -> {
                        val all = rows(activity)
                        result.success(all.keys().asSequence().map { key -> mapOf("key" to key, "deadline" to all.getJSONObject(key).getLong("deadline"), "title" to all.getJSONObject(key).optString("title", "Cooking timer"), "extension_seconds" to all.getJSONObject(key).optInt("extension_seconds", 0), "cancelled" to all.getJSONObject(key).optBoolean("cancelled", false), "extra_offer_seconds" to all.getJSONObject(key).optInt("extra_offer_seconds", 0)) }.toList())
                    }
                    "schedule" -> {
                        val manager = activity.getSystemService(AlarmManager::class.java)
                        if (NotificationPreferences.enabled(activity, "timers") && Build.VERSION.SDK_INT >= 33 && activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 8102)
                            result.error("permission", "Allow timer notifications, then start the timer again.", null)
                        } else if (NotificationPreferences.enabled(activity, "timers") && Build.VERSION.SDK_INT >= 31 && !manager.canScheduleExactAlarms()) {
                            activity.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + activity.packageName)))
                            result.error("permission", "Allow Alarms & reminders, then start the timer again.", null)
                        } else {
                            val key = call.argument<String>("key")!!
                            val deadline = call.argument<Number>("deadline")!!.toLong()
                            require(deadline > System.currentTimeMillis())
                            val all = rows(activity)
                            val previous = all.optJSONObject(key)
                            all.put(key, JSONObject().put("deadline", deadline).put("title", call.argument<String>("title")).put("tone", tone(activity)).put("extension_seconds", call.argument<Number>("extension_seconds")?.toInt() ?: 0))
                            save(activity, all)
                            try { schedule(activity, key, deadline) } catch (e: Exception) {
                                if (previous == null) all.remove(key) else all.put(key, previous)
                                save(activity, all); throw e
                            }
                            RecipeTimerService.stopTimer(activity, key)
                            result.success(null)
                        }
                    }
                    "cancel" -> { cancel(activity, call.argument<String>("key")!!); result.success(null) }
                    "settings" -> result.success(mapOf("tone" to tone(activity), "tones" to tones(activity), "mode" to "Android system alarm. Exact-alarm and notification permissions are required. Alarm volume, Do Not Disturb, force-stop and device restrictions can prevent sound."))
                    "setTone" -> { setTone(activity, call.argument<String>("tone")!!); result.success(null) }
                    "previewTone" -> { previewTone(activity, call.argument<String>("tone")!!); result.success(null) }
                    "stopPreview" -> { stopPreview(); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) { result.error("timer", e.message ?: "Could not schedule timer", null) }
            }
        }
    }
}

class RecipeTimerReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        if (intent.action in listOf("stop", "extend", "silence", "start_extra", "cancel")) {
            val key=intent.getStringExtra("key") ?: return
            val pending=goAsync()
            try { TimerActions.action(c,key,intent.getLongExtra("deadline",0),if (intent.action == "stop") "silence" else intent.action!!); TimerActions.sync(c) { pending.finish() } }
            catch (_: Exception) { pending.finish() }
            return
        }
        if (intent.action == "timer") {
            val key = intent.getStringExtra("key") ?: return
            if (!RecipeTimers.rows(c).has(key) || !NotificationPreferences.allowed(c, "timers")) return
            val service = Intent(c, RecipeTimerService::class.java).putExtra("key", key)
            if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(service) else c.startService(service)
        } else {
            // Re-register persisted future alarms after reboot/package replacement or permission grant.
            val all = RecipeTimers.rows(c)
            all.keys().forEach { key ->
                val deadline = all.getJSONObject(key).getLong("deadline")
                if (deadline > System.currentTimeMillis()) try { RecipeTimers.schedule(c, key, deadline) } catch (_: Exception) {}
            }
        }
    }
}

class RecipeTimerService : Service() {
    private val players = mutableMapOf<String, MediaPlayer>()
    companion object {
        private var running: RecipeTimerService? = null
        fun stopTimer(c: Context, key: String) {
            running?.stop(key)
            c.getSystemService(NotificationManager::class.java).cancel(key, 1)
        }
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onCreate() { super.onCreate(); running = this }
    private fun stop(key: String) {
        players.remove(key)?.release()
        getSystemService(NotificationManager::class.java).cancel(key, 1)
        if (players.isEmpty()) { stopForeground(STOP_FOREGROUND_REMOVE); stopSelf() }
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val key = intent?.getStringExtra("key") ?: return START_NOT_STICKY
        if (intent.action == "stop") {
            val row=RecipeTimers.rows(this).optJSONObject(key) ?: return START_NOT_STICKY
            TimerActions.action(this,key,row.getLong("deadline"),"silence"); TimerActions.sync(this); return START_NOT_STICKY
        }
        if (!NotificationPreferences.allowed(this, "timers")) { stopSelf(); return START_NOT_STICKY }
        val row = RecipeTimers.rows(this).optJSONObject(key) ?: return START_NOT_STICKY
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel("cooking_alarms", "Cooking timers", NotificationManager.IMPORTANCE_HIGH).apply { setSound(null, null) })
        fun actionIntent(action: String): PendingIntent = PendingIntent.getBroadcast(this,0,
            Intent(this,RecipeTimerReceiver::class.java).setAction(action).setData(Uri.parse("recipe-timer://$action/"+Uri.encode(key)+"/"+row.getLong("deadline"))).putExtra("key",key).putExtra("deadline",row.getLong("deadline")),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,"cooking_alarms") else Notification.Builder(this)
        builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setContentTitle(row.optString("title", "Cooking timer")).setContentText("Time is up")
            .setCategory(Notification.CATEGORY_ALARM).setOngoing(true).addAction(Notification.Action.Builder(null,if (key.startsWith("plan-start:")) "Cancel" else "Silence",actionIntent(if (key.startsWith("plan-start:")) "cancel" else "silence")).build())
        val notification=builder.build()
        startForeground(8101, notification)
        manager.notify(key,1,notification)
        if (!players.containsKey(key)) {
            try {
                val tone = row.optString("tone").takeIf { it.isNotEmpty() }?.let(Uri::parse) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                val player = MediaPlayer()
                player.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
                player.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                player.setDataSource(this,tone); player.isLooping=true; player.prepare(); player.start(); players[key]=player
            } catch (_: Exception) { /* Keep the visible alarm available if sound cannot play. */ }
        }
        return START_NOT_STICKY
    }
    override fun onDestroy() { players.values.forEach { it.release() }; players.clear(); running=null; super.onDestroy() }
}
