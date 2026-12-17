pluginManagement {
    val flutterSdkPath: String? = run {
        // 1) Coba baca dari local.properties (development lokal, boleh tidak ada di CI)
        val props = java.util.Properties()
        val localPropsFile = projectDir.resolve("local.properties")
        if (localPropsFile.exists()) {
            localPropsFile.inputStream().use { props.load(it) }
            val sdk = props.getProperty("flutter.sdk")
            if (sdk.isNotBlank()) sdk else null
        } else null
    }
        // 2) Fallback ke environment variable FLUTTER_ROOT (GitHub Actions / CI)
        ?: System.getenv("FLUTTER_ROOT")
        ?: System.getenv("flutter.sdk")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }

    // Sertakan Flutter Gradle plugin dari SDK bila tersedia
    if (flutterSdkPath != null) {
        includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
