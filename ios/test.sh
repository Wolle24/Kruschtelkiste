#!/bin/bash
# Builds the app and runs all tests in a simulator on this Mac, against a server with sample data on port 8080.
# Usage: ./test.sh ["iPhone 17" | "iPad Air" | …]
set -eo pipefail
cd "$(dirname "$0")"
KIND=${1:-iPhone 17}
for tool in go jq xcodebuild; do command -v $tool > /dev/null || { echo "Es fehlt: $tool"; exit 1; }; done
# Someone else's server on this port would get the test data.
if curl -s -o /dev/null localhost:8080; then echo "Port 8080 ist schon belegt."; exit 1; fi
# A simulator of its own, so nothing changes on the ones you use.
read -r TYPE RUNTIME <<< "$(xcrun simctl list devices available -j | jq -r --arg kind "$KIND" '[.devices | to_entries[] | select(.key | contains("iOS")) | .key as $os | .value[] | select(.name | startswith($kind)) | "\(.deviceTypeIdentifier) \($os)"] | last // empty')"
[ -n "$TYPE" ] || { echo "Kein Simulator für „$KIND“."; exit 1; }
DEVICE=$(xcrun simctl create "Kruschtelkiste-Test" "$TYPE" "$RUNTIME")
trap 'xcrun simctl shutdown "$DEVICE" 2> /dev/null; xcrun simctl delete "$DEVICE"; pkill -f /tmp/kk-test/server' EXIT
OUT=$(mktemp -d)
CODE=$(./testserver.sh)
xcrun simctl bootstatus "$DEVICE" -b > /dev/null
echo "Bilder und Ergebnis: $OUT"
STATUS=0
TEST_RUNNER_BOX_CODE=$CODE xcodebuild test -project Kruschtelkiste.xcodeproj -scheme Kruschtelkiste \
  -destination "id=$DEVICE" -derivedDataPath build -resultBundlePath "$OUT/result.xcresult" -parallel-testing-enabled NO \
  -testLanguage de -testRegion DE > "$OUT/log" 2>&1 || STATUS=$?
grep -E "error:|Test Case.*(passed|failed|skipped)|TEST (SUCCEEDED|FAILED)|BUILD FAILED" "$OUT/log" | sort -u || true
xcrun xcresulttool export attachments --path "$OUT/result.xcresult" --output-path "$OUT/shots" > /dev/null || true
exit $STATUS
