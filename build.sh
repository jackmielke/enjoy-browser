#!/bin/zsh
# Build and relaunch Nook, signed with Jack's team.
cd "${0:A:h}"
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Debug -derivedDataPath build -destination 'platform=macOS,arch=arm64' DEVELOPMENT_TEAM=2A35RW57TC PRODUCT_BUNDLE_IDENTIFIER=com.jackmielke.nook -allowProvisioningUpdates -allowProvisioningDeviceRegistration -authenticationKeyPath ~/.appstoreconnect/private_keys/AuthKey_D64LNK6B96.p8 -authenticationKeyID D64LNK6B96 -authenticationKeyIssuerID 30502701-dad4-4788-9777-3a7c61beeac5 build 2>&1 | grep -E "^/.*error:|BUILD (SUCCEEDED|FAILED)"
[[ ${pipestatus[1]} -eq 0 ]] || exit 1
pkill -x Nook; pkill -x "Enjoy Classic"; sleep 1; open "build/Build/Products/Debug/Enjoy Classic.app"
