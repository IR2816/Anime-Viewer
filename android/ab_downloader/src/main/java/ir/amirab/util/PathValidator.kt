package ir.amirab.util

import java.io.File

// Android-only adapter for AB's desktop/shared filesystem abstraction.
object PathValidator {
    fun isValidPath(path: String) = path.isNotBlank() &&
        runCatching { File(path).canonicalPath }.isSuccess
    fun canWriteToThisPath(path: String) = File(path).let { it.isDirectory && it.canWrite() }
}
