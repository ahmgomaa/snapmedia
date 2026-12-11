plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.snapmedia.snapmedia"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.snapmedia.snapmedia"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            abiFilters += listOf("arm64-v8a", "armeabi-v7a")
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildFeatures {
        buildConfig = true
    }

    flavorDimensions += "engine"
    productFlavors {
        // Own site extractors only. Lean APK.
        create("native") {
            dimension = "engine"
            versionNameSuffix = "-native"
        }
        // Adds yt-dlp (youtubedl-android) and its ffmpeg module beside the own extractors.
        create("ytdlp") {
            dimension = "engine"
            versionNameSuffix = "-ytdlp"
        }
    }

    // AGP's release lint pass calls List.removeLast(), which only exists from
    // Java 21, while parsing webview_flutter_android's Kotlin doc comments. On
    // an older JDK that fails the release build with NoSuchMethodError before
    // R8 runs, so the pass is skipped there. CI builds on Java 21, where the
    // pass works, so it keeps running there and keeps its findings.
    if (JavaVersion.current() < JavaVersion.VERSION_21) {
        lint {
            checkReleaseBuilds = false
            abortOnError = false
        }
    }

    buildTypes {
        release {
            // Signed with the debug key so a personal build installs over the previous one.
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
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
    // Rhino runs YouTube's own player JavaScript on the device for the signature and n parameters.
    implementation("org.mozilla:rhino:1.7.15")
    // yt-dlp is compiled into the ytdlp flavor only; the native flavor has no Python runtime.
    "ytdlpImplementation"("io.github.junkfood02.youtubedl-android:library:0.13.2")
    "ytdlpImplementation"("io.github.junkfood02.youtubedl-android:ffmpeg:0.13.2")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("androidx.recyclerview:recyclerview:1.3.2")
}
