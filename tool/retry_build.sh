#!/usr/bin/env bash
# Runs a command (normally `flutter build ...`) and, if it failed because a download was refused or timed out,
# waits and tries again (up to 3 tries). A real build error (compile error, bad code) is NOT retried: it fails at once.
# If the failure points at the Maven mirror helper (tool/harden_gradle.sh), the helper is removed and the build is retried without it.
#
#   tool/retry_build.sh flutter build apk --release
#
# RETRY_MAX (default 3) and RETRY_BASE_SECONDS (default 60; the wait is base x try number) can be changed.
set -uo pipefail

max="${RETRY_MAX:-3}"
base="${RETRY_BASE_SECONDS:-60}"
log="$(mktemp)"
mirror_script="${GRADLE_USER_HOME:-$HOME/.gradle}/init.d/maven-mirror.gradle"

for ((try = 1; try <= max; try++)); do
  "$@" 2>&1 | tee "$log"
  status="${PIPESTATUS[0]}"
  if [ "$status" -eq 0 ]; then
    exit 0
  fi
  # Safety net: if the failure is about the download mirror itself, drop the mirror and try again straight away.
  if [ "$try" -lt "$max" ] && [ -f "$mirror_script" ] && grep -qE "CentralMirror|maven-mirror\.gradle" "$log"; then
    echo "::warning title=Download mirror::The build failed because of the Maven mirror helper. Removing it and trying again without it."
    rm -f "$mirror_script"
    continue
  fi
  if [ "$try" -lt "$max" ] && grep -qiE "status code (429|50[0-9])|Too Many Requests|Could not (GET|HEAD)|Read timed out|Connection (reset|refused)|SocketTimeout|Gradle threw an error while downloading|Could not resolve (all artifacts|org\.|com\.|androidx\.|io\.)" "$log"; then
    wait=$((try * base))
    echo "::warning title=Download problem::Attempt $try of $max failed because a download was refused or timed out (usually a temporary Maven limit). Trying again in ${wait}s."
    sleep "$wait"
  else
    exit "$status"
  fi
done
exit 1
