import com.google.gms.googleservices.GoogleServicesPlugin.MissingGoogleServicesStrategy
import java.io.File

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// Build tanpa google-services.json (mis. CI / mode demo) tetap berhasil;
// letakkan file tersebut di folder ini untuk mengaktifkan FCM.
googleServices {
    missingGoogleServicesStrategy = MissingGoogleServicesStrategy.WARN
}

// ---------------------------------------------------------------------------
// Release signing.
//
// Nilai diambil dari environment variable agar kredensial tidak pernah masuk
// repository. CI/CD mengisi keempat variabel ini dari GitHub Secrets.
// Build lokal tanpa variabel tersebut otomatis memakai debug keystore supaya
// `flutter run --release` tetap berjalan.
// ---------------------------------------------------------------------------
val keystorePathEnv: String? = System.getenv("KEYSTORE_PATH")
val keystorePasswordEnv: String? = System.getenv("KEYSTORE_PASSWORD")
val keyAliasEnv: String? = System.getenv("KEY_ALIAS")
val keyPasswordEnv: String? = System.getenv("KEY_PASSWORD")

val keystoreFile: File? = keystorePathEnv
    ?.takeIf { it.isNotBlank() }
    ?.let { rawPath ->
        val candidate = File(rawPath)
        if (candidate.isAbsolute) candidate else File(projectDir, rawPath)
    }

val hasReleaseSigning: Boolean = keystoreFile != null &&
    keystoreFile.exists() &&
    !keystorePasswordEnv.isNullOrBlank() &&
    !keyAliasEnv.isNullOrBlank() &&
    !keyPasswordEnv.isNullOrBlank()

android {
    namespace = "com.lapakjajanan.lapak_jajanan"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.lapakjajanan.lapak_jajanan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasReleaseSigning) {
                storeFile = keystoreFile
                storePassword = keystorePasswordEnv
                keyAlias = keyAliasEnv
                keyPassword = keyPasswordEnv
            }
        }
    }

    buildTypes {
        release {
            // Gunakan keystore rilis bila semua environment variable tersedia;
            // jika tidak, fallback ke debug signing agar build lokal aman.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

// Nama file APK konsisten antara build lokal dan CI, tanpa spasi agar aman
// di URL unduhan: Lapak-Jajanan-v<versi>-<buildType>.apk.
androidComponents {
    onVariants { variant ->
        variant.outputs.forEach { output ->
            output.outputFileName.set(
                "Lapak-Jajanan-v${output.versionName.get().split('+').first()}-${variant.name}.apk",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
