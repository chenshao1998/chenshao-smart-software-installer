#!/usr/bin/env bash
set -euo pipefail

OS_NAME="$(uname -s)"
ARCH_RAW="$(uname -m)"

echo "=== Environment Detection ==="
echo "OS: $OS_NAME"

if [[ "$OS_NAME" == "Darwin" ]]; then
  MAC_VER="$(sw_vers -productVersion)"
  MAC_BUILD="$(sw_vers -buildVersion)"
  echo "macOS Version: $MAC_VER ($MAC_BUILD)"
  echo "Raw Arch: $ARCH_RAW"
  if [[ "$ARCH_RAW" == "arm64" ]]; then
    echo "Chip Type: Apple Silicon (arm64)"
    echo "Preferred Keywords: arm64, aarch64, apple-silicon, m1, m2, m3, m4, universal"
  else
    echo "Chip Type: Intel (x86_64)"
    echo "Preferred Keywords: x86_64, x64, intel, universal"
  fi
  echo "Default Install Dir: /Applications"
  echo "Temp Download Dir: $HOME/Downloads/_agent_installer_tmp"
else
  echo "Raw Arch: $ARCH_RAW"
  echo "Temp Download Dir: /tmp/_agent_installer_tmp"
fi
