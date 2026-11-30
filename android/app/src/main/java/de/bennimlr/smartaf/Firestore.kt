package de.bennimlr.smartaf

import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/** The Schicht Habits Firebase project (public web config, same as the Mac app and the web app) */
object FirebaseConfig {
    const val API_KEY = "AIzaSyDBdakB1PQU0cyO8q1MYficltzoi-kKBdQ"
    const val PROJECT_ID = "habit-tracker-17e23"
    const val AUTH_DOMAIN = "habit-tracker-17e23.firebaseapp.com"
}

class FirestoreException(message: String, val code: Int = 0) : Exception(message)

/** Converts between Firestore REST values and plain JSON (JSONObject / JSONArray / String / Number / Boolean) */
object FirestoreValue {
    fun decode(v: JSONObject): Any? = when {
        v.has("stringValue") -> v.getString("stringValue")
        v.has("integerValue") -> v.get("integerValue").toString().toLongOrNull() ?: 0L
        v.has("doubleValue") -> v.getDouble("doubleValue")
        v.has("booleanValue") -> v.getBoolean("booleanValue")
        v.has("timestampValue") -> v.getString("timestampValue")
        v.has("mapValue") -> decodeFields(v.getJSONObject("mapValue").optJSONObject("fields") ?: JSONObject())
        v.has("arrayValue") -> {
            val out = JSONArray()
            val values = v.getJSONObject("arrayValue").optJSONArray("values") ?: JSONArray()
            for (i in 0 until values.length()) out.put(decode(values.getJSONObject(i)) ?: JSONObject.NULL)
            out
        }
        else -> null
    }

    fun decodeFields(fields: JSONObject): JSONObject {
        val out = JSONObject()
        for (k in fields.keys()) out.put(k, decode(fields.getJSONObject(k)) ?: JSONObject.NULL)
        return out
    }

    fun encode(any: Any?): JSONObject = when (any) {
        null, JSONObject.NULL -> JSONObject().put("nullValue", JSONObject.NULL)
        is Boolean -> JSONObject().put("booleanValue", any)
        is Int, is Long -> JSONObject().put("integerValue", any.toString())
        is Double -> if (any == Math.rint(any) && Math.abs(any) < 1e15) JSONObject().put("integerValue", any.toLong().toString())
                     else JSONObject().put("doubleValue", any)
        is Number -> encode(any.toDouble())
        is String -> JSONObject().put("stringValue", any)
        is JSONArray -> {
            val values = JSONArray()
            for (i in 0 until any.length()) values.put(encode(any.opt(i)))
            JSONObject().put("arrayValue", JSONObject().put("values", values))
        }
        is JSONObject -> JSONObject().put("mapValue", JSONObject().put("fields", encodeFields(any)))
        else -> JSONObject().put("nullValue", JSONObject.NULL)
    }

    fun encodeFields(m: JSONObject): JSONObject {
        val out = JSONObject()
        for (k in m.keys()) out.put(k, encode(m.opt(k)))
        return out
    }
}

/** "smartaf:" + base64(JSON { r: refreshToken, u: uid }) from Schicht Habits (Profil → SmartAF verbinden). A bare refresh token works too. */
object ConnectCode {
    fun parse(raw: String): Pair<String, String?>? {
        var s = raw.trim()
        for (p in listOf("smartaf:", "neugier:")) if (s.startsWith(p)) s = s.removePrefix(p)
        try {
            val json = JSONObject(String(Base64.decode(s, Base64.DEFAULT)))
            val r = json.optString("r")
            if (r.isNotEmpty()) return r to json.optString("u").ifEmpty { null }
        } catch (_: Exception) { }
        if (s.length > 40 && !s.contains(" ")) return s to null
        return null
    }
}

/**
 * Minimal Firebase Auth + Firestore REST client. Signs in with the refresh token of the Schicht Habits login,
 * so the Firestore security rules apply exactly as in the web app and on the Mac.
 */
class FirestoreClient(private var refreshToken: String, var uid: String?, private val onNewRefreshToken: (String) -> Unit) {
    private var idToken: String? = null
    private var expiry = 0L

    private val base = "https://firestore.googleapis.com/v1/projects/${FirebaseConfig.PROJECT_ID}/databases/(default)/documents"
    private val dbName = "projects/${FirebaseConfig.PROJECT_ID}/databases/(default)/documents"

    private fun http(url: String, method: String, body: String?, contentType: String?, token: String?): Pair<Int, String> {
        val c = URL(url).openConnection() as HttpURLConnection
        c.requestMethod = method
        c.connectTimeout = 15000
        c.readTimeout = 30000
        // web API keys are often limited to the app's web origin
        c.setRequestProperty("Referer", "https://${FirebaseConfig.AUTH_DOMAIN}/")
        if (token != null) c.setRequestProperty("Authorization", "Bearer $token")
        if (body != null) {
            c.doOutput = true
            c.setRequestProperty("Content-Type", contentType ?: "application/json")
            c.outputStream.use { it.write(body.toByteArray()) }
        }
        val code = c.responseCode
        val text = (if (code in 200..299) c.inputStream else c.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
        c.disconnect()
        return code to text
    }

    suspend fun signIn(): String = withContext(Dispatchers.IO) {
        idToken?.let { if (System.currentTimeMillis() < expiry && uid != null) return@withContext it }
        val body = "grant_type=refresh_token&refresh_token=" + URLEncoder.encode(refreshToken, "UTF-8")
        val (code, text) = http("https://securetoken.googleapis.com/v1/token?key=${FirebaseConfig.API_KEY}", "POST", body,
            "application/x-www-form-urlencoded", null)
        val json = try { JSONObject(text) } catch (_: Exception) { JSONObject() }
        val token = json.optString("id_token")
        if (code != 200 || token.isEmpty()) {
            val msg = json.optJSONObject("error")?.optString("message") ?: text.take(200)
            throw FirestoreException("Anmeldung abgelaufen oder ungültig ($msg). Bitte in Schicht Habits einen neuen Code holen.", code)
        }
        idToken = token
        uid = json.optString("user_id").ifEmpty { uid }
        expiry = System.currentTimeMillis() + ((json.optString("expires_in", "3600").toLongOrNull() ?: 3600) - 120) * 1000
        val newRefresh = json.optString("refresh_token")
        if (newRefresh.isNotEmpty() && newRefresh != refreshToken) {
            refreshToken = newRefresh
            onNewRefreshToken(newRefresh)
        }
        token
    }

    private suspend fun request(url: String, method: String = "GET", body: JSONObject? = null): JSONObject {
        val token = signIn()
        return withContext(Dispatchers.IO) {
            val (code, text) = http(url, method, body?.toString(), "application/json", token)
            if (code == 404) return@withContext JSONObject()
            val json = try { JSONObject(text) } catch (_: Exception) { JSONObject() }
            if (code !in 200..299) {
                throw FirestoreException("Server-Fehler $code: ${json.optJSONObject("error")?.optString("message") ?: ""}", code)
            }
            json
        }
    }

    private fun userPath(rest: String): String = "users/${uid ?: throw FirestoreException("Nicht mit Schicht Habits verbunden.")}/$rest"

    /** One document under users/{uid}/ as plain JSON (null if it does not exist) */
    suspend fun get(docPath: String, mask: List<String> = emptyList()): JSONObject? {
        signIn()
        val q = if (mask.isEmpty()) "" else "?" + mask.joinToString("&") { "mask.fieldPaths=" + URLEncoder.encode(it, "UTF-8") }
        val json = request("$base/${userPath(docPath)}$q")
        if (!json.has("name")) return null
        return FirestoreValue.decodeFields(json.optJSONObject("fields") ?: JSONObject())
    }

    /** Sets some fields of a document (update mask), creating it if needed */
    suspend fun update(docPath: String, fields: JSONObject) {
        signIn()
        val mask = JSONArray()
        for (k in fields.keys()) mask.put(k)
        val write = JSONObject()
            .put("update", JSONObject().put("name", "$dbName/${userPath(docPath)}").put("fields", FirestoreValue.encodeFields(fields)))
            .put("updateMask", JSONObject().put("fieldPaths", mask))
        request("$base:commit", "POST", JSONObject().put("writes", JSONArray().put(write)))
    }

    /** All documents of a collection under users/{uid}/ (only the masked fields), page by page */
    suspend fun list(collection: String, mask: List<String>): List<JSONObject> {
        signIn()
        val out = mutableListOf<JSONObject>()
        var page: String? = null
        val m = mask.joinToString("") { "&mask.fieldPaths=" + URLEncoder.encode(it, "UTF-8") }
        repeat(40) {
            val url = "$base/${userPath(collection)}?pageSize=300$m" + (page?.let { "&pageToken=" + URLEncoder.encode(it, "UTF-8") } ?: "")
            val json = request(url)
            val docs = json.optJSONArray("documents") ?: JSONArray()
            for (i in 0 until docs.length()) {
                val d = docs.getJSONObject(i)
                val f = FirestoreValue.decodeFields(d.optJSONObject("fields") ?: JSONObject())
                if (!f.has("id")) f.put("id", d.optString("name").substringAfterLast('/'))
                out += f
            }
            page = json.optString("nextPageToken").ifEmpty { null } ?: return out
        }
        return out
    }

    /** Replaces a whole document */
    suspend fun set(docPath: String, fields: JSONObject) {
        signIn()
        val write = JSONObject()
            .put("update", JSONObject().put("name", "$dbName/${userPath(docPath)}").put("fields", FirestoreValue.encodeFields(fields)))
        request("$base:commit", "POST", JSONObject().put("writes", JSONArray().put(write)))
    }

    /** Replaces several whole documents in one atomic request (at most 500) */
    suspend fun setAll(docs: Map<String, JSONObject>) {
        if (docs.isEmpty()) return
        signIn()
        val writes = JSONArray()
        for ((path, fields) in docs) writes.put(JSONObject().put("update",
            JSONObject().put("name", "$dbName/${userPath(path)}").put("fields", FirestoreValue.encodeFields(fields))))
        request("$base:commit", "POST", JSONObject().put("writes", writes))
    }
}
