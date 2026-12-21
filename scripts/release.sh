#!/bin/bash
#
# Cuts a release: bumps the version, builds a Developer ID-signed app, wraps it in a
# signed disk image, notarizes and staples it, writes the signed update feed, then
# commits the version bump, tags it, and publishes both files as a GitHub release.
# Installed copies read appcast.xml from whichever release is marked latest, so every
# release must carry the feed.
#
#   scripts/release.sh [patch|minor|major]     (default: patch)
#   scripts/release.sh --no-bump               release the version already in project.yml
#
# Requires, in the login keychain:
#   - a "Developer ID Application" certificate
#   - the Sparkle signing key matching SUPublicEDKey in project.yml
#   - a notarytool profile, created once with:
#       xcrun notarytool store-credentials "$NOTARY_PROFILE" --apple-id ... --team-id ...
#
# Environment:
#   NOTARY_PROFILE   notarytool keychain profile; required. Set it here or in an
#                    untracked .release.env file at the repo root.
#   SKIP_PUBLISH=1   build and notarize only; no commit, tag, push, or GitHub release

set -euo pipefail

cd "$(dirname "$0")/.."

# Machine-specific settings stay out of the repository. The file is read as data,
# never run, and a value already in the environment wins.
if [[ -z "${NOTARY_PROFILE:-}" && -f ./.release.env ]]; then
  NOTARY_PROFILE="$(sed -n 's/^NOTARY_PROFILE=//p' ./.release.env | head -n 1)"
fi
[[ "${NOTARY_PROFILE:-}" =~ ^[A-Za-z0-9._-]*$ ]] || { echo "error: NOTARY_PROFILE has unexpected characters" >&2; exit 1; }
: "${NOTARY_PROFILE:?set NOTARY_PROFILE, or put NOTARY_PROFILE=... in .release.env}"
APP_NAME="Super Mover"
REPO_URL="https://github.com/ajt/super-mover"
BUMP="${1:-patch}"

fail() {
  echo "error: $*" >&2
  exit 1
}

setting() {
  sed -n "s/^ *$1: *//p" project.yml | head -1
}

# --- Preconditions ---------------------------------------------------------------

[[ "$(git rev-parse --abbrev-ref HEAD)" == "main" ]] || fail "releases are cut from main"
[[ -z "$(git status --porcelain)" ]] || fail "the working tree has uncommitted changes"
git fetch --quiet origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "main is not in sync with origin/main"

identity="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
[[ -n "$identity" ]] || fail "no Developer ID Application certificate found"
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
  || fail "notarytool profile '$NOTARY_PROFILE' is missing or not working"

# --- Version ---------------------------------------------------------------------

old_version="$(setting MARKETING_VERSION)"
old_build="$(setting CURRENT_PROJECT_VERSION)"
IFS=. read -r major minor patch <<<"$old_version"

case "$BUMP" in
  major) version="$((major + 1)).0.0" ;;
  minor) version="$major.$((minor + 1)).0" ;;
  patch) version="$major.$minor.$((patch + 1))" ;;
  --no-bump) version="$old_version" ;;
  *) fail "unknown argument '$BUMP' (expected patch, minor, major, or --no-bump)" ;;
esac

if [[ "$BUMP" == "--no-bump" ]]; then
  build="$old_build"
else
  build="$((old_build + 1))"
fi
tag="v$version"

[[ -z "$(git tag --list "$tag")" ]] || fail "tag $tag already exists"

# Unless the release is published, put project.yml back on the way out, so a failed
# run leaves nothing behind and a retry starts from the same version.
published=0
trap '[[ $published == 1 ]] || git checkout --quiet -- project.yml' EXIT

sed -i '' \
  -e "s/^\( *MARKETING_VERSION:\).*/\1 $version/" \
  -e "s/^\( *CURRENT_PROJECT_VERSION:\).*/\1 $build/" \
  project.yml

echo "==> Releasing $APP_NAME $version (build $build)"

# --- Build -----------------------------------------------------------------------

echo "==> Running tests"
swift test --quiet

echo "==> Building"
derived="build/release"
output="build/dist"
xcodegen generate --quiet
xcodebuild -project SuperMover.xcodeproj -scheme SuperMover -configuration Release \
  -derivedDataPath "$derived" -destination "generic/platform=macOS" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO clean build -quiet

app="$derived/Build/Products/Release/$APP_NAME.app"

# Sparkle ships its helpers signed by its own project. Notarization needs every
# executable signed with this Developer ID and the hardened runtime, inside out.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
sign() {
  codesign --force --options runtime --timestamp --sign "$identity" "$@"
}
sign "$sparkle/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
sign "$sparkle/Versions/B/Autoupdate"
sign "$sparkle/Versions/B/Updater.app"
sign "$sparkle"
sign "$app"

codesign --verify --deep --strict "$app"
signature="$(codesign -dvv "$app" 2>&1)"
[[ "$signature" == *"Authority=Developer ID Application"* ]] || fail "the app is not signed with a Developer ID Application certificate"
[[ "$signature" == *"runtime"* ]] || fail "the app was not built with the hardened runtime"
built_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
built_build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")"
[[ "$built_version" == "$version" && "$built_build" == "$build" ]] \
  || fail "built app reports version $built_version ($built_build), expected $version ($build)"
archs="$(lipo -archs "$app/Contents/MacOS/$APP_NAME")"
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || fail "the app is not universal (found: $archs)"
# The binary is published; it must not carry paths from the machine that built it.
if LC_ALL=C grep -a -q -e "/Users/" -e "$PWD" "$app/Contents/MacOS/$APP_NAME"; then
  fail "the app binary contains local build paths; check the Release strip settings"
fi

# --- Package ---------------------------------------------------------------------

echo "==> Packaging"
mkdir -p "$output"
work="$(mktemp -d)"
staging="$work/dmg"
mkdir -p "$staging"
# No extended attributes or resource forks, so the image holds the app and nothing else.
ditto --norsrc --noextattr "$app" "$staging/$APP_NAME.app"
codesign --verify --deep --strict "$staging/$APP_NAME.app"
ln -s /Applications "$staging/Applications"

dmg="$output/SuperMover-$version.dmg"
# Work on a scratch image so a failed run never replaces a good one.
scratch="$work/SuperMover-$version.dmg"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$staging" -format UDZO -ov "$scratch"
codesign --force --timestamp --sign "$identity" "$scratch"

# --- Notarize --------------------------------------------------------------------

echo "==> Notarizing (this usually takes a few minutes)"
submission="$(xcrun notarytool submit "$scratch" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1)" || {
  echo "$submission" >&2
  fail "notarization submission failed"
}
if [[ "$submission" != *"status: Accepted"* ]]; then
  echo "$submission" >&2
  id="$(sed -n 's/^ *id: *//p' <<<"$submission" | head -1)"
  fail "notarization was not accepted; see: xcrun notarytool log $id --keychain-profile $NOTARY_PROFILE"
fi
xcrun stapler staple "$scratch" >/dev/null
xcrun stapler validate "$scratch" >/dev/null
spctl --assess --type open --context context:primary-signature "$scratch" \
  || fail "Gatekeeper does not accept the disk image"
/bin/mv -f "$scratch" "$dmg"

echo "==> Built $dmg"

# --- Update feed -----------------------------------------------------------------

# The feed tells installed copies that this version exists and where to get it.
echo "==> Writing the update feed"
feed="$work/feed"
mkdir -p "$feed"
cp "$dmg" "$feed/"
sparkle_bin="$derived/SourcePackages/artifacts/sparkle/Sparkle/bin"
# Installed copies only accept updates signed with the key built into them.
[[ "$("$sparkle_bin/generate_keys" -p 2>/dev/null | tail -1)" == "$(setting SUPublicEDKey)" ]] \
  || fail "the Sparkle key in the keychain does not match SUPublicEDKey in project.yml"
# Written from scratch each time: the generator keeps entries from an existing feed,
# and an old signed entry would hide a new one that failed to sign.
appcast="$work/appcast.xml"
"$sparkle_bin/generate_appcast" \
  --download-url-prefix "$REPO_URL/releases/download/$tag/" \
  --link "$REPO_URL" \
  -o "$appcast" "$feed"
# The app refuses a download or a feed that isn't signed, so don't publish either.
grep -q 'sparkle:edSignature=' "$appcast" && grep -q 'sparkle-signatures' "$appcast" \
  || fail "the update feed or its download is not signed; is the Sparkle key in the keychain?"
grep -q "<sparkle:version>$build</sparkle:version>" "$appcast" \
  || fail "the update feed does not describe build $build"
grep -q "url=\"$REPO_URL/releases/download/$tag/SuperMover-$version.dmg\"" "$appcast" \
  || fail "the update feed does not point at this release's download"
[[ "$(grep -c '<item>' "$appcast")" == 1 ]] || fail "the update feed should describe exactly one version"
/bin/mv -f "$appcast" "$output/appcast.xml"
appcast="$output/appcast.xml"

# --- Publish ---------------------------------------------------------------------

if [[ -n "${SKIP_PUBLISH:-}" ]]; then
  echo "==> SKIP_PUBLISH is set: nothing committed, tagged, or uploaded"
  exit 0
fi

published=1
if [[ -n "$(git status --porcelain project.yml)" ]]; then
  git add project.yml
  git commit --quiet -m "Release $version"
fi
git tag -a "$tag" -m "$APP_NAME $version"
# Both refs or neither, so a rejected push cannot leave a tag without its commit.
git push --quiet --atomic origin main "$tag" || {
  echo "error: the push failed; the release commit and tag $tag exist only locally. Finish with:" >&2
  echo "  git push --atomic origin main $tag" >&2
  echo "  gh release create $tag '$dmg' '$appcast' --title '$APP_NAME $version' --generate-notes" >&2
  exit 1
}
gh release create "$tag" "$dmg" "$appcast" --title "$APP_NAME $version" --generate-notes || {
  echo "error: $tag is pushed but the GitHub release was not created. Finish it with:" >&2
  echo "  gh release create $tag '$dmg' '$appcast' --title '$APP_NAME $version' --generate-notes" >&2
  exit 1
}

echo "==> Published $tag"
