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

subprojects {
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompilationTask<*>>().configureEach {
        compilerOptions {
            val currentLang = languageVersion.orNull?.version
            if (currentLang != null && currentLang < "1.8") {
                languageVersion.set(org.jetbrains.kotlin.gradle.dsl.KotlinVersion.fromVersion("1.8"))
            }
            val currentApi = apiVersion.orNull?.version
            if (currentApi != null && currentApi < "1.8") {
                apiVersion.set(org.jetbrains.kotlin.gradle.dsl.KotlinVersion.fromVersion("1.8"))
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
