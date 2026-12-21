plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "br.com.jvsimulados.jv_simulados_flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "br.com.jvsimulados.jv_simulados_flutter.beta"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val signingFile = System.getenv("JV_ANDROID_KEYSTORE")
    if (!signingFile.isNullOrBlank()) {
        signingConfigs.create("distribution") {
            storeFile = file(signingFile)
            storePassword = System.getenv("JV_ANDROID_STORE_PASSWORD")
                ?: error("JV_ANDROID_STORE_PASSWORD is required")
            keyAlias = System.getenv("JV_ANDROID_KEY_ALIAS")
                ?: error("JV_ANDROID_KEY_ALIAS is required")
            keyPassword = System.getenv("JV_ANDROID_KEY_PASSWORD")
                ?: error("JV_ANDROID_KEY_PASSWORD is required")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(
                if (signingFile.isNullOrBlank()) "debug" else "distribution"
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
