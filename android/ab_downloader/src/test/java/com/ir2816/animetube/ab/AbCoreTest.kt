package com.ir2816.animetube.ab

import ir.amirab.downloader.*
import ir.amirab.downloader.connection.*
import ir.amirab.downloader.connection.proxy.*
import ir.amirab.downloader.db.*
import ir.amirab.downloader.downloaditem.*
import ir.amirab.downloader.downloaditem.http.*
import ir.amirab.downloader.utils.*
import kotlinx.coroutines.*
import kotlinx.serialization.json.Json
import kotlinx.serialization.modules.*
import okhttp3.OkHttpClient
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.net.InetSocketAddress
import java.util.Collections

class AbCoreTest {
    @get:Rule val temp = TemporaryFolder()

    private fun manager(root: File): DownloadManager {
        val json = Json {
            serializersModule = SerializersModule {
                polymorphic(IDownloadItem::class) {
                    subclass(HttpDownloadItem::class, HttpDownloadItem.serializer())
                }
            }
        }
        val saver = TransactionalFileSaver(json)
        val client = OkHttpHttpDownloaderClient(
            OkHttpClient(), object : UserAgentProvider { override fun getUserAgent() = "AnimeTube-test" },
            object : ProxyStrategyProvider {
                override fun getProxyStrategyFor(url: String) = ProxyStrategy.Direct
            }, NoopSystemProxySelectorProvider(), AutoConfigurableProxyProvider.NoOp(),
        )
        return DownloadManager(
            DownloadListFileStorage(File(root, "items").apply { mkdirs() }, saver),
            PartListFileStorage(File(root, "parts").apply { mkdirs() }, saver),
            DownloadSettings(defaultThreadCount = 1, dynamicPartCreationMode = false),
            EmptyFileCreator(object : IDiskStat {
                override fun getRemainingSpace(path: File) = Long.MAX_VALUE
            }, { true }),
            DownloaderRegistry().apply { add(HttpDownloader(lazy { client })) },
            File(root, "data").apply { mkdirs() },
        )
    }

    @Test fun pauseRestoreResumePreservesBytes() = runBlocking {
        val payload = ByteArray(1024 * 1024) { (it % 251).toByte() }
        val offsets = Collections.synchronizedList(mutableListOf<Long>())
        val server = okhttp3.mockwebserver.MockWebServer()
        server.dispatcher = object : okhttp3.mockwebserver.Dispatcher() {
            override fun dispatch(request: okhttp3.mockwebserver.RecordedRequest): okhttp3.mockwebserver.MockResponse {
                val range = request.getHeader("Range")
                val start = range?.substringAfter("bytes=")?.substringBefore("-")?.toLongOrNull() ?: 0L
                val end = range?.substringAfter("-")?.toLongOrNull()?.coerceAtMost(payload.lastIndex.toLong())
                    ?: payload.lastIndex.toLong()
                offsets.add(start)
                val response = okhttp3.mockwebserver.MockResponse()
                    .setResponseCode(if (range != null) 206 else 200)
                    .setHeader("Content-Type", "video/mp4")
                    .setHeader("Accept-Ranges", "bytes")
                    .setHeader("ETag", "\"local-fixture\"")
                    .setBody(okio.Buffer().write(payload, start.toInt(), (end - start + 1).toInt()))
                    .throttleBody(4096, 2, java.util.concurrent.TimeUnit.MILLISECONDS)
                if (range != null) response.setHeader("Content-Range", "bytes $start-$end/${payload.size}")
                return response
            }
        }
        server.start()
        val root = temp.newFolder("core")
        val output = temp.newFolder("output")
        var dm = manager(root)
        try {
            dm.boot()
            val id = dm.addDownload(NewDownloadItemProps(
                HttpDownloadItem(id = 0, link = server.url("/video.mp4").toString(),
                    folder = output.path, name = "video.mp4", preferredConnectionCount = 1),
                null, OnDuplicateStrategy.Abort, EmptyContext,
            ))
            dm.resume(id)
            withTimeout(20000) {
                while (dm.downloadJobs.single().getDownloadedSize() < 32768) delay(10)
            }
            dm.pause(id)
            val pausedBytes = dm.downloadJobs.single().getDownloadedSize()
            assertTrue(pausedBytes in 1 until payload.size)
            dm.downloadJobs.forEach { it.close() }
            dm.scope.cancel()
            dm = manager(root)
            dm.boot()
            assertEquals(pausedBytes, dm.downloadJobs.single().getDownloadedSize())
            dm.resume(id)
            withTimeout(20000) {
                while (dm.dlListDb.getById(id)?.status != DownloadStatus.Completed) delay(20)
            }
            assertArrayEquals(payload, File(output, "video.mp4").readBytes())
            assertTrue(offsets.any { it >= pausedBytes })
        } finally {
            dm.downloadJobs.forEach { it.close() }
            dm.scope.cancel()
            server.shutdown()
        }
    }
}
