import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val existingReleaseApplicationId = "com.attendify.mobile"
val releaseApplicationId = providers.gradleProperty("ATTENDIFY_APPLICATION_ID").orNull
val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) signingFile.inputStream().use { signingProperties.load(it) }
fun signingValue(property: String, environment: String): String? =
    providers.environmentVariable(environment).orNull ?: signingProperties.getProperty(property)

val releaseStoreFile = signingValue("storeFile", "ATTENDIFY_STORE_FILE")
val releaseStorePassword = signingValue("storePassword", "ATTENDIFY_STORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "ATTENDIFY_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "ATTENDIFY_KEY_PASSWORD")
val releaseSigningReady = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { property ->
        when (property) {
            "storeFile" -> releaseStoreFile
            "storePassword" -> releaseStorePassword
            "keyAlias" -> releaseKeyAlias
            else -> releaseKeyPassword
        }?.isNotBlank() == true
    }

android {
    namespace = "com.example.attendance_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = releaseApplicationId ?: "com.example.attendance_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = rootProject.file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            if (releaseSigningReady) signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}

// Development builds remain usable; distribution must never silently use debug signing.
tasks.matching { it.name in listOf("validateSigningRelease", "packageRelease", "bundleRelease") }.configureEach {
    doFirst {
        check(releaseApplicationId == existingReleaseApplicationId) {
            "Set ATTENDIFY_APPLICATION_ID=$existingReleaseApplicationId for release builds."
        }
        check(releaseSigningReady && rootProject.file(releaseStoreFile ?: "").isFile) {
            "Configure a valid release keystore and credentials in android/key.properties or ATTENDIFY_* environment variables."
        }
    }
}
