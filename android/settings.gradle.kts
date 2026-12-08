pluginManagement {
    repositories {
        google()
        gradlePluginPortal()
        mavenCentral()
    }
    plugins {
        id("com.android.application") version "8.7.3"
        id("org.jetbrains.kotlin.android") version "2.1.0"
        id("org.jetbrains.kotlin.jvm") version "2.1.0"
        id("org.jetbrains.kotlin.plugin.compose") version "2.1.0"
        id("org.jetbrains.kotlin.plugin.serialization") version "2.1.0"
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "SmartAF"

// Logik ohne Android (Feeds, Zusammenfassen, Länder, Lernpakete …), mit Tests, die auch ohne Android-SDK laufen
include(":core")
// Die App selbst. `-PnurCore` lässt sie weg (zum Testen von core ohne Android-SDK).
if (!providers.gradleProperty("nurCore").isPresent) include(":app")
