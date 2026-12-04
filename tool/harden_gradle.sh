#!/usr/bin/env bash
# Makes Gradle downloads in CI survive Maven Central's rate limit ("Received status code 429 from server: Too Many Requests").
#
# GitHub's shared build machines all download from Maven Central at once, and Maven Central sometimes answers 429.
# This script (run before `flutter build`):
#   1. puts Google's mirror of Maven Central FIRST in every plugin / dependency lookup (a missing file simply falls
#      through to the normal repositories, so nothing else changes),
#   2. makes Gradle retry failed downloads more often, with a longer wait, and allows slower connections.
#
# It only writes to the Gradle user folder (~/.gradle); nothing in the repository changes.
set -euo pipefail

GRADLE_DIR="${GRADLE_USER_HOME:-$HOME/.gradle}"
mkdir -p "$GRADLE_DIR/init.d"

cat > "$GRADLE_DIR/init.d/maven-mirror.gradle" <<'GROOVY'
// Written by tool/harden_gradle.sh: prefer Google's Maven Central mirror, fall back to the normal repositories.
def mirrorUrl = 'https://maven-central.storage-download.googleapis.com/maven2/'

beforeSettings { settings ->
    // Plugin lookups: the app's settings.gradle(.kts) and the builds Flutter includes (flutter_tools/gradle).
    settings.pluginManagement.repositories {
        maven {
            name = 'CentralMirror'
            url mirrorUrl
        }
    }
    // Libraries, for builds that declare their repositories in settings (Gradle ignores this when a project declares its own).
    try {
        settings.dependencyResolutionManagement.repositories {
            maven {
                name = 'CentralMirror'
                url mirrorUrl
            }
        }
    } catch (Throwable ignored) {
        // not available: nothing to do
    }
}

allprojects { project ->
    // The classpath of every project's own build script (always allowed).
    project.buildscript.repositories {
        maven {
            name = 'CentralMirror'
            url mirrorUrl
        }
    }
    // Project-level repositories may ONLY be added when the build lets projects declare them. If the build prefers or
    // requires settings repositories, adding one here makes Gradle fail with "Build was configured to prefer settings
    // repositories", so in that case it is skipped.
    try {
        def mode = project.gradle.settings.dependencyResolutionManagement.repositoriesMode.get().toString()
        if (mode == 'PREFER_PROJECT') {
            project.repositories {
                maven {
                    name = 'CentralMirror'
                    url mirrorUrl
                }
            }
        }
    } catch (Throwable ignored) {
        // cannot tell: skip rather than risk breaking the build
    }
}
GROOVY

PROPS="$GRADLE_DIR/gradle.properties"
touch "$PROPS"
add_prop() {
  local key="${1%%=*}"
  grep -q "^${key}=" "$PROPS" || echo "$1" >> "$PROPS"
}
add_prop "systemProp.org.gradle.internal.repository.max.tentatives=6"
add_prop "systemProp.org.gradle.internal.repository.initial.backoff=2000"
add_prop "systemProp.org.gradle.internal.http.connectionTimeout=60000"
add_prop "systemProp.org.gradle.internal.http.socketTimeout=120000"

echo "Gradle download hardening installed in $GRADLE_DIR"
