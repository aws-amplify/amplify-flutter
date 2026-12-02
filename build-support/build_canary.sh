#!/bin/bash
set -e

ROOT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && cd .. && pwd )"

PROJECT_DIR=$(mktemp -d)
echo "Building in $PROJECT_DIR"
cd $PROJECT_DIR

# generate
flutter create --project-name=amplified_todo .
flutter pub add amplify_flutter \
  amplify_datastore \
  amplify_storage_s3 \
  amplify_auth_cognito \
  amplify_authenticator \
  amplify_api
# add test packages
flutter pub add --dev --sdk=flutter integration_test

# copy template files to newly generated app
cp -r $ROOT_DIR/canaries/lib .
cp $ROOT_DIR/build-support/dummy_amplifyconfiguration.dart lib/amplifyconfiguration.dart

# Android
# Keep the Gradle, AGP, and Kotlin versions from the `flutter create` template so
# they always satisfy the minimums of the Flutter version under test.
sed -i '' -e "s/compileOptions {.*/compileOptions {\n\t\tisCoreLibraryDesugaringEnabled = true/" ./android/app/build.gradle.kts
sed -i '' -e "s/flutter {.*/dependencies {\n\tcoreLibraryDesugaring(\"com.android.tools:desugar_jdk_libs:2.1.5\")\n}\n\nflutter {/" ./android/app/build.gradle.kts
# `sed` exits 0 when nothing matches, so fail if a template change made an edit a no-op.
for expected in 'isCoreLibraryDesugaringEnabled = true' 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs'; do
  if ! grep -qF "$expected" ./android/app/build.gradle.kts; then
    echo "Expected '$expected' in android/app/build.gradle.kts. Did the 'flutter create' template change?" >&2
    exit 1
  fi
done
cat ./android/settings.gradle.kts
cat ./android/app/build.gradle.kts
cat ./android/gradle/wrapper/gradle-wrapper.properties


# iOS
sed -i '' -e "s/# platform .*/platform :ios, '13.0'/" ./ios/Podfile
cat ./ios/Podfile
pod repo update

flutter build $@
