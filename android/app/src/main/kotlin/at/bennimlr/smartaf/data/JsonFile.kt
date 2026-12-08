package at.bennimlr.smartaf.data

import android.content.Context
import at.bennimlr.smartaf.core.DataJson
import kotlinx.serialization.KSerializer
import java.io.File

/** Eine kleine JSON-Datei im App-Ordner (nur auf diesem Gerät), z. B. Bibliothek, Verlauf, Zwischenspeicher. */
class JsonFile<T>(context: Context, name: String, private val serializer: KSerializer<T>) {
    private val file = File(context.filesDir, name)

    fun read(): T? = runCatching { DataJson.decodeFromString(serializer, file.readText()) }.getOrNull()

    fun write(value: T) {
        runCatching {
            val tmp = File(file.parentFile, file.name + ".tmp")
            tmp.writeText(DataJson.encodeToString(serializer, value))
            tmp.renameTo(file)
        }
    }
}
