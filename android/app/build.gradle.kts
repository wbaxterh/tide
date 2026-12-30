plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    sourceSets["main"].assets.srcDir("../../assets")
    namespace = "com.hubersoftware.sudoku"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    defaultConfig {
        applicationId = providers.environmentVariable("TIDE_APP_ID").getOrElse("com.hubersoftware.sudoku")
        manifestPlaceholders["tideName"] = providers.environmentVariable("TIDE_APP_NAME").getOrElse("Sudoku")
        minSdk = 28
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // The upload key never lives in the repository. scripts/android-build.sh release reads it
    // from the environment, and without it signs with the debug key so the build can be tested.
    val keystore = System.getenv("TIDE_KEYSTORE")
    signingConfigs {
        System.getenv("TIDE_CI_DEBUG_STORE")?.let { path ->
            getByName("debug") { storeFile = file(path) }
        }
        if (keystore != null) {
            create("upload") {
                storeFile = file(keystore)
                storePassword = System.getenv("TIDE_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("TIDE_KEY_ALIAS")
                keyPassword = System.getenv("TIDE_KEY_PASSWORD") ?: System.getenv("TIDE_KEYSTORE_PASSWORD")
            }
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.getByName(if (keystore != null) "upload" else "debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures {
        compose = true
    }
}

dependencies {
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.ui:ui")

    // The accessibility audit: scripts/android-audit.sh.
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
    androidTestImplementation("com.google.android.apps.common.testing.accessibility.framework:accessibility-test-framework:4.1.1")
    androidTestImplementation("com.google.guava:guava:33.3.1-android") // the framework returns Guava collections
}
