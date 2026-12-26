#!/bin/sh
# Makes Needles.ipa on your Desktop, for installing on an iPhone with AltStore.
# AltStore signs it with your own Apple account, so it isn't signed here.
#
# In Terminal, from the project folder:
#
#   sh ios/make-ipa.sh

set -e
cd "$(dirname "$0")"
work=$(mktemp -d) # macOS clears this folder by itself

if [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

echo "Building Needles. This can take a few minutes."
xcodebuild -quiet -project StoriesAndChats.xcodeproj -scheme StoriesAndChats \
    -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO build

mkdir "$work/Payload"
cp -R "$work/build/Build/Products/Release-iphoneos/StoriesAndChats.app" "$work/Payload/"
(cd "$work" && zip -qry Needles.ipa Payload)
mv -f "$work/Needles.ipa" "$HOME/Desktop/Needles.ipa"
echo "Done. Needles.ipa is on your Desktop."
