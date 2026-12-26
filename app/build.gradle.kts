plugins {
    id("com.android.application")
}

android {
    namespace = "me.muhammed.storieschats"
    compileSdk = 36

    defaultConfig {
        // The app's permanent ID. To phones, an app with a different ID is a different app.
        applicationId = "me.muhammed.needles"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation("androidx.activity:activity:1.10.1")
    implementation("androidx.core:core:1.16.0")
    implementation("androidx.webkit:webkit:1.14.0")
}
