plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cn.recorder.recorder_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cn.recorder.recorder_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // 录制核心：CameraX + effects（录制时烧水印）+ ZXing（离线条码识别，不依赖 Google 服务）
    dependencies {
        val camerax = "1.4.1"
        implementation("androidx.camera:camera-core:$camerax")
        implementation("androidx.camera:camera-camera2:$camerax")
        implementation("androidx.camera:camera-lifecycle:$camerax")
        implementation("androidx.camera:camera-video:$camerax")
        implementation("androidx.camera:camera-effects:$camerax")
        implementation("androidx.camera:camera-view:$camerax")
        implementation("com.google.zxing:core:3.5.3")
        testImplementation("junit:junit:4.13.2")
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
