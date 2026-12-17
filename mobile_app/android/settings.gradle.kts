pluginManagement {
    val flutterSdkPath = System.getenv("FLUTTER_ROOT")
        ?: System.getenv("flutter.sdk")
        ?: throw IllegalStateException(
            "FLUTTER_ROOT environment variable not set. " +
                "Pastikan Flutter SDK terinstall dan FLUTTER_ROOT di-set."
        )

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
