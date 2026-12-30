#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc -module-cache-path "$work/modules" Waypoint/Models/SelectedCoordinate.swift \
  Waypoint/Models/Journey.swift Waypoint/Services/JourneyRouter.swift \
  Tests/JourneyTests.swift -o "$work/tests"
"$work/tests" "$@"
