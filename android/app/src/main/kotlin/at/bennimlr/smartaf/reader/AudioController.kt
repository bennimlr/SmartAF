package at.bennimlr.smartaf.reader

import android.media.AudioAttributes
import android.media.MediaPlayer
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.Transcript
import at.bennimlr.smartaf.core.TranscriptLine
import at.bennimlr.smartaf.data.Http
import at.bennimlr.smartaf.ui.Retained
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Podcast-Folge abspielen (Android-MediaPlayer), mit Tempo, Springen und dem Transkript, das der Feed mitliefert. */
class AudioController(val url: String, transcriptUrl: String?, startAt: Double = 0.0) : Retained {
    var ready by mutableStateOf(false); private set
    var failed by mutableStateOf<String?>(null); private set
    var playing by mutableStateOf(false); private set
    var time by mutableDoubleStateOf(0.0); private set
    var duration by mutableDoubleStateOf(0.0); private set
    var speed by mutableFloatStateOf(1f); private set
    var transcript by mutableStateOf<List<TranscriptLine>>(emptyList()); private set
    /** null = lädt noch, false = keins vorhanden */
    var transcriptState by mutableStateOf<Boolean?>(if (transcriptUrl == null) false else null); private set

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var ticker: Job? = null
    private val player = MediaPlayer()

    init {
        player.setAudioAttributes(
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
        )
        player.setOnPreparedListener {
            ready = true
            duration = it.duration / 1000.0
            if (startAt > 5 && startAt < duration - 5) it.seekTo((startAt * 1000).toInt())
            time = startAt
        }
        player.setOnCompletionListener { playing = false; time = duration }
        player.setOnErrorListener { _, _, _ -> failed = "Folge konnte nicht abgespielt werden"; playing = false; true }
        runCatching { player.setDataSource(url); player.prepareAsync() }.onFailure { failed = "Folge konnte nicht geladen werden" }
        if (transcriptUrl != null) scope.launch {
            val text = Http.text(transcriptUrl)
            val lines = if (text == null) emptyList() else withContext(Dispatchers.Default) { Transcript.parse(text) }
            transcript = lines
            transcriptState = lines.isNotEmpty()
        }
    }

    fun toggle() {
        if (!ready) return
        if (player.isPlaying) { player.pause(); playing = false; ticker?.cancel() } else {
            player.start(); playing = true
            applySpeed()
            ticker?.cancel()
            ticker = scope.launch {
                while (isActive) {
                    time = player.currentPosition / 1000.0
                    delay(500)
                }
            }
        }
    }

    fun seek(seconds: Double) {
        if (!ready) return
        val s = seconds.coerceIn(0.0, duration.coerceAtLeast(0.0))
        player.seekTo((s * 1000).toInt())
        time = s
        if (!player.isPlaying) toggle()
    }

    fun skip(by: Double) = seek(time + by)

    /** 1× → 1,25× → 1,5× → 2× → 0,8× → 1× */
    fun nextSpeed() {
        speed = when (speed) { 1f -> 1.25f; 1.25f -> 1.5f; 1.5f -> 2f; 2f -> 0.8f; else -> 1f }
        applySpeed()
    }

    private fun applySpeed() {
        if (player.isPlaying) runCatching { player.playbackParams = player.playbackParams.setSpeed(speed) }
    }

    override fun close() {
        ticker?.cancel()
        scope.cancel()
        runCatching { player.stop() }
        player.release()
    }
}
