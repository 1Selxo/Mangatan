// Regenerate from this directory with Chimahon/chimahon at 32eb501.
// Use Kotlin 2.4.0 and set CP to the kotlinx-serialization-{core,protobuf}-jvm
// 1.11.0 jars. SCHEMA points to app/src/main/java/chimahon/sync/drive/DriveSyncSchema.kt.
// kotlinc -Xplugin="$KOTLIN_HOME/lib/kotlinx-serialization-compiler-plugin.jar" \
//   -opt-in=kotlinx.serialization.ExperimentalSerializationApi -cp "$CP" \
//   "$SCHEMA" Fixtures.kt -d /tmp/fixtures.jar
// kotlin -cp "$CP:/tmp/fixtures.jar" FixturesKt
import chimahon.sync.drive.*
import java.io.File

fun main() {
    val now = 1765432100123L
    val source = 9007199254740993L
    val reading = deterministicCategorySyncId("manga", "Reading")
    val later = deterministicCategorySyncId("manga", "Later")
    val chapter = DriveChapterOp(
        source, "/moon", "/moon/2.5", "月明かり", bookmark = true,
        lastPageRead = 7, chapterNumber = 2.5f, updatedAt = now,
    )
    val history = DriveHistoryOp(source, "/moon", chapter.url, now, 9000, now)
    val folder = "77be54616ce899fcaf6a97ef26e09400"
    val book = "local://$folder"
    val snapshot = DriveDeltaPacket(
        deviceId = "kotlin", seq = 1, createdAt = now, isSnapshot = true,
        mangaCategories = listOf(
            DriveCategoryOp(later, "Later", hidden = true, updatedAt = now),
            DriveCategoryOp(reading, "Reading", flags = 17, updatedAt = now),
        ),
        mangaCategoryOrder = DriveCategoryOrderOp(listOf(reading, later), now),
        mangaCategoryLinks = listOf(DriveEntryCategoriesOp(source, "/moon", listOf(reading), now)),
        mangas = listOf(DriveMangaOp(
            source, "/moon", "月", author = "秋", genre = "Mystery, Fantasy",
            favorite = true, favoriteUpdatedAt = now, updatedAt = now,
        )),
        chapters = listOf(chapter),
        mangaHistory = listOf(history),
        animes = listOf(DriveAnimeOp(
            42, "/sky", "夜空", favorite = true, favoriteUpdatedAt = now, updatedAt = now,
        )),
        episodes = listOf(DriveEpisodeOp(
            42, "/sky", "/sky/special", "星の海 ✨", fillermark = true,
            lastSecondSeen = 653210, totalSeconds = 1440000, dateFetch = now, updatedAt = now,
        )),
        novels = listOf(DriveNovelOp(
            -1501, book, "風の道", author = "葵", favorite = true, favoriteUpdatedAt = now,
            isLocal = true, updatedAt = now, localFolder = folder, lang = "ja", totalChapters = 1,
        )),
        novelChapters = listOf(DriveNovelChapterOp(
            -1501, book, "$book/vol1.epub", "vol1", lastPageRead = 1234, progress = 0.625,
            chapterNumber = 1f, updatedAt = now, spineIndex = 3, totalCharacters = 8000,
        )),
    )
    val laterTime = now + 1000
    val delta = DriveDeltaPacket(
        deviceId = "kotlin", seq = 2, createdAt = laterTime,
        chapters = listOf(chapter.copy(
            read = true, bookmark = false, lastPageRead = 0, updatedAt = laterTime,
        )),
        mangaHistory = listOf(history.copy(lastRead = laterTime, timeRead = 10000, updatedAt = laterTime)),
    )
    File("snapshot.pb.gz").writeBytes(DriveSyncCodec.encode(snapshot))
    File("delta.pb.gz").writeBytes(DriveSyncCodec.encode(delta))
}
