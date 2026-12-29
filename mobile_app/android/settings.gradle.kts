pluginManagement {
    val flutterSdkPath = System.getenv("FLUTTER_ROOT")
        ?: System.getenv("flutter.sdk")
        ?: run {
            val properties = java.util.Properties()
            val localPropsFile = java.io.File("local.properties")
            if (localPropsFile.exists()) {
                localPropsFile.inputStream().use { properties.load(it) }
                properties.getProperty("flutter.sdk")
            } else null
        }
        ?: throw IllegalStateException(
            "Flutter SDK tidak ditemukan. Set FLUTTER_ROOT env var atau flutter.sdk di local.properties."
        )

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
    id("com.google.gms.google-services") version "4.6.0" apply false
}

include(":app")
