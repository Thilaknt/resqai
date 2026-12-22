import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()

val envStoreFile = System.getenv("ANDROID_KEYSTORE_PATH") ?: System.getenv("KEY_STORE_FILE")
val envStorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD") ?: System.getenv("KEY_STORE_PASSWORD")
val envKeyAlias = System.getenv("ANDROID_KEY_ALIAS") ?: System.getenv("KEY_ALIAS")
val envKeyPassword = System.getenv("ANDROID_KEY_PASSWORD") ?: System.getenv("KEY_PASSWORD")

val hasEnvSigning = !envStoreFile.isNullOrBlank() && 
                    !envStorePassword.isNullOrBlank() && 
                    !envKeyAlias.isNullOrBlank() && 
                    !envKeyPassword.isNullOrBlank()

val isProductionSigningConfigured = keystorePropertiesFile.exists() || hasEnvSigning

if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    println("[RELEASE SIGNING GATE] Production release signing key found in file: ${keystorePropertiesFile.name}")
} else if (hasEnvSigning) {
    println("[RELEASE SIGNING GATE] Production release signing credentials provided via environment variables.")
} else {
    val requireRelease = project.hasProperty("requireReleaseSigning") || 
                         System.getenv("REQUIRE_RELEASE_SIGNING") == "true"
    if (requireRelease) {
        throw GradleException(
            "FATAL: Release signing is strictly required, but neither 'android/key.properties' nor signing environment variables were found. " +
            "Cannot generate production release artifact without authorized signing credentials."
        )
    }
    println("********************************************************************************")
    println("[RELEASE SIGNING GATE] NOTICE: Production signing configuration not found.")
    println("Release build will be signed with ANDROID DEBUG CERTIFICATE for local testing.")
    println("DO NOT DISTRIBUTE THIS ARTIFACT AS A PRODUCTION RELEASE.")
    println("********************************************************************************")
}

android {
    namespace = "com.example.mobile_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            } else if (hasEnvSigning) {
                keyAlias = envKeyAlias
                keyPassword = envKeyPassword
                storeFile = file(envStoreFile)
                storePassword = envStorePassword
            }
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.mobile_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            if (isProductionSigningConfigured) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                signingConfig = signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
