// Runtime bundle: thin module jars + one shared libs/ directory.
// Keeps download size low by storing every third-party dependency exactly once.
//
// Each module collects its own runtime classpath locally (Gradle 9 forbids
// cross-project configuration resolution during parallel task execution),
// then the root project merges the staged directories.

import org.gradle.api.DefaultTask
import org.gradle.api.Project
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction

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
        logger.info("staged ${copied.size} runtime jars for $name")
    }
}

fun Project.registerRuntimeLibs(): String {
    val moduleDir = projectDir.name
    tasks.register<StageRuntimeLibs>("stageRuntimeLibs") {
        group = "bundle"
        classpath.from(configurations.getByName("runtimeClasspath"))
        outputDir.set(rootProject.layout.buildDirectory.dir("bundle-stage/$moduleDir"))
    }
    return "${project.path}:stageRuntimeLibs"
}

val stagedTasks = moduleJars.map { path ->
    project(":$path").registerRuntimeLibs()
}

val bundleLibs = tasks.register<Sync>("bundleLibs") {
    group = "bundle"
    description = "Merges shared runtime dependencies into build/bundle/libs"
    dependsOn(stagedTasks)
    into(bundleRoot.map { it.dir("libs") })
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
    from(stageRoot) {
        include("**/*.jar")
        includeEmptyDirs = false
    }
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
    dependsOn(":velocity.extension:shadowJar")
    into(bundleRoot.map { it.dir("proxy") })
    from(project(":velocity.extension").layout.buildDirectory.dir("libs")) {
        include("SkyBlockProxy.jar")
    }
}

tasks.register("bundle") {
    group = "bundle"
    description = "Assembles the compressed runtime bundle"
    dependsOn(bundleModules, bundleLibs, bundleProxy)
    doLast {
        val dir = bundleRoot.get().asFile
        val libs = dir.resolve("libs").listFiles()?.size ?: 0
        val modules = dir.resolve("modules").listFiles()?.size ?: 0
        println("bundle: $modules module jars, $libs shared libs")
    }
}
