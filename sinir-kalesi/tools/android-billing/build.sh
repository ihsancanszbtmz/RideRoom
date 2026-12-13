#!/usr/bin/env bash
# Builds addons/sk_billing/bin/SKBilling.aar from src/ without Gradle:
#   ANDROID_SDK=... ./build.sh
# Needs: JDK 17+, Android SDK platform 36, the Godot android build template
# (android/build/libs/release/godot-lib.template_release.aar) and network access to
# dl.google.com for the Play Billing library (compile-only; the APK gets it through
# the export plugin's Gradle dependency).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SDK="${ANDROID_SDK:?set ANDROID_SDK}"
BILLING_VER=8.0.0
W="$(mktemp -d)"
curl -sfL -o "$W/billing.aar" "https://dl.google.com/android/maven2/com/android/billingclient/billing/$BILLING_VER/billing-$BILLING_VER.aar"
(cd "$W" && unzip -q -o billing.aar classes.jar && mv classes.jar billing.jar)
(cd "$W" && unzip -q -o "$ROOT/android/build/libs/release/godot-lib.template_release.aar" classes.jar && mv classes.jar godot.jar)
mkdir -p "$W/out"
javac --release 17 -nowarn -d "$W/out" \
	-cp "$SDK/platforms/android-36/android.jar:$W/billing.jar:$W/godot.jar" \
	$(find "$HERE/src" -name '*.java')
(cd "$W/out" && jar cf "$W/classes.jar" .)
cp "$HERE/AndroidManifest.xml" "$W/AndroidManifest.xml"
: > "$W/R.txt"
mkdir -p "$ROOT/addons/sk_billing/bin"
rm -f "$ROOT/addons/sk_billing/bin/SKBilling.aar"
(cd "$W" && zip -q -X "$ROOT/addons/sk_billing/bin/SKBilling.aar" AndroidManifest.xml classes.jar R.txt)
rm -rf "$W"
echo "built addons/sk_billing/bin/SKBilling.aar"
