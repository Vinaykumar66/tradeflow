// android/build.gradle.kts – ROOT build file (2026-12-28, Flutter 3.35 template).
// No plugins { } block here: the Flutter plugin is applied only in
// android/app/build.gradle.kts. Applying it here too gives
// "Cannot add task 'generateLockfiles' as a task with that name already exists".
allprojects {
    repositories {
        google()
        mavenCentral()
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
