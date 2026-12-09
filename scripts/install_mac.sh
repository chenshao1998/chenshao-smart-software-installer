#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <installer_path> [keep_installer:false]"
  exit 1
fi

INSTALLER_PATH="$1"
KEEP_INSTALLER="${2:-false}"

if [[ ! -f "$INSTALLER_PATH" ]]; then
  echo "[ERROR] Installer file not found: $INSTALLER_PATH"
  exit 1
fi

# Reject HTML error pages disguised as installers
FILE_TYPE="$(file -b "$INSTALLER_PATH")"
if echo "$FILE_TYPE" | grep -qiE "HTML|ASCII text|UTF-8 text"; then
  echo "[ERROR] Downloaded file looks like text/HTML, not a valid installer: $FILE_TYPE"
  exit 1
fi

FILENAME="$(basename "$INSTALLER_PATH")"
EXT="${FILENAME##*.}"
EXT_LOWER="$(echo "$EXT" | tr '[:upper:]' '[:lower:]')"
TMP_DIR="$(mktemp -d /tmp/smart_install_mac.XXXXXX)"
MOUNT_POINT=""
INSTALLED_APP=""

cleanup_temp() {
  if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
    hdiutil detach "$MOUNT_POINT" -quiet 2>/dev/null || hdiutil detach "$MOUNT_POINT" -force -quiet 2>/dev/null || true
  fi
  rm -rf "$TMP_DIR"
}
trap cleanup_temp EXIT

install_app_bundle() {
  local src_app="$1"
  local app_name
  app_name="$(basename "$src_app")"
  local dest_app="/Applications/$app_name"

  echo "Installing $app_name to /Applications/ ..."
  if [[ -d "$dest_app" ]]; then
    echo "Existing version found at $dest_app, replacing..."
    rm -rf "$dest_app"
  fi
  ditto "$src_app" "$dest_app"
  INSTALLED_APP="$dest_app"
}

install_pkg_file() {
  local pkg_path="$1"
  echo "Installing PKG: $pkg_path ..."
  if installer -pkg "$pkg_path" -target CurrentUserHomeDirectory >/dev/null 2>&1; then
    echo "Installed PKG to current user directory."
  else
    echo "[NEED_SUDO] System-level PKG installation requires administrator privileges:"
    echo "Run: sudo installer -pkg \"$pkg_path\" -target /"
    exit 2
  fi
}

case "$EXT_LOWER" in
  dmg)
    echo "Mounting DMG: $INSTALLER_PATH ..."
    ATTACH_OUT="$(yes | hdiutil attach "$INSTALLER_PATH" -nobrowse -plist 2>/dev/null || hdiutil attach "$INSTALLER_PATH" -nobrowse)"
    MOUNT_POINT="$(echo "$ATTACH_OUT" | awk '/<key>mount-point<\/key>/{getline; gsub(/.*<string>|<\/string>.*/, ""); print; exit}')"
    if [[ -z "$MOUNT_POINT" ]]; then
      MOUNT_POINT="$(echo "$ATTACH_OUT" | grep -oE '/Volumes/.*' | tail -n 1)"
    fi
    if [[ -z "$MOUNT_POINT" || ! -d "$MOUNT_POINT" ]]; then
      echo "[ERROR] Failed to mount DMG or detect mount point."
      exit 1
    fi
    echo "Mounted at: $MOUNT_POINT"

    APP_FOUND="$(find "$MOUNT_POINT" -maxdepth 2 -name "*.app" -print -quit)"
    PKG_FOUND="$(find "$MOUNT_POINT" -maxdepth 2 -name "*.pkg" -print -quit)"

    if [[ -n "$APP_FOUND" ]]; then
      install_app_bundle "$APP_FOUND"
    elif [[ -n "$PKG_FOUND" ]]; then
      install_pkg_file "$PKG_FOUND"
    else
      echo "[ERROR] No .app or .pkg found inside DMG."
      exit 1
    fi
    ;;

  zip)
    echo "Extracting ZIP: $INSTALLER_PATH ..."
    ditto -xk "$INSTALLER_PATH" "$TMP_DIR"
    APP_FOUND="$(find "$TMP_DIR" -maxdepth 3 -name "*.app" -print -quit)"
    PKG_FOUND="$(find "$TMP_DIR" -maxdepth 3 -name "*.pkg" -print -quit)"

    if [[ -n "$APP_FOUND" ]]; then
      install_app_bundle "$APP_FOUND"
    elif [[ -n "$PKG_FOUND" ]]; then
      install_pkg_file "$PKG_FOUND"
    else
      echo "[ERROR] No .app or .pkg found inside ZIP. Please inspect manually."
      exit 1
    fi
    ;;

  pkg)
    install_pkg_file "$INSTALLER_PATH"
    ;;

  *)
    echo "[ERROR] Unsupported macOS installer format: .$EXT_LOWER"
    exit 1
    ;;
esac

# Verify installation before deleting installer
if [[ -n "$INSTALLED_APP" ]]; then
  if [[ ! -d "$INSTALLED_APP" ]]; then
    echo "[ERROR] Verification failed: $INSTALLED_APP does not exist."
    exit 1
  fi
  VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INSTALLED_APP/Contents/Info.plist" 2>/dev/null || echo "unknown")"
  echo "[VERIFIED] Installed: $INSTALLED_APP (Version: $VERSION)"
fi

# Delete installer only after successful verification
if [[ "$KEEP_INSTALLER" != "true" ]]; then
  rm -f "$INSTALLER_PATH"
  echo "[CLEANED] Deleted installer: $INSTALLER_PATH"
  PARENT_DIR="$(dirname "$INSTALLER_PATH")"
  if [[ "$(basename "$PARENT_DIR")" == "_agent_installer_tmp" ]]; then
    rmdir "$PARENT_DIR" 2>/dev/null || true
  fi
fi
