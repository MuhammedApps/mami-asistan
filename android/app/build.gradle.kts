plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.muhammedapps.mamiasistan"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications için gerekli.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.muhammedapps.mamiasistan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 35 // Android 15 ve üzeri
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Connect ile aynı değişken adları; yoksa debug anahtarı kullanılır.
    val keystore = System.getenv("SIGNING_KEYSTORE_FILE")
    if (keystore != null) {
        signingConfigs {
            create("release") {
                storeFile = file(keystore)
                storePassword = System.getenv("SIGNING_PASSWORD")
                keyPassword = System.getenv("SIGNING_PASSWORD")
                keyAlias = System.getenv("SIGNING_KEY_ALIAS") ?: "connect"
            }
        }
    }

    packaging {
        jniLibs {
            // Dinleme ve ses kitaplıklarının ortak dosyası.
            pickFirsts += "**/libc++_shared.so"
            // Android 15 telefonlar 64 bit ARM'dır; diğerleri APK'yı şişirir.
            excludes += listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
        }
    }

    // Android lint, image_picker_android üzerinde kendi hatasıyla çöküyor
    // (NoSuchMethodError, JavaDocParser). Sürüm derlemesinde atlanır.
    lint {
        checkReleaseBuilds = false
    }

    buildTypes {
        release {
            // Kişisel kurulum için debug anahtarıyla imzalanır. Mağaza için
            // kendi anahtarınızı tanımlayın (bkz. docs/KURULUM.md).
            signingConfig = signingConfigs.getByName(if (keystore != null) "release" else "debug")
            // JNA ve Vosk yansıma kullanır; küçültmede silinmemeli.
            proguardFiles("proguard-rules.pro")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Çevrimdışı "uyandırma sözcüğü" tanıma (Apache 2.0).
    implementation("com.alphacephei:vosk-android:0.3.75@aar")
    implementation("net.java.dev.jna:jna:5.18.1@aar")
}
