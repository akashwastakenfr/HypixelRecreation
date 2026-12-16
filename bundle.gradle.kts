// Runtime bundle: thin module jars + one shared libs/ directory.
//
// Why: every service shadowJar re-ships the same third-party classes (~19 MB each).
// Storing each jar once turns a 529 MB runtime tree into something small enough to
// download in seconds.
//
// Constraints that shaped this file:
//  * Gradle 9 rejects task classes declared inside a .gradle.kts script
//    ("non-static inner class"), so everything below uses plain tasks with doLast.
//  * A project may not resolve another project's configuration while tasks run,
//    so each module stages its own runtimeClasspath into build/bundle-stage/<module>.
//  * Staged dirs are per module, so the merge must dedupe by name and verify hashes.
//
// No module uses shadow relocation or minimization (verified), so thin jars sharing
// one classpath behave exactly like the fat jars did.

import org.gradle.api.plugins.JavaApplication
import org.gradle.api.tasks.PathSensitivity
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

// Modules whose entry point is not exposed through the application plugin.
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

fun Project.registerRuntimeLibs(): String {
    val outDir = rootProject.layout.buildDirectory.dir("bundle-stage/${projectDir.name}")
    tasks.register("stageRuntimeLibs") {
        group = "bundle"
        val runtime = configurations.getByName("runtimeClasspath")
        inputs.files(runtime)
            .withPropertyName("runtimeClasspath")
            .withPathSensitivity(PathSensitivity.NONE)
        outputs.dir(outDir)
        doLast {
            val out = outDir.get().asFile
            out.deleteRecursively()
            out.mkdirs()

            val copied = mutableSetOf<String>()
            runtime.files
                .filter { it.isFile && it.name.endsWith(".jar") }
                .filterNot { it.name.contains("-sources") || it.name.contains("-javadoc") }
                .sortedBy { it.name }
                .forEach { file ->
                    if (copied.add(file.name)) file.copyTo(File(out, file.name), overwrite = true)
                }
            logger.info("staged {} runtime jars for {}", copied.size, name)
        }
    }
    return "${project.path}:stageRuntimeLibs"
}

val stagedTasks = moduleJars.map { path -> project(":$path").registerRuntimeLibs() }

val stagedTree = fileTree(stageRoot) { include("**/*.jar") }

val bundleLibs = tasks.register("bundleLibs") {
    group = "bundle"
    description = "Merges shared runtime dependencies into build/bundle/libs, one copy each"
    dependsOn(stagedTasks)
    inputs.files(stagedTree)
        .withPropertyName("stagedJars")
        .withPathSensitivity(PathSensitivity.NONE)
    val outDir = bundleRoot.map { it.dir("libs") }
    outputs.dir(outDir)
    doLast {
        val out = outDir.get().asFile
        out.deleteRecursively()
        out.mkdirs()

        // The game server depends on everything, so its jars win any conflict.
        // Different versions of the same artifact are the same conflict: dedupe by
        // artifact base name (version suffix stripped), preferring loader's copy.
        fun rank(dir: String) = if (dir == "loader") 0 else 1
        val versionSuffix = Regex("^(.*?)-(\\d[0-9A-Za-z._+\\-]*)$")
        fun baseName(fileName: String): String {
            val noJar = fileName.removeSuffix(".jar")
            return versionSuffix.matchEntire(noJar)?.groupValues?.get(1) ?: noJar
        }

        val candidates = stagedTree.files
            .filter { it.isFile && it.name.endsWith(".jar") }
            .sortedWith(compareBy<File>({ rank(it.parentFile.name) }, { it.name }, { it.parentFile.name }))

        val kept = LinkedHashMap<String, File>()
        val keptByBase = HashMap<String, File>()
        val hashes = HashMap<String, String>()
        val conflicts = mutableListOf<String>()
        var duplicates = 0

        for (file in candidates) {
            val base = baseName(file.name)
            val existing = keptByBase[base]
            if (existing == null) {
                kept[file.name] = file
                keptByBase[base] = file
                continue
            }
            if (existing.name != file.name) {
                conflicts += "${file.name}: dropped version (kept ${existing.name} from ${existing.parentFile.name})"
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

val bundleModules = tasks.register<Sync>("bundleModules") {
    group = "bundle"
    description = "Copies thin module jars into build/bundle/modules"
    dependsOn(moduleJars.map { project(":$it").tasks.named("jar") })
    into(bundleRoot.map { it.dir("modules") })
    moduleJars.forEach { path ->
        from(project(":$path").layout.buildDirectory.dir("libs")) {
            // Project-name prefix also keeps any shadow/fat jar out of modules/.
            include("${path.replace(':', '.')}-*.jar")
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
    description = "Writes the module-jar to main-class map"
    dependsOn(":bundleModules")
    outputs.upToDateWhen { false }
    doLast {
        val lines = moduleJars.mapNotNull { path ->
            val module = project(":$path")
            val mainClass = module.extensions.findByType(JavaApplication::class.java)
                ?.mainClass?.orNull
                ?: manualMainClasses[path]
                ?: return@mapNotNull null
            val prefix = path.replace(':', '.')
            val jar = module.layout.buildDirectory.dir("libs").get().asFile
                .listFiles { f: File -> f.name.startsWith("$prefix-") && f.name.endsWith(".jar") }
                ?.firstOrNull()
                ?: return@mapNotNull null
            "${jar.name}=$mainClass"
        }
        val out = bundleRoot.get().asFile
        out.mkdirs()
        File(out, "main-classes.properties").writeText(
            "# module jar -> main class\n" + lines.joinToString("\n", postfix = "\n")
        )
        logger.lifecycle("bundleManifest: {} entry points", lines.size)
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
