package io.github.phamkienn.pomo

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.FlutterInjector
import java.io.File
import java.io.IOException

/**
 * Pomo's own short sounds (assets/sounds, made by tool/make_sounds.py),
 * played with SoundPool for channel "pomo/sound": ready at once, and mixed
 * over music without pausing it.
 *
 * Time's-up sounds follow the notification volume, like the notification
 * they replace while Pomo is open; the others follow the system volume.
 * Both stay quiet when the phone is on silent or vibrate.
 */
class PomoSounds(private val context: Context) {
    private val ui = pool(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
    private val alert = pool(AudioAttributes.USAGE_NOTIFICATION_EVENT)
    private val loaded = HashMap<String, Pair<SoundPool, Int>>()

    private fun pool(usage: Int): SoundPool = SoundPool.Builder()
        .setMaxStreams(2)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(usage)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()

    /** [assets]: asset path to "alert" or "ui". */
    fun load(assets: Map<String, String>) {
        val loader = FlutterInjector.instance().flutterLoader()
        for ((asset, kind) in assets) {
            if (loaded.containsKey(asset)) continue
            val pool = if (kind == "alert") alert else ui
            val key = loader.getLookupKeyForAsset(asset)
            val id = try {
                context.assets.openFd(key).use { pool.load(it, 1) }
            } catch (e: IOException) {
                // Stored compressed in the APK: SoundPool needs a plain file.
                val file = File(File(context.cacheDir, "sounds"), asset.substringAfterLast('/'))
                file.parentFile?.mkdirs()
                context.assets.open(key).use { input ->
                    file.outputStream().use { input.copyTo(it) }
                }
                pool.load(file.path, 1)
            }
            loaded[asset] = pool to id
        }
    }

    fun play(asset: String) {
        val (pool, id) = loaded[asset] ?: return
        pool.play(id, 1f, 1f, 1, 0, 1f)
    }

    fun release() {
        ui.release()
        alert.release()
        loaded.clear()
    }
}
