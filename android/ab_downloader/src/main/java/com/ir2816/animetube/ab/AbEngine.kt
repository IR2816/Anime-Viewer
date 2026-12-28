package com.ir2816.animetube.ab

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.util.AtomicFile
import ir.amirab.downloader.*
import ir.amirab.downloader.connection.*
import ir.amirab.downloader.connection.proxy.*
import ir.amirab.downloader.db.*
import ir.amirab.downloader.downloaditem.*
import ir.amirab.downloader.downloaditem.http.*
import ir.amirab.downloader.utils.*
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json
import kotlinx.serialization.modules.*
import okhttp3.OkHttpClient
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.URI
import java.util.concurrent.TimeUnit

/** AnimeTube adapter around the real AB DownloadManager/HttpDownloader core. */
class AbEngine private constructor(private val context: Context) {
    companion object {
        @Volatile private var instance: AbEngine? = null
        fun get(context: Context): AbEngine = instance ?: synchronized(this) {
            instance ?: AbEngine(context.applicationContext).also { instance = it }
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mutex = Mutex()
    private val root = File(context.filesDir, "ab_downloads").apply { mkdirs() }
    private val metadataFile = AtomicFile(File(root, "metadata.json"))
    private var metadata = JSONObject()
    private var manager: DownloadManager? = null
    private val settings = DownloadSettings(
        defaultThreadCount = 1, dynamicPartCreationMode = false,
        maxDownloadRetryCount = 0, appendExtensionToIncompleteDownloads = false,
    )
    private var concurrency = 1
    private var reserveBytes = 256L * 1024 * 1024
    private val samples = mutableMapOf<String, Pair<Long, Long>>()
    @Volatile var listener: ((List<Map<String, Any?>>) -> Unit)? = null

    private fun persist() {
        val out = metadataFile.startWrite()
        try {
            out.write(metadata.toString().toByteArray(Charsets.UTF_8))
            metadataFile.finishWrite(out)
        } catch (e: Exception) {
            metadataFile.failWrite(out)
            throw e
        }
    }

    private suspend fun boot(): DownloadManager {
        manager?.let { return it }
        if (metadataFile.baseFile.exists()) {
            // Corrupt metadata must not silently reset the user's download list.
            metadata = JSONObject(metadataFile.openRead().bufferedReader().use { it.readText() })
        }
        concurrency = metadata.optInt("_concurrency", 1).coerceIn(1, 3)
        reserveBytes = metadata.optLong("_reserveBytes", reserveBytes)
        settings.maxDownloadRetryCount = metadata.optInt("_retries", 0).coerceIn(0, 5)
        val json = Json {
            ignoreUnknownKeys = true
            serializersModule = SerializersModule {
                polymorphic(IDownloadItem::class) {
                    subclass(HttpDownloadItem::class, HttpDownloadItem.serializer())
                }
            }
        }
        val saver = TransactionalFileSaver(json)
        val client = OkHttpHttpDownloaderClient(
            OkHttpClient.Builder()
                .connectTimeout(20, TimeUnit.SECONDS)
                .readTimeout(30, TimeUnit.SECONDS)
                .retryOnConnectionFailure(false)
                .addInterceptor { chain ->
                    val response = chain.proceed(chain.request())
                    val type = response.header("Content-Type").orEmpty().lowercase()
                    if (type.contains("text/html") || type.contains("application/json") || type.contains("text/json") ||
                        type.contains("application/xhtml") || type.contains("mpegurl")) {
                        response.close()
                        throw IOException("Respons bukan file media. Buka kembali halaman sumber.")
                    }
                    response
                }.build(),
            object : UserAgentProvider { override fun getUserAgent() = "Mozilla/5.0 (AnimeTube)" },
            object : ProxyStrategyProvider {
                override fun getProxyStrategyFor(url: String) = ProxyStrategy.Direct
            },
            NoopSystemProxySelectorProvider(), AutoConfigurableProxyProvider.NoOp(),
        )
        val registry = DownloaderRegistry().apply { add(HttpDownloader(lazy { client })) }
        val result = DownloadManager(
            DownloadListFileStorage(File(root, "items").apply { mkdirs() }, saver),
            PartListFileStorage(File(root, "parts").apply { mkdirs() }, saver),
            settings,
            EmptyFileCreator(object : IDiskStat {
                override fun getRemainingSpace(path: File) =
                    (path.usableSpace - reserveBytes).coerceAtLeast(0)
            }, { true }),
            registry, File(root, "data").apply { mkdirs() },
        )
        result.boot()
        // Process recreation restores progress but never restarts network requests silently.
        for (key in metadata.keys().asSequence().filter { !it.startsWith("_") }.toList()) {
            metadata.getJSONObject(key).put("wanted", false)
        }
        persist()
        manager = result
        return result
    }

    fun call(method: String, args: Map<*, *>, reply: (Any?, String?) -> Unit) {
        scope.launch {
            try {
                val value = mutex.withLock { execute(method, args) }
                withContext(Dispatchers.Main) { reply(value, null) }
            } catch (e: Exception) {
                // Do not expose URLs, cookies, or raw native exceptions to the UI.
                withContext(Dispatchers.Main) {
                    reply(null, "Operasi unduhan AB gagal. Periksa koneksi dan ruang penyimpanan.")
                }
            }
        }
    }

    private suspend fun execute(method: String, args: Map<*, *>): Any? {
        val dm = boot()
        val key = args["taskId"] as? String
        when (method) {
            "records", "initialize" -> return snapshot(dm)
            "configure" -> {
                concurrency = (args["concurrency"] as Number).toInt().coerceIn(1, 3)
                reserveBytes = (args["minimumFreeMb"] as Number).toLong().coerceIn(128, 4096) * 1024 * 1024
                settings.maxDownloadRetryCount = (args["retries"] as? Number)?.toInt()?.coerceIn(0, 5) ?: 0
                metadata.put("_concurrency", concurrency).put("_reserveBytes", reserveBytes)
                    .put("_retries", settings.maxDownloadRetryCount)
                persist()
                return true
            }
            "enqueue" -> {
                val task = JSONObject(args["taskJson"] as String)
                val taskId = task.getString("taskId")
                require(taskId.startsWith("ab_") && !metadata.has(taskId))
                val uri = URI(task.getString("url"))
                require(uri.scheme in listOf("http", "https") && !uri.host.isNullOrBlank())
                val destination = File(args["filePath"] as String).canonicalFile
                require(destination.path.startsWith(File(context.applicationInfo.dataDir).canonicalPath + File.separator))
                destination.parentFile!!.mkdirs()
                val headers = task.optJSONObject("headers")
                val item = HttpDownloadItem(
                    id = 0, link = uri.toString(), folder = destination.parent!!,
                    name = destination.name, preferredConnectionCount = 1,
                    headers = headers?.keys()?.asSequence()?.associateWith { headers.getString(it) },
                )
                startService()
                val id = dm.addDownload(NewDownloadItemProps(
                    item, null, OnDuplicateStrategy.Abort, EmptyContext,
                ))
                task.put("filename", dm.dlListDb.getById(id)!!.name)
                metadata.put(taskId, JSONObject().put("id", id).put("taskJson", task.toString())
                    .put("wanted", true).put("canceled", false).put("addedAt", System.currentTimeMillis()))
                persist()
                return true
            }
        }
        val entry = metadata.optJSONObject(key ?: "") ?: return false
        val id = entry.getLong("id")
        when (method) {
            "pause", "cancel" -> {
                entry.put("wanted", false).put("canceled", method == "cancel")
                persist()
                dm.pause(id)
            }
            "resume" -> {
                if (entry.optBoolean("canceled")) return false
                startService()
                entry.put("wanted", true)
                persist()
            }
            "remove" -> {
                val item = dm.dlListDb.getById(id)
                if (item != null && item.status != DownloadStatus.Completed) {
                    // The UI may forget final records only; unfinished files need explicit deletion.
                    dm.pause(id)
                }
                dm.deleteDownload(id, { false })
                metadata.remove(key)
                samples.remove(key)
                persist()
            }
            else -> error("Unknown method")
        }
        return true
    }

    private fun startService() {
        context.startForegroundService(Intent(context, AbDownloadService::class.java))
    }

    private fun hasNetwork(wifiOnly: Boolean): Boolean {
        val cm = context.getSystemService(ConnectivityManager::class.java)
        val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            (!wifiOnly || caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI))
    }

    /** Called only while the foreground service is alive. */
    suspend fun tick(): List<Map<String, Any?>> = mutex.withLock {
        val dm = boot()
        val entries = metadata.keys().asSequence().filter { !it.startsWith("_") }
            .map { it to metadata.getJSONObject(it) }.sortedBy { it.second.optLong("addedAt") }.toList()
        val occupied = mutableSetOf<String>()
        var active = 0
        var changed = false
        for ((_, entry) in entries) {
            val job = dm.downloadJobs.firstOrNull { it.id == entry.getLong("id") } ?: continue
            val task = JSONObject(entry.getString("taskJson"))
            if (job.isDownloadActive.value && (!hasNetwork(task.optBoolean("requiresWiFi")) ||
                    root.usableSpace < reserveBytes)) {
                dm.pause(job.id)
                if (root.usableSpace < reserveBytes) {
                    entry.put("wanted", false)
                    changed = true
                }
            }
            if (job.status.value is DownloadJobStatus.Canceled &&
                job.downloadItem.status == DownloadStatus.Error ||
                job.downloadItem.status == DownloadStatus.Completed) {
                if (entry.optBoolean("wanted")) {
                    entry.put("wanted", false)
                    changed = true
                }
            }
            if (job.isDownloadActive.value) {
                occupied.add(URI(job.downloadItem.link).host.lowercase())
                active++
            }
        }
        for ((_, entry) in entries) {
            if (active >= concurrency || !entry.optBoolean("wanted")) continue
            val job = dm.downloadJobs.firstOrNull { it.id == entry.getLong("id") } ?: continue
            if (job.isDownloadActive.value) continue
            val host = URI(job.downloadItem.link).host.lowercase()
            val task = JSONObject(entry.getString("taskJson"))
            if (host in occupied || !hasNetwork(task.optBoolean("requiresWiFi"))) continue
            if (root.usableSpace < reserveBytes) {
                entry.put("wanted", false)
                changed = true
                continue
            }
            dm.resume(job.id)
            occupied.add(host)
            active++
        }
        if (changed) persist()
        snapshot(dm)
    }

    private suspend fun snapshot(dm: DownloadManager): List<Map<String, Any?>> {
        val result = mutableListOf<Map<String, Any?>>()
        for (key in metadata.keys().asSequence().filter { !it.startsWith("_") }) {
            val entry = metadata.getJSONObject(key)
            val id = entry.getLong("id")
            val item = dm.dlListDb.getById(id) ?: continue
            val job = dm.downloadJobs.firstOrNull { it.id == id }
            val status = when {
                entry.optBoolean("canceled") -> "canceled"
                item.status == DownloadStatus.Completed -> "complete"
                job?.isDownloadActive?.value == true -> "running"
                item.status == DownloadStatus.Error -> "failed"
                entry.optBoolean("wanted") -> "enqueued"
                else -> "paused"
            }
            val bytes = if (status == "complete") item.contentLength else job?.getDownloadedSize() ?: 0L
            val now = android.os.SystemClock.elapsedRealtime()
            val before = samples.put(key, bytes to now)
            val speed = if (status == "running" && before != null && now > before.second)
                ((bytes - before.first).coerceAtLeast(0) * 1000.0 / (now - before.second)) else 0.0
            result.add(mapOf(
                "taskJson" to entry.getString("taskJson"), "status" to status,
                "bytes" to bytes, "total" to item.contentLength,
                "speed" to speed, "filePath" to File(item.folder, item.name).path,
            ))
        }
        return result
    }

    suspend fun pauseEverything() = mutex.withLock {
        val dm = boot()
        for (key in metadata.keys().asSequence().filter { !it.startsWith("_") }) {
            val entry = metadata.getJSONObject(key)
            entry.put("wanted", false)
            dm.pause(entry.getLong("id"))
        }
        persist()
    }
}
