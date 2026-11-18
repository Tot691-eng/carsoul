plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// FCM: подключаем Google Services только если есть google-services.json
val googleServicesJson = file("google-services.json")
if (googleServicesJson.exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.example.car_soul_flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Нужно для flutter_local_notifications (java.time на старых API).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.car_soul_flutter"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // yandex_mapkit 4.x требует minSdk 26
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Только современные телефоны. Эмулятор (x86_64) и старые 32-битные
        // аппараты (armeabi-v7a) в APK не кладём.
        ndk {
            abiFilters.clear()
            abiFilters += listOf("arm64-v8a")
        }
    }

    androidResources {
        noCompress += listOf("tflite")
    }

    signingConfigs {
        getByName("debug") {
            val localDebugKeystore = file("debug.keystore")
            if (localDebugKeystore.exists()) {
                storeFile = localDebugKeystore
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
            // minSdk 26 выключает JAR-подпись. Часть установщиков тогда пишет
            // «пакет недействителен», хотя схема v2 на месте.
            enableV1Signing = true
            enableV2Signing = true
            enableV3Signing = true
        }
    }

    buildTypes {
        debug {
            ndk {
                abiFilters.clear()
                abiFilters += listOf("arm64-v8a")
            }
        }
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            ndk {
                abiFilters.clear()
                abiFilters += listOf("arm64-v8a")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // Yandex MapKit — нужен для MainApplication.kt (MapKitFactory.setApiKey)
    implementation("com.yandex.android:maps.mobile:4.22.0-full")
    implementation("com.google.android.gms:play-services-location:21.3.0")

    // ML Kit Text Recognition: дополнительные языковые опции.
    // Плагин google_mlkit_text_recognition ссылается на них, и при R8 сборке release
    // они должны присутствовать на classpath, иначе получаем "Missing classes detected while running R8".
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
}

flutter {
    source = "../.."
}

// Плагин Flutter при подключении снова прописывает все архитектуры.
// Повторяем фильтр после оценки проекта, чтобы в APK остался только arm64-v8a.
afterEvaluate {
    extensions.configure<com.android.build.api.dsl.ApplicationExtension>("android") {
        buildTypes.configureEach {
            ndk.abiFilters.clear()
            ndk.abiFilters.add("arm64-v8a")
        }
    }
}
