#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

install_path=/Applications/SwiftMos.app
bundle_id=com.personal.swiftmos

swift build -c release
bin_path="$(swift build -c release --show-bin-path)"
stage_dir="$(mktemp -d /Applications/.SwiftMos.XXXXXX)"
staged_app="$stage_dir/SwiftMos.app"
previous_app="$stage_dir/Previous.app"
restart_previous=false

cleanup() {
    if [[ -d "$previous_app" && ! -e "$install_path" ]]; then
        mv "$previous_app" "$install_path"
        if "$restart_previous"; then
            /usr/bin/open -g -a "$install_path" || true
        fi
    fi
    rm -rf "$stage_dir"
}
trap cleanup EXIT

mkdir -p "$staged_app/Contents/MacOS" "$staged_app/Contents/Resources"
install -m 755 "$bin_path/SwiftMos" "$staged_app/Contents/MacOS/SwiftMos"
install -m 644 Resources/Info.plist "$staged_app/Contents/Info.plist"
/usr/bin/plutil -lint "$staged_app/Contents/Info.plist"
swift Resources/generate_icon.swift "$stage_dir/AppIcon.iconset"
/usr/bin/iconutil --convert icns "$stage_dir/AppIcon.iconset" --output "$staged_app/Contents/Resources/AppIcon.icns"

bash ./sign-mac-app.sh "$staged_app" "$install_path" --timestamp=none

running_instances() {
    ps -axo pid=,comm= | awk -v binary="$install_path/Contents/MacOS/SwiftMos" '$2 == binary { print $1 }'
}

if [[ -e "$install_path" ]]; then
    installed_id="$(/usr/bin/plutil -extract CFBundleIdentifier raw "$install_path/Contents/Info.plist")"
    if [[ "$installed_id" != "$bundle_id" ]]; then
        printf 'Unexpected bundle identifier at %s\n' "$install_path" >&2
        exit 1
    fi
    for pid in $(running_instances); do
        restart_previous=true
        kill -TERM "$pid" || true
    done
    for attempt in {1..30}; do
        [[ -n "$(running_instances)" ]] || break
        sleep 0.1
    done
    if [[ -n "$(running_instances)" ]]; then
        printf 'SwiftMos is still running at %s\n' "$install_path" >&2
        exit 1
    fi
    mv "$install_path" "$previous_app"
fi

mv "$staged_app" "$install_path"
if ! /usr/bin/codesign --verify --deep --strict "$install_path"; then
    mv "$install_path" "$staged_app"
    exit 1
fi
/usr/bin/open -g -a "$install_path"
printf 'Installed and launched %s\n' "$install_path"
