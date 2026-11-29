allprojects {
    repositories {
        google()
        // Flutter's engine (io.flutter) is only in Flutter's own repository,
        // which the Flutter Gradle plugin adds after these two (a plugin such
        // as flutter_vodozemac adds another, unfiltered mavenCentral() after
        // that, so the order matters). Gradle asked Maven Central first and
        // got "429 Too Many Requests" on busy days, which failed the arm64
        // build in CI (helhetsgranskningen 2026-11).
        mavenCentral {
            content { excludeGroup("io.flutter") }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
