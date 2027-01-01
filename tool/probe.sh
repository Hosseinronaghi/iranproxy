set -euo pipefail
sdktools=$(dirname "$(find "$ANDROID_HOME/build-tools" -name apksigner | sort -V | tail -1)")
javac --release 8 -d . tool/ReadSite.java
"$sdktools/d8" --min-api 29 --output site.jar ReadSite.class
device push site.jar /data/local/tmp/site.jar
device shell chmod 444 /data/local/tmp/site.jar
for port in 31485 31487 31488; do device reverse tcp:$port tcp:$port; done
device shell input keyevent 82
site(){
  device shell 'CLASSPATH=/data/local/tmp/site.jar app_process /system/bin ReadSite' |tee out
  grep -q 'QA verified HTTPS' out
}
stream(){
  device shell "(echo ping; sleep 1) | toybox nc -w 8 $1 31486" |tee ncres || true
  grep -q 'iranproxy-vpn-verified' ncres
}
