plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.ahmad.voltekeeper"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.ahmad.voltekeeper"
        minSdk = 33
        targetSdk = 35
        versionCode = 27
        versionName = "1.4.20"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            // Installed as a system app by the module; any signature works (privileged
            // permissions are granted through the privapp-permissions whitelist).
            signingConfig = signingConfigs.getByName("debug")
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
        abortOnError = false
        checkReleaseBuilds = false
    }
}
