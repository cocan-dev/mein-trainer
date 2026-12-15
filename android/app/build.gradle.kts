import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// `--android-project-arg=idSuffix=speedtest` builds a copy of the app that
// installs beside the real one.
val idSuffix = project.findProperty("idSuffix") as String?

// The key that signs the app, made once by tool/make_signing_key.ps1. Without
// it a release is signed with this computer's debug key, which is enough to try
// the code but will not install over an app signed with the real one.
val keyFile = rootProject.file("key.properties")
val releaseKey = Properties().apply {
    if (keyFile.exists()) keyFile.reader().use { load(it) }
}

android {
    namespace = "dev.cocan.meintrainer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.cocan.meintrainer"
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

        manifestPlaceholders["appLabel"] = "Mein Trainer"
        if (idSuffix != null) {
            applicationIdSuffix = ".$idSuffix"
            manifestPlaceholders["appLabel"] =
                if (idSuffix == "tv") "Mein Trainer" else "Trainer $idSuffix"
        }
    }

    // `idSuffix=tv` is the app for the TV, built from lib/main_tv.dart.
    if (idSuffix == "tv") {
        sourceSets.getByName("release") {
            manifest.srcFile("src/tv/AndroidManifest.xml")
            kotlin.srcDir("src/tv/kotlin")
        }
    }

    // Flutter leaves out other phones' code of its own for a single-platform
    // build, but not that of plugins such as the map: leave it out as well.
    if (project.findProperty("target-platform") == "android-arm64") {
        packaging {
            jniLibs.excludes += listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
        }
    }

    signingConfigs {
        if (keyFile.exists()) {
            create("release") {
                storeFile = file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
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
