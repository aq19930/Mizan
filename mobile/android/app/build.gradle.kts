import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun readSigningValue(propertyKey: String, envKey: String): String? {
    val fromProps = keystoreProperties.getProperty(propertyKey)?.trim()
    if (!fromProps.isNullOrEmpty()) return fromProps
    val fromEnv = System.getenv(envKey)?.trim()
    if (!fromEnv.isNullOrEmpty()) return fromEnv
    return null
}

val releaseStoreFilePath = readSigningValue("storeFile", "MIZAN_UPLOAD_STORE_FILE")
val releaseStorePassword = readSigningValue("storePassword", "MIZAN_UPLOAD_STORE_PASSWORD")
val releaseKeyAlias = readSigningValue("keyAlias", "MIZAN_UPLOAD_KEY_ALIAS")
val releaseKeyPassword = readSigningValue("keyPassword", "MIZAN_UPLOAD_KEY_PASSWORD")
val resolvedReleaseStoreFile = releaseStoreFilePath?.let { path ->
    val candidate = file(path)
    if (candidate.exists()) candidate else rootProject.file(path)
}
val hasValidReleaseSigning =
    resolvedReleaseStoreFile != null &&
        resolvedReleaseStoreFile.exists() &&
        !releaseStorePassword.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPassword.isNullOrBlank()

val releaseSigningBlockMessage =
    "MIZAN release build blocked (SEC-13): external release signing credentials are required. " +
        "Provide mobile/android/key.properties (git-ignored) or set MIZAN_UPLOAD_STORE_FILE, " +
        "MIZAN_UPLOAD_STORE_PASSWORD, MIZAN_UPLOAD_KEY_ALIAS, and MIZAN_UPLOAD_KEY_PASSWORD. " +
        "Fallback to debug signing is disabled."

val isReleaseTaskRequested = gradle.startParameter.taskNames.any { taskName ->
    taskName.contains("Release", ignoreCase = true)
}

if (isReleaseTaskRequested && !hasValidReleaseSigning) {
    throw GradleException(releaseSigningBlockMessage)
}

gradle.taskGraph.whenReady {
    val hasReleaseTaskInGraph = allTasks.any { task ->
        val n = task.name
        n.contains("Release", ignoreCase = true) &&
            (n.startsWith("assemble", ignoreCase = true) ||
                n.startsWith("bundle", ignoreCase = true) ||
                n.startsWith("package", ignoreCase = true) ||
                n.startsWith("sign", ignoreCase = true))
    }
    if (hasReleaseTaskInGraph && !hasValidReleaseSigning) {
        throw GradleException(releaseSigningBlockMessage)
    }
}

android {
    namespace = "com.mizan.app.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.mizan.app.mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasValidReleaseSigning) {
            create("release") {
                storeFile = resolvedReleaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasValidReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                null
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
