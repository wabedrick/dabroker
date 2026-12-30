import java.util.Base64

plugins {
    id("com.android.application")
    // AGP 9 supplies built-in Kotlin; no separate Kotlin Android plugin is needed.
    // The Flutter Gradle Plugin must be applied after the Android plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseStoreFile = providers.environmentVariable("BROKER_ANDROID_KEYSTORE")
val releaseStorePassword = providers.environmentVariable("BROKER_ANDROID_STORE_PASSWORD")
val releaseAlias = providers.environmentVariable("BROKER_ANDROID_KEY_ALIAS")
val releaseKeyPassword = providers.environmentVariable("BROKER_ANDROID_KEY_PASSWORD")
val releaseSigningAvailable = listOf(releaseStoreFile, releaseStorePassword, releaseAlias, releaseKeyPassword)
    .all { it.isPresent }

android {
    namespace = "com.example.broker_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        // The published app ID (also registered with Firebase). The Kotlin
        // namespace above is only the code package and stays as it is.
        applicationId = "com.dabroker.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningAvailable) {
            create("release") {
                storeFile = file(releaseStoreFile.get())
                storePassword = releaseStorePassword.get()
                keyAlias = releaseAlias.get()
                keyPassword = releaseKeyPassword.get()
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
    }
}

flutter {
    source = "../.."
}

// A build people install carries only the address file of its own environment
// (--dart-define=APP_ENV=...), never a developer's or another server's.
val appEnvironment = ((findProperty("dart-defines") as String?) ?: "")
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .firstOrNull { it.startsWith("APP_ENV=") }
    ?.substringAfter("=")
    ?.trim()
    ?.lowercase()
    .let { mapOf("prod" to "production", "stage" to "staging")[it] ?: it ?: "" }
tasks.matching { it.name == "copyFlutterAssetsRelease" }.configureEach {
    val environment = appEnvironment
    inputs.property("appEnvironment", environment)
    doLast {
        outputs.files.asFileTree
            .matching {
                include("flutter_assets/assets/config/*.json")
                exclude("flutter_assets/assets/config/$environment.json")
            }
            .forEach { it.delete() }
    }
}
