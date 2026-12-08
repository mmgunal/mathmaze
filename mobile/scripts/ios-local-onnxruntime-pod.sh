#!/usr/bin/env bash
# Builds a local `onnxruntime-c` CocoaPod and points ios/Podfile at it.
#
# Why: the pod's official download host (download.onnxruntime.ai) serves a
# certificate for *.azureedge.net, so `pod install` fails with curl error 60
# (https://github.com/microsoft/onnxruntime/issues/34408). The same iOS
# xcframework ships in Microsoft's signed NuGet package Microsoft.ML.OnnxRuntime,
# so the pod is assembled from that. The version is pinned to match
# onnxruntime-react-native in package.json (without a pin CocoaPods takes the
# newest onnxruntime-c).
#
# Run from mobile/ after `expo prebuild` and before `pod install`.
# Remove this step once the official host works again.
set -euo pipefail

ORT_VERSION="1.24.3"
# SHA-512 (base64) published by nuget.org for this exact package version.
NUPKG_SHA512="brjMic9KUW3XnGlHlDfc2M6RMqUI3Ykzp6pugj+LeidN08GyWPqXUGgSyRk4UdJ6tEMy9+i0AlHqVwNNkdCynA=="

MOBILE_DIR="$(pwd)"
WORK="$(mktemp -d)"
POD_DIR="$HOME/ort-local/onnxruntime-c"

curl -fsSL -o "$WORK/ort.nupkg" \
  "https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/${ORT_VERSION}/microsoft.ml.onnxruntime.${ORT_VERSION}.nupkg"

ACTUAL="$(openssl dgst -sha512 -binary "$WORK/ort.nupkg" | base64 | tr -d '\n')"
if [ "$ACTUAL" != "$NUPKG_SHA512" ]; then
  echo "NuGet package hash mismatch: $ACTUAL" >&2
  exit 1
fi

cd "$WORK"
unzip -q ort.nupkg runtimes/ios/native/onnxruntime.xcframework.zip LICENSE
unzip -q runtimes/ios/native/onnxruntime.xcframework.zip

rm -rf "$POD_DIR"
mkdir -p "$POD_DIR/Headers"
cp -R onnxruntime.xcframework LICENSE "$POD_DIR/"
cp onnxruntime.xcframework/ios-arm64/onnxruntime.framework/Headers/*.h "$POD_DIR/Headers/"
cp "$MOBILE_DIR/scripts/onnxruntime-c.podspec.json" "$POD_DIR/"

cd "$MOBILE_DIR"
PODFILE="ios/Podfile"
LINE="  pod 'onnxruntime-c', :path => '$POD_DIR'"
grep -q "use_expo_modules!" "$PODFILE" || { echo "use_expo_modules! not found in $PODFILE" >&2; exit 1; }
# Insert the local pod right after use_expo_modules! (inside the app target).
awk -v line="$LINE" '{ print } /use_expo_modules!/ && !done { print line; done = 1 }' "$PODFILE" > "$PODFILE.tmp"
mv "$PODFILE.tmp" "$PODFILE"
grep -n "onnxruntime-c" "$PODFILE"
echo "Local onnxruntime-c ${ORT_VERSION} pod ready at $POD_DIR"
