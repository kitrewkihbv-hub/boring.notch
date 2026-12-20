#!/bin/bash
# Rebuild the pinned adapter (including upstream's seek fix) before Xcode builds.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
build_dir="${MEDIAREMOTE_ADAPTER_BUILD_DIR:-${TMPDIR:-/tmp}/boring-notch-mediaremote-adapter}"
command -v cmake >/dev/null || { echo 'Install CMake to rebuild MediaRemoteAdapter.' >&2; exit 1; }
cmake -S "$root/upstream" -B "$build_dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
cmake --build "$build_dir" --config Release --target MediaRemoteAdapter MediaRemoteAdapterTestClient
# Xcode embeds and signs the rebuilt framework during the app build.
ditto "$build_dir/MediaRemoteAdapter.framework" "$root/MediaRemoteAdapter.framework"
cp "$build_dir/MediaRemoteAdapterTestClient" "$root/MediaRemoteAdapterTestClient"
cp "$root/upstream/bin/mediaremote-adapter.pl" "$root/mediaremote-adapter.pl"
