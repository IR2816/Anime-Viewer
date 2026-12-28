package ir.amirab.downloader.utils

import java.io.File
import java.nio.file.Files
import java.nio.file.OpenOption
import java.nio.file.StandardOpenOption
import kotlin.io.path.fileStore

interface ISparseFile {
    fun createSparseFile(file: File): Boolean
    fun canWeCreateSparseFile(file: File): Boolean
}

// AnimeTube Android adaptation of upstream SparseFile.android.kt.
object SparseFile : ISparseFile {
    override fun createSparseFile(file: File): Boolean {
        if (file.exists()) return false
        return runCatching {
            Files.newByteChannel(file.toPath(), StandardOpenOption.WRITE,
                StandardOpenOption.CREATE_NEW, StandardOpenOption.SPARSE).use {}
            true
        }.getOrDefault(false)
    }
    override fun canWeCreateSparseFile(file: File) = true
}
