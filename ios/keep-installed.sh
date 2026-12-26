#!/bin/sh
# Keeps Needles on your iPhone, using only Xcode.
#
# A free Apple account signs an app for seven days. This signs Needles again every
# few days and installs it over Wi-Fi, so it doesn't run out.
#
# Run Needles on your iPhone from Xcode once first. Then, in Terminal, from the
# project folder:
#
#   sh ios/keep-installed.sh         start
#   sh ios/keep-installed.sh stop    stop
#
# If you move the project folder, start it again from the new place.

cd "$(dirname "$0")" || exit 1
script="$(pwd)/keep-installed.sh"

app_id=me.muhammed.needles
job=$app_id.keep-installed
job_file="$HOME/Library/LaunchAgents/$job.plist"
log="$HOME/Library/Logs/Needles.log"
kept="$HOME/Library/Application Support/Needles"
app="$kept/StoriesAndChats.app" # the last signed copy

if [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

# A moment from now, such as +4d or +12H. In this form, later dates also sort later.
from_now() { date -u -v"$1" +%Y-%m-%dT%H:%M:%SZ; }

# The moment kept under this name, or nothing.
kept_date() { cat "$kept/$1" 2>/dev/null; }

# When the last signed copy stops opening.
signed_until() {
    security cms -D -i "$app/embedded.mobileprovision" 2>/dev/null |
        sed -n '/<key>ExpirationDate<\/key>/{n;s/.*<date>\(.*\)<\/date>.*/\1/p;}'
}

# The team chosen in Xcode.
team() {
    sed -n 's/.*DEVELOPMENT_TEAM = "\{0,1\}\([A-Z0-9]\{10\}\).*/\1/p' StoriesAndChats.xcodeproj/project.pbxproj | head -1
}

# Builds Needles with a new signature.
sign() {
    work=$(mktemp -d) || return 1 # macOS clears this folder by itself

    # Xcode keeps using the old signature until it runs out, so move that aside.
    for old in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.mobileprovision \
        "$HOME/Library/MobileDevice/Provisioning Profiles"/*.mobileprovision; do
        if grep -aqs "\.$app_id</string>" "$old"; then mv "$old" "$work/"; fi
    done

    xcodebuild -quiet -project StoriesAndChats.xcodeproj -scheme StoriesAndChats \
        -configuration Release -destination 'generic/platform=iOS' \
        -derivedDataPath "$work/build" -allowProvisioningUpdates DEVELOPMENT_TEAM="$(team)" build || return 1

    if [ -d "$app" ]; then mv "$app" "$work/old.app" || return 1; fi
    mv "$work/build/Build/Products/Release-iphoneos/StoriesAndChats.app" "$app"
}

# One detail of device number $n in the list from Xcode.
listed() { plutil -extract "result.devices.$n.$1" raw -o - "$list" 2>/dev/null; }

# Installs the signed copy on the first iPhone that takes it, by cable or Wi-Fi.
install_on_iphone() {
    list=$(mktemp) || return 1
    xcrun devicectl list devices --json-output "$list" >/dev/null || return 1
    n=0
    while phone=$(listed identifier); do
        if [ "$(listed hardwareProperties.deviceType)" = iPhone ] &&
            [ "$(listed hardwareProperties.reality)" != simulated ] &&
            xcrun devicectl device install app --timeout 120 --device "$phone" "$app" >/dev/null; then
            signed_until > "$kept/iphone-until"
            return 0
        fi
        n=$((n + 1))
    done
    return 1
}

start() {
    if [ -z "$(team)" ]; then
        echo "First choose your team in Xcode, under Signing & Capabilities, and run Needles on your iPhone."
        exit 1
    fi
    launchctl bootout "gui/$(id -u)/$job" 2>/dev/null

    echo "Signing Needles. This can take a few minutes."
    if ! sign; then
        echo "Xcode couldn't sign Needles. The reason is above."
        exit 1
    fi
    echo "Installing it."
    if ! install_on_iphone; then
        echo "No iPhone took it. Plug yours in, unlock it and run this again."
        exit 1
    fi

    mkdir -p "$HOME/Library/LaunchAgents"
    cat > "$job_file" <<END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$job</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/sh</string>
        <string>$script</string>
        <string>check</string>
    </array>
    <key>StartInterval</key>
    <integer>3600</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$log</string>
    <key>StandardErrorPath</key>
    <string>$log</string>
</dict>
</plist>
END
    if ! launchctl bootstrap "gui/$(id -u)" "$job_file"; then
        echo "Needles is on your iPhone, but this Mac won't renew it by itself. The reason is above."
        exit 1
    fi
    until=$(kept_date iphone-until)
    echo "Done. Needles is good until ${until%T*}, and this Mac will renew it before then."
}

# Runs every hour, and does nothing until the iPhone's copy has under four days left.
check() {
    on_iphone=$(kept_date iphone-until)
    if [ "$on_iphone" \> "$(from_now +4d)" ]; then return; fi

    # A copy signed earlier may still be waiting for the iPhone. If not, sign one now,
    # or in 12 hours if the last try was no use.
    if ! [ "$(signed_until)" \> "$on_iphone" ] && ! [ "$(kept_date next-try)" \> "$(from_now +0d)" ]; then
        from_now +12H > "$kept/next-try"
        sign
    fi
    if [ "$(signed_until)" \> "$on_iphone" ] && install_on_iphone; then
        echo "$(date '+%Y-%m-%d %H:%M') Renewed until $(kept_date iphone-until)"
        return
    fi

    # Say so once a day when it's about to run out.
    if ! [ "$on_iphone" \> "$(from_now +1d)" ] && ! [ "$(kept_date next-warning)" \> "$(from_now +0d)" ]; then
        from_now +1d > "$kept/next-warning"
        osascript -e 'display notification "Plug your iPhone into this Mac, or keep both awake on the same Wi-Fi." with title "Needles is about to stop opening"'
    fi
}

mkdir -p "$kept"
case "$1" in
    "") start ;;
    check) check ;;
    stop)
        launchctl bootout "gui/$(id -u)/$job" 2>/dev/null
        rm -f "$job_file"
        echo "Stopped. Needles keeps opening until its signature runs out."
        ;;
    *) echo "Use it with nothing after it to start, or with stop." ;;
esac
