package de.bennimlr.smartaf

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaController
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionToken

/** Podcasts keep playing with the screen off; controls in the notification and on the lock screen */
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null

    override fun onCreate() {
        super.onCreate()
        val player = ExoPlayer.Builder(this)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_SPEECH).build(), true)
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .setSeekBackIncrementMs(15_000)
            .setSeekForwardIncrementMs(30_000)
            .build()
        session = MediaSession.Builder(this, player).build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = session

    override fun onTaskRemoved(rootIntent: android.content.Intent?) {
        val p = session?.player
        if (p == null || !p.playWhenReady || p.mediaItemCount == 0) stopSelf()
    }

    override fun onDestroy() {
        session?.run { player.release(); release() }
        session = null
        super.onDestroy()
    }
}

/** The app's handle on the player in the service */
object Audio {
    var controller: MediaController? = null
        private set
    /** Item id of what is loaded */
    var currentId: String? = null
        private set
    /** What is loaded, for the mini player */
    var nowItem by androidx.compose.runtime.mutableStateOf<LearnItem?>(null)
        private set

    fun stop() {
        controller?.run { stop(); clearMediaItems() }
        currentId = null
        nowItem = null
    }

    fun connect(ctx: Context, ready: (MediaController) -> Unit) {
        controller?.let { ready(it); return }
        val token = SessionToken(ctx, ComponentName(ctx, PlaybackService::class.java))
        val future = MediaController.Builder(ctx, token).buildAsync()
        future.addListener({
            runCatching { future.get() }.getOrNull()?.let { controller = it; ready(it) }
        }, ContextCompat.getMainExecutor(ctx))
    }

    fun load(c: MediaController, item: LearnItem, url: String, startSeconds: Double) {
        nowItem = item
        val id = item.id; val title = item.title; val artist = item.source
        if (currentId == id && c.mediaItemCount > 0) return
        currentId = id
        val media = MediaItem.Builder().setUri(Uri.parse(url)).setMediaId(id)
            .setMediaMetadata(MediaMetadata.Builder().setTitle(title).setArtist(artist).build()).build()
        c.setMediaItem(media, (startSeconds * 1000).toLong())
        c.prepare()
    }
}
