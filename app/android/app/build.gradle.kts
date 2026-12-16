plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.nocturne.sigaplansia"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.nocturne.sigaplansia"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(23, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Android may receive an FCM notification before the Flutter engine
        // starts. Populate FirebaseInitProvider only for the cloud entry point.
        if (project.findProperty("target")?.toString()?.substringAfterLast('/')
                ?.substringAfterLast('\\') == "main_cloud.dart") {
            val options = rootProject.file("../lib/firebase_options.dart").readText()
                .substringAfter("static const FirebaseOptions android = FirebaseOptions(", "")
                .substringBefore(");")
            mapOf(
                "google_app_id" to "appId",
                "google_api_key" to "apiKey",
                "gcm_defaultSenderId" to "messagingSenderId",
                "project_id" to "projectId",
                "google_storage_bucket" to "storageBucket",
            ).forEach { (resource, field) ->
                val value = Regex("""\b$field\s*:\s*['"]([^'"]+)['"]""")
                    .find(options)?.groupValues?.get(1)
                if (value != null) {
                    resValue("string", resource, value)
                } else {
                    require(field == "storageBucket") { "Missing Android Firebase option $field" }
                }
            }
        }
    }

    buildFeatures {
        resValues = true
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
