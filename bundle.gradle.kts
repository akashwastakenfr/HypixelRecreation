// Runtime bundle: thin module jars + one shared libs/ directory.
// Keeps download size low by storing every third-party dependency exactly once.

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

val moduleJarTasks = moduleJars.map { path ->
    project(":$path").tasks.named("jar")
}

val bundleModules = tasks.register<Sync>("bundleModules") {
    group = "bundle"
    description = "Copies thin module jars into build/bundle/modules"
    dependsOn(moduleJarTasks)
    into(bundleRoot.map { it.dir("modules") })
    moduleJars.forEach { path ->
        from(project(":$path").layout.buildDirectory.dir("libs")) {
            include("*.jar")
            exclude("*-sources.jar", "*-javadoc.jar")
        }
    }
}

val bundleLibs = tasks.register<Sync>("bundleLibs") {
    group = "bundle"
    description = "Collects dependencies shared by every runtime module"
    into(bundleRoot.map { it.dir("libs") })
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
    moduleJars.filter { it != "loader" }.forEach { path ->
        val runtime = project(":$path").configurations.getByName("runtimeClasspath")
        from(runtime) {
            exclude("*-sources.jar", "*-javadoc.jar")
        }
    }
    // The game server pulls the widest dependency set.
    from(project(":loader").configurations.getByName("runtimeClasspath")) {
        exclude("*-sources.jar", "*-javadoc.jar")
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
