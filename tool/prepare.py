"""Run at the repository root with Flutter 3.50.4 and Python 3.12+."""
from pathlib import Path as P
import hashlib,json,os,shutil,subprocess,sys,tarfile,tempfile,zipfile
target=sys.argv[1]
assert target in ('android','macos','windows','test')
def run(*cmd):
    subprocess.run(list(map(str,cmd)),check=True)
def download(url,dest,sha):
    if not dest.exists() or hashlib.sha256(dest.read_bytes()).hexdigest()!=sha:
        run('curl','-fsSL','--retry','3',url,'-o',dest)
    if hashlib.sha256(dest.read_bytes()).hexdigest()!=sha: raise ValueError(dest)
def replace(file,a,b):
    f=P(file)
    text=f.read_text(encoding='utf8')
    if a not in text:raise ValueError(file)
    f.write_text(text.replace(a,b),encoding='utf8')
cache=P('build/tool').resolve()
cache.mkdir(parents=True,exist_ok=True)
P('assets').mkdir(exist_ok=True)
download('https://raw.githubusercontent.com/google/fonts/main/ofl/vazirmatn/Vazirmatn%5Bwght%5D.ttf',P('assets/Vazirmatn.ttf'),'696249a2c74b39ffdef55de4df2809c5b639d3ff80d618d8160a095d2fd49dca')
if target!='test':
    if P(target).exists():raise SystemExit('Use a clean checkout. Refusing to replace a runner.')
    with tempfile.TemporaryDirectory() as temp:
        run(shutil.which('flutter'),'create','--no-pub','--project-name','iranproxy','--org','org.iranproxy','--platforms='+target,temp)
        shutil.copytree(P(temp)/target,target)
if target=='android':
    root=P('android/app/src/main')
    dest=root/'kotlin/org/iranproxy/iranproxy'
    for f in P('native').glob('*.kt'):shutil.copy(f,dest)
    replace(root/'AndroidManifest.xml','<queries>','''<queries>
        <intent>
            <action android:name="android.intent.action.MAIN"/>
            <category android:name="android.intent.category.LAUNCHER"/>
        </intent>''')
    replace(root/'AndroidManifest.xml','<application','''<uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"/>
    <application android:allowBackup="false" android:extractNativeLibs="true"''')
    replace(root/'AndroidManifest.xml','<activity','''<service android:name=".Tunnel" android:exported="false" android:permission="android.permission.BIND_VPN_SERVICE" android:foregroundServiceType="specialUse">
        <intent-filter><action android:name="android.net.VpnService"/></intent-filter>
        <property android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE" android:value="User requested VPN"/>
        </service>
        <activity''')
    for styles in (root/'res').glob('values*/styles.xml'):
        replace(styles,'@android:style/Theme.Light.NoTitleBar' if 'Theme.Light.NoTitleBar' in styles.read_text() else '@android:style/Theme.Black.NoTitleBar','Theme.AppCompat.DayNight.NoActionBar')
    replace(root/'AndroidManifest.xml','android:label="iranproxy"','android:label="IranProxy"')
    replace('android/app/build.gradle.kts','minSdk = flutter.minSdkVersion','minSdk = 29')
    replace('android/app/build.gradle.kts','android {','android {\n    packaging { jniLibs { useLegacyPackaging = true; keepDebugSymbols += "**/*.so" } }')
    from android_packaging import configure
    configure(P('android/app'))
    folder=root/'jniLibs/arm64-v8a'
    folder.mkdir(parents=True)
    h=cache/'hev.tar.xz'
    download('https://github.com/heiher/hev-socks5-tunnel/releases/download/2.21.0/hev-socks5-tunnel-2.21.0.tar.xz',h,'c44024187f71ddcda046e719aae4176db53838601c0b76e92457046ef56c59fc')
    with tarfile.open(h) as z:z.extractall(cache,filter='data')
    src=cache/'hev-socks5-tunnel-2.21.0'
    ndk=P(os.environ['ANDROID_HOME'])/'ndk/28.2.13676358/ndk-build'
    run(ndk,'-C',src,'NDK_PROJECT_PATH=.','APP_BUILD_SCRIPT=Android.mk','NDK_APPLICATION_MK=Application.mk','APP_ABI=arm64-v8a','-j2')
    shutil.copy(src/'libs/arm64-v8a/libhev-socks5-tunnel.so',folder)
elif target=='macos':
    shutil.copy('native/AppDelegate.swift','macos/Runner/AppDelegate.swift')
    for file in P('macos/Runner').glob('*.entitlements'):
        replace(file,'<key>com.apple.security.app-sandbox</key>','<key>com.apple.security.network.client</key>')
    replace('macos/Runner/Info.plist','<dict>','<dict>\n<key>NSCameraUsageDescription</key><string>Scan a proxy profile QR code</string><key>CFBundleDisplayName</key><string>IranProxy</string>')
elif target=='windows':
    from windows_runner import prepare
    prepare('windows')
pins=json.loads(P('tool/digests.json').read_text())
for key in {'test':['linux-amd64'],'android':['android-arm64'],'windows':['windows-amd64'],'macos':['darwin-arm64','darwin-amd64']}[target]:
    x={'linux-amd64':'linux-64','windows-amd64':'windows-64','android-arm64':'android-arm64-v8a','darwin-arm64':'macos-arm64-v8a','darwin-amd64':'macos-64'}[key]
    for name,repo,file in [('xray','XTLS/Xray-core/releases/download/v26.12.31','Xray-'+x+'.zip'),('sing-box','SagerNet/sing-box/releases/download/v1.14.13','sing-box-1.14.13-'+key+('.zip' if target=='windows' else '.tar.gz'))]:
        archive=cache/file
        download('https://github.com/'+repo+'/'+file,archive,pins[file])
        suffix='.exe' if target=='windows' else ''
        dst=cache/(name+suffix+('-'+key if target=='macos' else ''))
        if target=='android':dst=folder/('lib'+name.replace('-','')+'.so')
        if file.endswith('.zip'):
            with zipfile.ZipFile(archive) as z:
                item=next(n for n in z.namelist() if P(n).name.lower()==name+suffix)
                dst.write_bytes(z.read(item))
        else:
            with tarfile.open(archive) as z:
                item=next(n for n in z.getnames() if P(n).name==name)
                dst.write_bytes(z.extractfile(item).read())
        dst.chmod(0o755)
if target=='macos':
    for name in ('sing-box','xray'):
        run('lipo','-create',cache/(name+'-darwin-amd64'),cache/(name+'-darwin-arm64'),'-output',cache/name)
