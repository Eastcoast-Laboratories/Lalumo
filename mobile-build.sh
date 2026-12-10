#!/bin/bash
# Multi-platform build script for Lalumo app using Capacitor
# This script builds the web app and syncs it with Android and iOS platforms

# Default configuration
UPDATE_VERSION=false
FORCE_SYNC=false
BUILD_BUNDLE=false
BUILD_APK=false
PLATFORM=""

# Show help information
show_help() {
  echo "\nLalumo Mobile Build Script\n"
  echo "Usage: bash mobile-build.sh [options] [platform]\n"
  echo "Options:"
  echo "  -h, --help                Show this help message"
  echo "  -u, --update-version      Update version: extract current version from 'package."
  echo "                            json' and increment minor version, then update 'build.gradle',"
  echo "                            'dev/add_changelog.sh', F-Droid metadata and the iOS"
  echo "                            'project.pbxproj' (MARKETING_VERSION + CURRENT_PROJECT_VERSION)"
  echo "  -b, --build               Build the signed bundle (aab, the Play Store"
  echo "                            artifact) to download/Lalumo_v<version>.aab"
  echo "                            and install it on a connected device via"
  echo "                            bundletool (overwrites)"
  echo "  --apk                     Build only the APK download/Lalumo-<version>.apk"
  echo "                            and install it via adb instead of the bundle"
  echo ""
  echo "Platforms:"
  echo "  android    Build and open Android project"
  echo "  ios        Build and open iOS project"
  echo "  update     Only update native apps with latest web code"
  echo ""
  exit 0
}

# Process command line arguments
parse_args() {
  PLATFORM=""
  
  while [[ $# -gt 0 ]]; do
    case $1 in
      -h|--help)
        show_help
        ;;
      -u|--update-version)
        UPDATE_VERSION=true
        shift
        ;;
      -b|--build)
        BUILD_BUNDLE=true
        shift
        ;;
      --apk)
        BUILD_APK=true
        shift
        ;;
      android|ios|update)
        PLATFORM=$1
        shift
        ;;
      *)
        echo "Unknown option: $1"
        show_help
        ;;
    esac
  done
}

# Platform initialization
echo "###### 1. Initializing build for platform: ${PLATFORM:-all}"


# Update version in package.json and sync to build.gradle
update_version() {
  PACKAGE_FILE="package.json"
  GRADLE_FILE="android/app/build.gradle"
  CHANGELOG_GENERATOR_FILE="dev/add_changelog.sh"
  
  if [ ! -f "$PACKAGE_FILE" ]; then
    echo "Error: package.json not found!"
    return 1
  fi
  
  # extract current version from package.json
  CURRENT_VERSION=$(grep -oP '"version":\s*"\K[^"]+' "$PACKAGE_FILE")
  
  if [ -z "$CURRENT_VERSION" ]; then
    echo "Error: Could not find version in package.json"
    return 1
  fi
  
  # split version into major.minor
  MAJOR=$(echo "$CURRENT_VERSION" | cut -d. -f1)
  MINOR=$(echo "$CURRENT_VERSION" | cut -d. -f2)
  
  # Check if minor version is 99, then rollover to next major version
  if [ "$MINOR" -eq 99 ]; then
    NEW_MAJOR=$((MAJOR + 1))
    NEW_MINOR=0
    NEW_VERSION="$NEW_MAJOR.$NEW_MINOR"
    echo "Major version rollover: $CURRENT_VERSION → $NEW_VERSION (minor reached 99)"
  else
    # increment minor version (no patch version)
    NEW_MINOR=$((MINOR + 1))
    NEW_VERSION="$MAJOR.$NEW_MINOR"
  fi
  
  echo "###### 2. Updating version in package.json: $CURRENT_VERSION → $NEW_VERSION"
  
  # update version in package.json
  sed -i "s/\"version\":\s*\"$CURRENT_VERSION\"/\"version\": \"$NEW_VERSION\"/" "$PACKAGE_FILE"
  
  # update package-lock.json
  echo "Updating package-lock.json..."
  npm install --package-lock-only --quiet
  
  # Android version (always only Major.Minor format)
  ANDROID_VERSION="$NEW_VERSION"
  
  echo "###### 2.1 Updating version in build.gradle"
  if [ -f "$GRADLE_FILE" ]; then
    # Extract current versionCode
    CURRENT_CODE=$(grep -oP 'versionCode\s+\K\d+' "$GRADLE_FILE")
    
    if [ -n "$CURRENT_CODE" ]; then
      # versionCode increment
      NEW_CODE=$((CURRENT_CODE + 1))
      echo "Updating Android versionCode: $CURRENT_CODE → $NEW_CODE"
      
      # versionCode in gradle file replace
      
      # versionCode also in package.json add for Web-App
      echo "Injecting versionCode into package.json: $NEW_CODE"
      # check if versionCode already exists
      if grep -q "versionCode" "$PACKAGE_FILE"; then
        # replace existing versionCode
        sed -i "s/\"versionCode\":\s*[0-9]*/\"versionCode\": $NEW_CODE/" "$PACKAGE_FILE"
      else
        # add versionCode after version
        sed -i "/"version":/a\  "versionCode": $NEW_CODE," "$PACKAGE_FILE"
      fi
      sed -i "s/versionCode $CURRENT_CODE/versionCode $NEW_CODE/" "$GRADLE_FILE"
      
      # Update versionName with new version from package.json
      echo "###### 2.1.1 Updating Android versionName"
      echo "New Android versionName: $ANDROID_VERSION"
      sed -i "s/versionName \"[^\"]*\"/versionName \"$ANDROID_VERSION\"/" "$GRADLE_FILE"
    else
      echo "Could not find versionCode in $GRADLE_FILE"
    fi
  else
    echo "Android gradle file not found at $GRADLE_FILE"
  fi
  
  # Update version in add_changelog.sh
  echo "###### 2.2 Updating version in dev/add_changelog.sh"
  if [ -f "$CHANGELOG_GENERATOR_FILE" ]; then
    echo "New version in changelog generator: $ANDROID_VERSION"
    # replace the VERSION_NAME-Zeile in der add_changelog.sh
    sed -i "s/VERSION_NAME=[0-9.]\+/VERSION_NAME=$ANDROID_VERSION/" "$CHANGELOG_GENERATOR_FILE"
  else
    echo "Changelog generator file not found at $CHANGELOG_GENERATOR_FILE"
  fi
  
  # Update version in F-Droid metadata
  echo "###### 2.3 Updating version in F-Droid metadata"
  FDROID_METADATA_FILE="metadata/com.lalumo.app.yml"
  if [ -f "$FDROID_METADATA_FILE" ]; then
    echo "New F-Droid version: $ANDROID_VERSION (versionCode: $NEW_CODE)"
    # replace versionName and versionCode in the Build section (first occurrences)
    sed -i "0,/versionName: '[0-9.]\+'/s//versionName: '$ANDROID_VERSION'/" "$FDROID_METADATA_FILE"
    sed -i "0,/versionCode: [0-9]\+/s//versionCode: $NEW_CODE/" "$FDROID_METADATA_FILE"
    # replace CurrentVersion and CurrentVersionCode at the end of the file (second and last occurrences)
    sed -i "s/CurrentVersion: '[0-9.]\+'/CurrentVersion: '$ANDROID_VERSION'/" "$FDROID_METADATA_FILE"
    sed -i "s/CurrentVersionCode: [0-9]\+/CurrentVersionCode: $NEW_CODE/" "$FDROID_METADATA_FILE"
  else
    echo "F-Droid metadata file not found at $FDROID_METADATA_FILE"
  fi

  # Update version in iOS project. MARKETING_VERSION is the user-facing
  # version (CFBundleShortVersionString, shown as "1.0"/"7.3" in App Store
  # Connect and TestFlight); CURRENT_PROJECT_VERSION is the build number
  # (CFBundleVersion) and must be unique per marketing version — the
  # Android versionCode is reused as the shared counter.
  echo "###### 2.4 Updating version in iOS project.pbxproj"
  PBXPROJ_FILE="ios/App/App.xcodeproj/project.pbxproj"
  if [ -f "$PBXPROJ_FILE" ]; then
    echo "New iOS MARKETING_VERSION: $ANDROID_VERSION, CURRENT_PROJECT_VERSION: $NEW_CODE"
    sed -i "s/MARKETING_VERSION = [0-9.]\+/MARKETING_VERSION = $ANDROID_VERSION/" "$PBXPROJ_FILE"
    sed -i "s/CURRENT_PROJECT_VERSION = [0-9]\+/CURRENT_PROJECT_VERSION = $NEW_CODE/" "$PBXPROJ_FILE"
  else
    echo "iOS project file not found at $PBXPROJ_FILE"
  fi
}

# Parse command line arguments
parse_args "$@"

# Run inside the repo root regardless of caller cwd.
cd "$(dirname "${BASH_SOURCE[0]}")"

# Update version if not skipped
if [ "$UPDATE_VERSION" = true ]; then
  echo "###### 3. Updating version numbers..."
  update_version
else
  echo "###### 3. Skipping version update as requested..."
fi

# Clean Android app directory while preserving essential files
echo "###### 3.5. Cleaning Android app directory..."
if [ -d "android/app" ]; then
    # Use rsync to keep only the files we want
    rsync -av --delete --exclude='*' --include='.gitignore' --include='build.gradle' --include='proguard-rules.pro' --include='src/' --include='src/**' --exclude='src/*/build/' --exclude='src/*/generated/' /dev/null android/app/
else
    echo "Android app directory not found, skipping cleanup."
fi

# Build the web app for mobile (excludes homepage)
echo "###### 4. Building web application for mobile..."
webpack --mode production --env mobile=true

# Copy public directory contents to dist, excluding android directory and screenshots
# Note: The android/ directory in public/ contains XML files for the webpack dev server
# The actual native Android app uses the XML files in the main android/ directory
# Screenshots are only needed for the website/homepage, not for the mobile app
echo "Copying public assets to dist (excluding android XML files and screenshots)..."
rsync -av --exclude='android/' --exclude='de/images/screenshots/' --exclude='images/screenshots/' public/ dist/

# Für die mobile App verwenden wir nur den app-Unterordner als Root
# Das bedeutet, dass für die native App der "app"-Ordner der Hauptordner ist
echo "Konfiguriere native Apps, damit sie direkt die Web-App im app/-Unterordner laden..."

# Copy package.json to dist for version info
echo "Copying package.json to dist for version information..."
cp package.json dist/

# Sync with Capacitor
echo "###### 6. Syncing with Capacitor..."

# Copy content from dist/app/ to dist/ so Capacitor finds it in the right place dist/
# but without deleting the original app/ directory to maintain proper image paths
echo "Copying app/ contents to dist/ for Capacitor while preserving the app/ directory..."

# Copy everything from dist/app/ to dist/ directly (no need for temp directory)
cp -r dist/app/* dist/

# Ensure dist/app/ directory exists (it should, but let's be safe)
mkdir -p dist/app/

# Telemetrie deaktivieren
echo "Deaktiviere Capacitor Telemetrie..."
npx cap telemetry off

# Jetzt mit der Standardkonfiguration synchronisieren (webDir ist bereits auf 'dist' eingestellt)
echo "Synchronisiere mit Capacitor..."
npx cap sync

# Ensure only used images are copied to Android assets
echo "###### 7. Finding used images in the code..."

# create temp directory for used images
TEMP_IMG_DIR="temp_used_images"
rm -rf "$TEMP_IMG_DIR"
mkdir -p "$TEMP_IMG_DIR"

echo "###### 8. search for image references in code (HTML, CSS, JS files)"
find src -type f \( -name "*.js" -o -name "*.html" -o -name "*.css" \) -exec grep -oE "['\"][^'\"]*\.(png|jpg|jpeg|gif|svg|webp)['\"]" {} \; | \
  tr -d "'\"" | sort | uniq > "$TEMP_IMG_DIR/used_images.txt"

echo "###### 9. Copying only used images to Android assets..."
mkdir -p android/app/src/main/assets/public/images

echo "Found images:"
cat "$TEMP_IMG_DIR/used_images.txt"

echo "###### 10. copy only used images"
while read -r img_path; do
  # remove ./ or / from path
  clean_path=${img_path#./}
  clean_path=${clean_path#/}
  
  # source path - für die App müssen wir die Bilder aus public/ verwenden
  src_path="public/$clean_path"
  
  # target directory - die assets müssen ins korrekte Verzeichnis auf Android
  # Wir kopieren sie direkt ins Wurzelverzeichnis von assets/
  target_dir="android/app/src/main/assets/$(dirname "$clean_path")"
  
  # only copy if file exists
  if [ -f "$src_path" ]; then
    mkdir -p "$target_dir"
    cp "$src_path" "$target_dir/"
    echo "Copied: $clean_path"
  else
    echo "Warning: Image not found: $src_path"
  fi
done < "$TEMP_IMG_DIR/used_images.txt"

# delete temp directory
rm -rf "$TEMP_IMG_DIR"

echo "Only used images copied successfully"

# Release artifacts + device install (-b/--build, --apk)
if [ "$BUILD_BUNDLE" = true ] || [ "$BUILD_APK" = true ]; then
  if [ -n "$PLATFORM" ] && [ "$PLATFORM" != "android" ]; then
    echo "ERROR: -b/--build and --apk only work for android, not $PLATFORM" >&2
    exit 1
  fi

  # Gradle needs a full JDK; the default java on this machine is a JRE,
  # so derive JAVA_HOME from the resolved javac (or a known JDK path).
  if [ -n "$JAVA_HOME" ] && [ ! -x "$JAVA_HOME/bin/javac" ]; then
    echo "JAVA_HOME points at a JRE without javac — rediscovering a JDK"
    unset JAVA_HOME
  fi
  if [ -z "$JAVA_HOME" ]; then
    if command -v javac >/dev/null 2>&1; then
      JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")"
    elif [ -x /usr/lib/jvm/java-21-openjdk-amd64/bin/javac ]; then
      JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
    else
      echo "ERROR: no JDK found — install a JDK or set JAVA_HOME" >&2
      exit 1
    fi
    export JAVA_HOME
  fi
  echo "Using JAVA_HOME=$JAVA_HOME"

  echo "###### 13.5. Building release artifacts via gradle..."
  GRADLE_TASKS=""
  [ "$BUILD_BUNDLE" = true ] && GRADLE_TASKS="bundleRelease"
  [ "$BUILD_APK" = true ] && GRADLE_TASKS="$GRADLE_TASKS assembleRelease"
  if ! (cd android && ./gradlew $GRADLE_TASKS); then
    echo "ERROR: gradle build failed" >&2
    exit 1
  fi

  VERSION=$(grep -oP '"version":\s*"\K[^"]+' package.json)
  mkdir -p download

  if [ "$BUILD_BUNDLE" = true ]; then
    AAB_DEST="download/Lalumo_v${VERSION}.aab"
    cp "android/app/build/outputs/bundle/release/app-release.aab" "$AAB_DEST" || exit 1
    echo "AAB written to $AAB_DEST — upload it in the Play Console"
  fi
  if [ "$BUILD_APK" = true ]; then
    APK_DEST="download/Lalumo-${VERSION}.apk"
    cp "android/app/build/outputs/apk/release/app-release.apk" "$APK_DEST" || exit 1
    echo "APK written to $APK_DEST"
  fi

  DEVICE_CONNECTED=false
  if command -v adb >/dev/null 2>&1 && adb devices | awk 'NR>1 && $2=="device"' | grep -q .; then
    DEVICE_CONNECTED=true
  fi

  if [ "$BUILD_BUNDLE" = true ]; then
    # bundletool does the device install (apk splits + adb). The jar in
    # the gradle cache is library-only (no Main-Class), so keep a pinned
    # release jar locally instead of a global install.
    BUNDLETOOL_JAR="$HOME/devtools/bundletool.jar"
    if [ ! -f "$BUNDLETOOL_JAR" ]; then
      echo "Downloading bundletool 1.18.3 to $BUNDLETOOL_JAR ..."
      mkdir -p "$HOME/devtools"
      curl -fsSL -o "$BUNDLETOOL_JAR" \
        "https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar"
    fi
    echo "Using bundletool $BUNDLETOOL_JAR"

    APKS_DEST="/var/tmp/devin/Lalumo-${VERSION}.apks"
    mkdir -p /var/tmp/devin
    echo "Generating device apks from the bundle..."
    "$JAVA_HOME/bin/java" -jar "$BUNDLETOOL_JAR" build-apks \
      --bundle="$AAB_DEST" --output="$APKS_DEST" --overwrite || exit 1

    if [ "$DEVICE_CONNECTED" = true ]; then
      # uninstall first: the generated splits are debug-signed and never
      # match an existing install's signature (app data is lost).
      echo "Device connected — installing bundle splits..."
      if adb shell pm list packages com.lalumo.app | grep -q com.lalumo.app; then
        adb uninstall com.lalumo.app
      fi
      "$JAVA_HOME/bin/java" -jar "$BUNDLETOOL_JAR" install-apks --apks="$APKS_DEST"
    else
      echo ""
      echo "Install the bundle on a connected Android device with:"
      echo "  adb uninstall com.lalumo.app"
      echo "  java -jar $BUNDLETOOL_JAR install-apks --apks=$APKS_DEST"
      echo ""
    fi
  elif [ "$BUILD_APK" = true ]; then
    if [ "$DEVICE_CONNECTED" = true ]; then
      # uninstall first: the release signature differs from an existing
      # Play Store install (app data is lost).
      echo "Device connected — installing..."
      if adb shell pm list packages com.lalumo.app | grep -q com.lalumo.app; then
        adb uninstall com.lalumo.app
      fi
      adb install "$APK_DEST"
    else
      echo ""
      echo "Install on the connected Android device with:"
      echo "  adb uninstall com.lalumo.app && adb install $APK_DEST"
      echo ""
    fi
  fi
  echo "Mobile build complete!"
  exit 0
fi

echo "###### 14. Build process completed"
echo "Platform: ${PLATFORM:-all}"

if [ -z "$PLATFORM" ] || [ "$PLATFORM" == "update" ]; then
  echo "Native apps updated with latest web code."
elif [ "$PLATFORM" == "android" ]; then
  echo "Android project built successfully."
  echo "To open in Android Studio, run: npx cap open android"
elif [ "$PLATFORM" == "ios" ]; then
  echo "iOS project built successfully."
  echo "To open in Xcode, run: npx cap open ios"
else
  echo "\nUsage: bash mobile-build.sh [platform]\n"
  echo "Available platforms:"
  echo "  android  - Build Android project"
  echo "  ios      - Build iOS project"
  echo "  update   - Only update native apps with latest web code"
fi

echo "Done!"
