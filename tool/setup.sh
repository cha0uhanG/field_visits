#!/usr/bin/env bash
# Generates the android/ and ios/ platform folders and adds the permission
# strings image_picker needs on iOS. Run once from the project root.
set -euo pipefail

flutter create --platforms=android,ios --org com.example.fieldvisits --project-name field_visits .

PLIST=ios/Runner/Info.plist
if [[ -f "$PLIST" ]] && command -v /usr/libexec/PlistBuddy >/dev/null; then
  add() {
    /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PLIST" 2>/dev/null \
      || /usr/libexec/PlistBuddy -c "Set :$1 $2" "$PLIST"
  }
  add NSCameraUsageDescription "Take a photo of the shop front for each visit."
  add NSPhotoLibraryUsageDescription "Attach a shop-front photo from your library."
  echo "iOS permission strings added to $PLIST"
else
  echo "Not on macOS: add NSCameraUsageDescription and NSPhotoLibraryUsageDescription to $PLIST before building for iOS."
fi

flutter pub get
echo "Done. Run: flutter run"
