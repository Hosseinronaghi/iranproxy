from pathlib import Path

def configure(folder):
    gradle=folder/'build.gradle.kts'
    s=gradle.read_text()
    s=s.replace('keepDebugSymbols += "**/*.so"', 'excludes += setOf("**/libosslspeedtest.so","**/libosslutil.so"); keepDebugSymbols += setOf("**/libsingbox.so", "**/libxray.so")')
    s=s.replace('    buildTypes {','''    signingConfigs {
        if (!System.getenv("IRAN_KEYSTORE").isNullOrBlank()) {
            create("production") {
                storeFile = file(System.getenv("IRAN_KEYSTORE"))
                storePassword = System.getenv("IRAN_STORE_PASSWORD")
                keyAlias = System.getenv("IRAN_ALIAS")
                keyPassword = System.getenv("IRAN_KEY_PASSWORD")
            }
        }
    }
    buildTypes {''')
    s=s.replace('signingConfig = signingConfigs.getByName("debug")','''signingConfig = signingConfigs.findByName("production") ?: signingConfigs.getByName("debug")
            isShrinkResources = true
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")''')
    assert 'findByName("production")' in s
    gradle.write_text(s)
    (folder/'proguard-rules.pro').write_text('-keep class hev.htproxy.TProxyService { *; }\n-keep class org.iranproxy.iranproxy.Tunnel { *; }\n')
