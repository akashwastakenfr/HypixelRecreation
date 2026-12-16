// Runtime bundle: thin module jars + one shared libs/ directory.
//
// Why: every service shadowJar re-ships the same third-party classes (~19 MB each).
// Storing each jar once turns a 529 MB runtime tree into something small enough to
// download in seconds.
//
// Notes on Gradle 9:
//  * A project may not resolve another project's configuration while tasks run in
//    parallel, so every module stages its own runtimeClasspath via `stageRuntimeLibs`.
//  * Staged dirs are per module, so the merge task must deduplicate by file name AND
//    verify content hashes before dropping a candidate.
//
// No module uses shadow relocation/minimization (verified), so thin jars on a shared
// classpath behave exactly like the fat jars did.

import org.gradle.api.DefaultTask
import org.gradle.api.Project
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.plugins.JavaApplication
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import java.io.File
import java.security.MessageDigest

val bundleRoot = layout.buildDirectory.dir("bundle")
val stageRoot = layout.buildDirectory.dir("bundle-stage")

val moduleJars = listOf(
    "loader",
    "packer",
    "service.api",
    "service.auctionhouse",
    "service.bazaar",
    "service.darkauction",
    "service.elections",
    "service.friend",
    "service.guild",
    "service.itemtracker",
    "service.jacobscontest",
    "service.orchestrator",
    "service.party",
    "service.punishment",
    "service.replay",
    "service.store",
)

// Modules that do not expose their entry point through the application plugin.
val manualMainClasses = mapOf(
    "loader" to "net.swofty.loader.Hypixel",
    "packer" to "net.swofty.packer.HypixelPackServer",
)

fun sha256(file: File): String {
    val digest = MessageDigest.getInstance("SHA-256")
    file.inputStream().use { input ->
        val buffer = ByteArray(1 shl 16)
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            digest.update(buffer, 0, read)
        }
    }
    return digest.digest().joinToString("") { "%02x".format(it) }
}

abstract class StageRuntimeLibs : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val classpath: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun stage() {
        val out = outputDir.get().asFile
        out.deleteRecursively()
        out.mkdirs()

        val copied = mutableSetOf<String>()
        classpath.files
            .filter { it.isFile && it.name.endsWith(".jar") }
            .filterNot { it.name.contains("-sources") || it.name.contains("-javadoc") }
            .sortedBy { it.name }
            .forEach { file ->
                if (copied.add(file.name)) file.copyTo(File(out, file.name), overwrite = true)
            }
        logger.info("staged {} runtime jars for {}", copied.size, name)
    }
}

fun Project.registerRuntimeLibs(): String {
    tasks.register<StageRuntimeLibs>("stageRuntimeLibs") {
        group = "bundle"
        classpath.from(configurations.getByName("runtimeClasspath"))
        outputDir.set(rootProject.layout.buildDirectory.dir("bundle-stage/${projectDir.name}"))
    }
    return "${project.path}:stageRuntimeLibs"
}

val stagedTasks = moduleJars.map { path -> project(":$path").registerRuntimeLibs() }

abstract class MergeLibs : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val staged: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun merge() {
        val out = outputDir.get().asFile
        out.deleteRecursively()
        out.mkdirs()

        // The game server depends on everything, so its jars win any conflict.
        fun rank(dir: String) = if (dir == "loader") 0 else 1

        val candidates = staged.files
            .filter { it.isFile && it.name.endsWith(".jar") }
            .filterNot { it.name.contains("-sources") || it.name.contains("-javadoc") }
            .sortedWith(compareBy<File>({ rank(it.parentFile.name) }, { it.name }, { it.parentFile.name }))

        val kept = LinkedHashMap<String, File>()
        val hashes = HashMap<String, String>()
        val conflicts = mutableListOf<String>()
        var duplicates = 0

        for (file in candidates) {
            val existing = kept[file.name]
            if (existing == null) {
                kept[file.name] = file
                continue
            }
            val a = hashes.getOrPut(existing.absolutePath) { sha256(existing) }
            val b = hashes.getOrPut(file.absolutePath) { sha256(file) }
            if (a == b) {
                duplicates++
            } else {
                conflicts += "${file.name}: kept ${existing.parentFile.name}, dropped ${file.parentFile.name}"
            }
        }

        kept.values.forEach { it.copyTo(File(out, it.name), overwrite = true) }

        val totalMb = out.listFiles()!!.sumOf { it.length() } / 1024.0 / 1024.0
        logger.lifecycle(
            "bundleLibs: {} unique jars ({}) from {} candidates, {} duplicates collapsed, {} conflicts",
            kept.size, "%.1f MB".format(totalMb), candidates.size, duplicates, conflicts.size,
        )
        conflicts.forEach { logger.warn("bundleLibs conflict -> {}", it) }
    }
}

val bundleLibs = tasks.register<MergeLibs>("bundleLibs") {
    group = "bundle"
    description = "Merges shared runtime dependencies into build/bundle/libs, one copy each"
    dependsOn(stagedTasks)
    staged.from(stageRoot)
    outputDir.set(bundleRoot.map { it.dir("libs") })
}

val bundleModules = tasks.register<Sync>("bundleModules") {
    group = "bundle"
    description = "Copies thin module jars into build/bundle/modules"
    dependsOn(moduleJars.map { project(":$it").tasks.named("jar") })
    into(bundleRoot.map { it.dir("modules") })
    moduleJars.forEach { path ->
        from(project(":$path").layout.buildDirectory.dir("libs")) {
            include("*.jar")
            exclude("*-sources.jar", "*-javadoc.jar")
        }
    }
}

val bundleProxy = tasks.register<Sync>("bundleProxy") {
    group = "bundle"
    description = "Copies the Velocity plugin (fat by design, Velocity loads it standalone)"
    dependsOn(":velocity.extension:shadowJar")
    into(bundleRoot.map { it.dir("proxy") })
    from(project(":velocity.extension").layout.buildDirectory.dir("libs")) {
        include("SkyBlockProxy.jar")
    }
}

// Plain task, not Sync: Sync would delete the freshly staged libs/modules/proxy.
tasks.register("bundleManifest") {
    group = "bundle"
    description = "Writes main-class map and launch notes into the bundle"
    dependsOn(":bundleModules")
    doLast {
        val lines = moduleJars.mapNotNull { path ->
            val module = project(":$path")
            val mainClass = module.extensions.findByType(JavaApplication::class.java)
                ?.mainClass?.orNull
                ?: manualMainClasses[path]
                ?: return@mapNotNull null
            val jarName = module.tasks.named("jar").get().outputs.files.files
                .firstOrNull { it.name.endsWith(".jar") }?.name
                ?: return@mapNotNull null
            "$jarName=$mainClass"
        }
        val out = bundleRoot.get().asFile
        File(out, "main-classes.properties").writeText(
            "# module jar -> main class\n" + lines.joinToString("\n", postfix = "\n")
        )
    }
}

tasks.register("bundle") {
    group = "bundle"
    description = "Assembles the compressed runtime bundle"
    dependsOn(bundleModules, bundleLibs, bundleProxy, "bundleManifest")
    doLast {
        val dir = bundleRoot.get().asFile
        val libs = dir.resolve("libs").listFiles()?.size ?: 0
        val modules = dir.resolve("modules").listFiles()?.size ?: 0
        println("bundle: $modules module jars, $libs shared libs")
    }
}
