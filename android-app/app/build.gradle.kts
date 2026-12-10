plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.usbdeck.phone"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.usbdeck.phone"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    // always the same key: a new APK installs over the old one (no uninstall needed)
    signingConfigs {
        create("usbdeck") {
            storeFile = file("usbdeck.keystore")
            storePassword = "usbdeck123"
            keyAlias = "usbdeck"
            keyPassword = "usbdeck123"
        }
    }

    buildTypes {
        getByName("debug") {
            signingConfig = signingConfigs.getByName("usbdeck")
        }
        getByName("release") {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("usbdeck")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}
