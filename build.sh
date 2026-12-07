#!/bin/bash
# Run on a Mac with Xcode command line tools installed.
set -e
SDK=$(xcrun --sdk iphoneos --show-sdk-path)

xcrun clang -arch arm64 -arch arm64e \
  -isysroot "$SDK" -miphoneos-version-min=15.0 \
  -fobjc-arc -dynamiclib -framework Foundation -framework UIKit \
  -install_name @rpath/MRzefvRename.dylib \
  -o MRzefvRename.dylib MRzefvRename.m

# Sign (use ldid on jailbreak, or codesign with your cert for sideloading)
ldid -S MRzefvRename.dylib 2>/dev/null || codesign -f -s - MRzefvRename.dylib
echo "Built MRzefvRename.dylib"
