// Runtime bundle: thin module jars + one shared libs/ directory.
// Keeps download size low by storing every third-party dependency exactly once.

import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.api.DefaultTask

val bundleRoot = layout.buildDirectory.dir("bundle")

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

abstract class BundleLibsTask : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val classpath: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun bundle() {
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
        logger.lifecycle("bundleLibs: ${copied.size} jars")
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

val bundleLibs = tasks.register<BundleLibsTask>("bundleLibs") {
    group = "bundle"
    description = "Collects dependencies shared by every runtime module"
    classpath.from(moduleJars.map { project(":$it").configurations.getByName("runtimeClasspath") })
    outputDir.set(bundleRoot.map { it.dir("libs") })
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
