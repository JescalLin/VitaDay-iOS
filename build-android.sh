#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
if [[ ! -d "$sdk/build-tools" ]]; then
  echo "Set ANDROID_HOME to an Android SDK with API 35 and build tools"
  exit 1
fi
bt="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | grep -E '/[0-9]+\.[0-9]+\.[0-9]+$' | sort | tail -1)"
jarfile="$(find "$sdk/platforms" -name android.jar | grep -E '/android-[0-9]+/android.jar$' | sort | tail -1)"
echo "Using $bt and $jarfile"
if [[ -x /usr/libexec/java_home ]]; then
  JAVA_HOME="$(/usr/libexec/java_home -v 17 2>/dev/null || /usr/libexec/java_home)"
  export JAVA_HOME
  export PATH="$JAVA_HOME/bin:$PATH"
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/res/drawable-nodpi" "$tmp/classes" "$tmp/assets" "$tmp/dex" dist
cp VitaSport.png "$tmp/res/drawable-nodpi/vitasport.png"
cp App/Vita.html App/Playlist.html "$tmp/assets/"
"$bt/aapt2" compile --dir "$tmp/res" -o "$tmp/res.zip"
"$bt/aapt2" link -I "$jarfile" --manifest AndroidManifest.xml -A "$tmp/assets" -o "$tmp/raw.apk" "$tmp/res.zip"
javac -encoding UTF-8 --release 8 -classpath "$jarfile" -d "$tmp/classes" MainActivity.java HealthReader.java
jar cf "$tmp/classes.jar" -C "$tmp/classes" .
"$bt/d8" --lib "$jarfile" --min-api 28 --output "$tmp/dex" "$tmp/classes.jar"
(cd "$tmp/dex" && zip -q "$tmp/raw.apk" classes*.dex)
"$bt/zipalign" -f 4 "$tmp/raw.apk" "$tmp/aligned.apk"
if [[ -n "${VITADAY_ANDROID_KEYSTORE:-}" ]]; then
 python3 -c 'import sys,base64,os;open(sys.argv[1],"wb").write(base64.b64decode(os.environ["VITADAY_ANDROID_KEYSTORE"]))' "$tmp/signer.p12"
else
 export VITADAY_SIGN_PASS="$(openssl rand -hex 22)"
 keytool -genkeypair -alias vitaday -dname "CN=VitaDay Personal" -keystore "$tmp/signer.p12" -storetype PKCS12 -storepass:env VITADAY_SIGN_PASS -keyalg RSA -keysize 2048 -validity 10000
fi
"$bt/apksigner" sign --ks "$tmp/signer.p12" --ks-pass env:VITADAY_SIGN_PASS --out dist/VitaDay.apk "$tmp/aligned.apk"
"$bt/apksigner" verify --verbose dist/VitaDay.apk
