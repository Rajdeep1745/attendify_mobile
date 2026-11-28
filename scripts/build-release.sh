#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v powershell.exe >/dev/null 2>&1; then
    echo 'PowerShell is required to build a Windows release APK.' >&2
    exit 1
fi

powershell.exe -NoProfile -ExecutionPolicy Bypass \
    -File "$(cygpath -w "$script_dir/build-release.ps1")" "$@"
