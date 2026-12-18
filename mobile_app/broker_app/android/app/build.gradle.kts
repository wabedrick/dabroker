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
