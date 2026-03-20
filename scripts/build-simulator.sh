#!/bin/bash
# Build Eureka for iOS Simulator (avoids development team requirement for simulator).
# Usage: ./scripts/build-simulator.sh
set -e
cd "$(dirname "$0")/.."
xcodebuild -scheme Eureka \
  -destination 'generic/platform=iOS Simulator' \
  -allowProvisioningUpdates \
  build
