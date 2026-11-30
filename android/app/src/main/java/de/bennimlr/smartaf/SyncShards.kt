package de.bennimlr.smartaf

import org.json.JSONObject

/**
 * Sync in small documents (users/{uid}/smartaf/{items,highlights}-{0…f}), the same layout and hash as the Mac
 * (Sources/SmartAFCore/SyncShards.swift). Each shard's "data" is a JSON object id → entry. Shards only gain or
 * update entries, so nothing is removed from the cloud. tracker/smartaf is still written as before.
 */
object SyncShards {
    const val COLLECTION = "smartaf"
    const val COUNT = 16
    val KINDS = listOf("items", "highlights")

    /** FNV-1a (32 bit) over the UTF-8 bytes */
    fun shard(id: String): Int {
        var h = 0x811C9DC5L
        for (b in id.toByteArray(Charsets.UTF_8)) { h = h xor (b.toLong() and 0xFF); h = (h * 0x01000193L) and 0xFFFFFFFFL }
        return (h % COUNT).toInt()
    }

    fun docId(kind: String, n: Int) = "$kind-${n.toString(16)}"
    fun isShard(id: String) = KINDS.any { k -> (0 until COUNT).any { docId(k, it) == id } }

    private fun entries(s: String?): JSONObject = try { JSONObject(s ?: "{}") } catch (_: Exception) { JSONObject() }

    /** Adds the shard entries to the copy read from tracker/smartaf (newer entry wins) */
    fun apply(shards: Map<String, String>, p: Progress): Progress {
        for ((id, text) in shards) {
            if (!isShard(id)) continue
            val kind = id.substringBefore('-')
            val target = p.obj(kind)
            val m = entries(text)
            for (k in m.keys()) {
                val e = m.optJSONObject(k) ?: continue
                val cur = target.optJSONObject(k)
                if (cur == null || e.optDouble("updatedAt", 0.0) > cur.optDouble("updatedAt", 0.0)) target.put(k, e)
            }
        }
        return p
    }

    /** Shard documents to write: doc id → new "data". The cloud entries stay, this copy's newer entries go on top. */
    fun changes(p: Progress, shards: Map<String, String>): Map<String, String> {
        val out = mutableMapOf<String, String>()
        for (kind in KINDS) {
            val mine = p.json.optJSONObject(kind) ?: JSONObject()
            val byShard = mutableMapOf<Int, MutableList<String>>()
            for (k in mine.keys()) byShard.getOrPut(shard(k)) { mutableListOf() }.add(k)
            for (n in 0 until COUNT) {
                val id = docId(kind, n)
                val old = entries(shards[id])
                val new = JSONObject(old.toString())
                for (k in byShard[n] ?: emptyList()) {
                    val e = JSONObject((mine.optJSONObject(k) ?: continue).toString())
                    val prev = old.optJSONObject(k)
                    if (prev != null) {
                        if (prev.optDouble("updatedAt", 0.0) > e.optDouble("updatedAt", 0.0)) continue
                        for (f in prev.keys()) if (!e.has(f)) e.put(f, prev.get(f))
                    }
                    new.put(k, e)
                }
                if (new.length() == 0) continue
                if (Progress.canonical(new) != Progress.canonical(old)) out[id] = new.toString()
            }
        }
        return out
    }
}
