#!/usr/bin/env bash
# Offers a release of Zutto to the Zuttos that are installed: puts its entry into the
# appcast that Sparkle reads (https://gritse.github.io/zutto/appcast.xml), signed with
# the key that signs updates, and sets the GitHub release's flags to match.
#
#   scripts/rollout.sh <tag> <stable|beta|remove> [--phased <seconds>] [--notes <file.md>] [--dry-run] [--yes]
#
#   stable   the entry without a channel, for every Zutto; also how a beta is promoted.
#            The release becomes a full release and the latest one.
#   beta     the entry in the beta channel, for a Zutto with auto-update-channel = beta.
#            The release stays a prerelease, as release.yml publishes every release.
#   remove   takes the version's entry out. Whoever updated to it keeps it; the others
#            are offered the newest entry left. The release is left as it is.
#
#   --phased <seconds>  offers the entry to one seventh more of the Zuttos each interval
#                       (Sparkle's phased rollout; a check by hand always finds it)
#   --notes <file.md>   markdown shown in the update window, and put above the build's
#                       text in the GitHub release's notes. An entry rolled out without
#                       it has no notes in the window, so give it again when promoting.
#   --dry-run           every check, the entry and the diff; nothing is published
#   --yes               no question before publishing
#
# It runs on the maintainer's Mac, whose login Keychain has the private key, account
# `zutto` (made once with Sparkle's `generate_keys --account zutto`; its public half
# is ZUTTO_UPDATE_PUBLIC_KEY of the Release configuration in project.xcproj). In order,
# stopping at the first thing that is wrong, it:
#
#   1. finds Sparkle's sign_update and generate_keys (SPARKLE_BIN, else the newest
#      SourcePackages/artifacts/sparkle/Sparkle/bin in Zutto's DerivedData), gh, python3
#   2. downloads Zutto-<version>.zip from the GitHub release <tag>
#   3. verifies its build attestation: made by release.yml, from the tag
#   4. unpacks it and checks the app's code signature, the team, Gatekeeper and the
#      stapled ticket
#   5. reads the version (the tag's), the build number, the least macOS, the bundle
#      identifier, the feed (the one written here) and the public key (the Keychain's)
#      from its Info.plist
#   6. signs the zip
#   7. brings the gh-pages checkout to origin's gh-pages: ZUTTO_PAGES, by default
#      ~/Library/Caches/zutto-rollout/gh-pages, cloned from ZUTTO_PAGES_REMOTE, by
#      default this repository's origin, when it is not there. It is a cache: whatever
#      it has that origin does not, as a commit of a run that failed, is thrown away
#   8. puts the entry into appcast.xml with appcast.py, which refuses a build number that
#      is out of order with the entries there
#   9. signs the appcast, and verifies the signature
#  10. shows what changed, and asks
#  11. commits it, signed, to gh-pages, pushes it to origin (the mirror carries it to
#      GitHub, whose Pages serve it within about ten minutes), and sets the release's
#      flags and notes: stable makes it a full release, and the latest one when it is
#      the newest stable entry of the feed. A commit or a push that fails leaves the
#      checkout as origin has it.
#
# `remove` runs steps 1 and 7 to 11, without touching the release.
#
# gh-pages lives on origin, beside main, and is made once, by hand, before the first
# rollout:
#
#   git switch --orphan gh-pages
#   touch .nojekyll
#   git add .nojekyll
#   git commit -S -m "Start the pages that serve the appcast"
#   git push origin gh-pages
#   git switch main
#
# then on GitHub, once the mirror has it: Settings, Pages, "Deploy from a branch",
# gh-pages, / (root).
#
#   scripts/rollout.sh --test <folder> --key-file <file> [--url <base>] <tag> <stable|beta|remove> [...]
#
# writes the feed a Debug build reads, for trying an update by hand: the zip is
# <folder>/Zutto-<version>.zip, already there, and only its code signature is checked;
# the key is the private key in <file> (a base64 Ed25519 seed, as Sparkle's tools take
# it) and the Keychain is never read; the feed is <folder>/appcast.xml; the zip's URL is
# <base>/Zutto-<version>.zip, by default http://127.0.0.1:8377, where the folder is
# served (python3 -m http.server 8377 --bind 127.0.0.1 --directory <folder>). Neither gh
# nor git is run. The build's own feed must be <base>/appcast.xml, which keeps a test
# rollout from ever carrying a release build.

set -euo pipefail

repo=gritse/zutto
feed=https://gritse.github.io/zutto/appcast.xml
team=2QN8MRJ9Q8
account=zutto
scripts=$(cd "$(dirname "$0")" && pwd)
repository=$(dirname "$scripts")

fail() {
    echo "rollout.sh: $1" >&2
    exit 1
}

usage() {
    fail "usage: rollout.sh [--test <folder> --key-file <file> [--url <base>]] <tag> <stable|beta|remove> [--phased <seconds>] [--notes <file.md>] [--dry-run] [--yes]"
}

# The arguments.

test_folder=""
key_file=""
base=http://127.0.0.1:8377
phased=""
notes=""
dry_run=false
yes=false
positional=()

while [ $# -gt 0 ]; do
    case $1 in
    --test) test_folder=${2:?}; shift 2 ;;
    --key-file) key_file=${2:?}; shift 2 ;;
    --url) base=${2:?}; shift 2 ;;
    --phased) phased=${2:?}; shift 2 ;;
    --notes) notes=${2:?}; shift 2 ;;
    --dry-run) dry_run=true; shift ;;
    --yes) yes=true; shift ;;
    -*) usage ;;
    *) positional+=("$1"); shift ;;
    esac
done

[ ${#positional[@]} -eq 2 ] || usage

tag=${positional[0]}
what=${positional[1]}
version=${tag#v}
zip_name="Zutto-$version.zip"

[ "$tag" = "v$version" ] || fail "the tag is v<version>, as v0.1.3: $tag"

case $what in
stable | beta | remove) ;;
*) usage ;;
esac

if [ "$what" = remove ] && { [ -n "$phased" ] || [ -n "$notes" ]; }; then
    fail "remove takes neither --phased nor --notes"
fi

if [ -n "$notes" ]; then
    [ -f "$notes" ] || fail "no notes at $notes"
    notes=$(cd "$(dirname "$notes")" && pwd)/$(basename "$notes")
fi

if [ -n "$test_folder" ]; then
    [ -d "$test_folder" ] || fail "no folder at $test_folder"
    [ -n "$key_file" ] || fail "--test needs --key-file"
    [ -f "$key_file" ] || fail "no key file at $key_file"

    test_folder=$(cd "$test_folder" && pwd)
    base=${base%/}
    feed="$base/appcast.xml"
    keys=(--ed-key-file "$key_file")
else
    [ -z "$key_file" ] || fail "--key-file is for --test alone: a release is signed with the Keychain's key"

    keys=(--account "$account")
fi

# 1. The tools.

if [ -z "${SPARKLE_BIN:-}" ]; then
    SPARKLE_BIN=$(ls -td "$HOME"/Library/Developer/Xcode/DerivedData/Zutto-*/SourcePackages/artifacts/sparkle/Sparkle/bin 2>/dev/null | head -1 || true)
fi

[ -n "${SPARKLE_BIN:-}" ] ||
    fail "Sparkle's tools are not found in Zutto's DerivedData: build Zutto in Xcode once, or set SPARKLE_BIN to Sparkle's bin folder"

for tool in sign_update generate_keys; do
    [ -x "$SPARKLE_BIN/$tool" ] || fail "there is no $tool in $SPARKLE_BIN, which SPARKLE_BIN or Zutto's DerivedData names"
done

sign_update() {
    "$SPARKLE_BIN/sign_update" "${keys[@]}" "$@"
}

command -v python3 > /dev/null || fail "python3 is needed"

if [ -z "$test_folder" ]; then
    command -v gh > /dev/null || fail "gh is needed"
    command -v git > /dev/null || fail "git is needed"
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

plist() {
    /usr/libexec/PlistBuddy -c "Print $1" "$app/Contents/Info.plist" 2>/dev/null ||
        fail "the app's Info.plist has no $1"
}

if [ "$what" != remove ]; then
    # 2. and 3. The archive, and where it came from.

    archive="$work/$zip_name"

    if [ -n "$test_folder" ]; then
        [ -f "$test_folder/$zip_name" ] || fail "no $zip_name in $test_folder"
        cp "$test_folder/$zip_name" "$archive"
    else
        gh release download "$tag" -R "$repo" -p "$zip_name" -D "$work"
        gh attestation verify "$archive" \
            --repo "$repo" \
            --signer-workflow "$repo/.github/workflows/release.yml" \
            --source-ref "refs/tags/$tag"
    fi

    # 4. The app.

    mkdir "$work/unpacked"
    ditto -x -k "$archive" "$work/unpacked"
    app="$work/unpacked/Zutto.app"

    [ -d "$app" ] || fail "$zip_name has no Zutto.app at its top"

    codesign --verify --deep --strict "$app" || fail "the app's code signature is not valid"

    if [ -z "$test_folder" ]; then
        signed_by=$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')

        [ "$signed_by" = "$team" ] || fail "the app is signed by team '$signed_by', not $team"

        spctl --assess --type execute "$app" || fail "Gatekeeper refuses the app"
        xcrun stapler validate "$app" || fail "the app has no valid notarization ticket"
    fi

    # 5. What the app says of itself.

    short_version=$(plist CFBundleShortVersionString)
    build=$(plist CFBundleVersion)
    minimum_system=$(plist LSMinimumSystemVersion)
    bundle_id=$(plist CFBundleIdentifier)
    app_feed=$(plist SUFeedURL)
    app_key=$(plist SUPublicEDKey)

    [ "$short_version" = "$version" ] || fail "the app is version $short_version, the tag $tag"

    [[ $build =~ ^[1-9][0-9]*$ ]] || fail "the app's build number is not a whole number: $build"

    [ "$app_feed" = "$feed" ] ||
        fail "the app reads its updates from $app_feed, and this writes $feed: it could never be updated through this feed"

    if [ -z "$test_folder" ]; then
        keychain_key=$("$SPARKLE_BIN/generate_keys" --account "$account" -p) ||
            fail "the Keychain has no key that signs updates, account $account"

        [ "$app_key" = "$keychain_key" ] ||
            fail "the app's public key is $app_key, and the Keychain's is $keychain_key: the app could not be updated from with this key"
    fi

    # 6. The archive's signature.

    signature=$(sign_update -p "$archive")
    length=$(stat -f %z "$archive")

    if [ -n "$test_folder" ]; then
        url="$base/$zip_name"
    else
        url="https://github.com/$repo/releases/download/$tag/$zip_name"
    fi
fi

# 7. Where the feed is.

if [ -n "$test_folder" ]; then
    current="$test_folder/appcast.xml"
else
    pages=${ZUTTO_PAGES:-$HOME/Library/Caches/zutto-rollout/gh-pages}
    remote=${ZUTTO_PAGES_REMOTE:-$(git -C "$repository" remote get-url origin)}

    if [ ! -d "$pages/.git" ]; then
        mkdir -p "$(dirname "$pages")"
        git clone --branch gh-pages --single-branch "$remote" "$pages" ||
            fail "gh-pages cannot be cloned from $remote: make it once, as the top of this script says"
    fi

    git -C "$pages" fetch --quiet origin gh-pages ||
        fail "origin's gh-pages cannot be fetched into $pages"

    # A cache of origin's branch: what a run that failed left there is never published
    # by the next one without being in its diff.
    if [ "$(git -C "$pages" rev-parse HEAD)" != "$(git -C "$pages" rev-parse origin/gh-pages)" ] ||
        [ -n "$(git -C "$pages" status --porcelain)" ]; then
        echo "$pages had what origin's gh-pages does not: it is set back to origin's."
    fi

    git -C "$pages" checkout --quiet --force -B gh-pages origin/gh-pages
    git -C "$pages" clean --quiet -fdx

    current="$pages/appcast.xml"
fi

# 8. The entry.

if [ -f "$current" ]; then
    cp "$current" "$work/appcast.xml"
fi

if [ "$what" = remove ]; then
    python3 -I "$scripts/appcast.py" remove "$work/appcast.xml" --version "$version"
else
    entry=(
        --bundle-id "$bundle_id"
        --version "$version"
        --build "$build"
        --minimum-system "$minimum_system"
        --url "$url"
        --signature "$signature"
        --length "$length"
    )

    if [ "$what" = beta ]; then
        entry+=(--channel beta)
    fi

    if [ -n "$phased" ]; then
        entry+=(--phased "$phased")
    fi

    if [ -n "$notes" ]; then
        entry+=(--notes "$notes")
    fi

    python3 -I "$scripts/appcast.py" add "$work/appcast.xml" "${entry[@]}"
fi

if [ ! -f "$work/appcast.xml" ] || { [ -f "$current" ] && cmp -s "$current" "$work/appcast.xml"; }; then
    echo "Nothing to roll out."
    exit 0
fi

# 9. The feed's signature.

sign_update "$work/appcast.xml"
sign_update --verify "$work/appcast.xml" || fail "the appcast's signature does not verify"

# 10. What changes.

if [ -f "$current" ]; then
    diff -u "$current" "$work/appcast.xml" || true
else
    diff -u /dev/null "$work/appcast.xml" || true
fi

if $dry_run; then
    echo "Dry run: nothing was published."
    exit 0
fi

if ! $yes; then
    read -r -p "Roll out Zutto $version ($what)? [y/N] " answer

    [ "$answer" = y ] || [ "$answer" = Y ] || fail "nothing was published"
fi

# 11. Publish.

if [ -n "$test_folder" ]; then
    cp "$work/appcast.xml" "$current"
    echo "The feed in $test_folder has Zutto $version ($what)."
    exit 0
fi

# The release's notes: the given ones above the build's text that release.yml wrote,
# which begins with "Built from", so that a second rollout with notes replaces the first.
# (An empty array is spelled out where it is used: macOS's bash 3.2 takes it for unset.)
release_notes=()

if [ -n "$notes" ]; then
    gh release view "$tag" -R "$repo" --json body -q .body > "$work/body.md"

    {
        printf '%s\n\n' "$(cat "$notes")"
        sed -n '/^Built from /,$p' "$work/body.md"
    } > "$work/release-notes.md"

    grep -q '^Built from ' "$work/body.md" || cat "$work/body.md" >> "$work/release-notes.md"

    release_notes=(--notes-file "$work/release-notes.md")
fi

case $what in
stable) message="Roll out Zutto $version" ;;
beta) message="Roll out Zutto $version to beta" ;;
remove) message="Take Zutto $version out of the appcast" ;;
esac

if [ "$what" = beta ]; then
    gh release edit "$tag" -R "$repo" --prerelease ${release_notes[@]+"${release_notes[@]}"}
fi

# A commit that cannot be signed, or a push origin refuses, leaves the checkout as
# origin has it, so that the next run starts from what is published.
publish_failed() {
    git -C "$pages" reset --quiet --hard origin/gh-pages
    fail "$1: nothing was published, and $pages is as origin's gh-pages again"
}

cp "$work/appcast.xml" "$current"
touch "$pages/.nojekyll"
git -C "$pages" add appcast.xml .nojekyll
git -C "$pages" commit --quiet -S -m "$message" || publish_failed "the commit could not be made (can git sign?)"
git -C "$pages" push --quiet origin gh-pages || publish_failed "origin refused the push"

if [ "$what" = stable ]; then
    # Latest only when no newer stable entry is in the feed, as when an older version
    # is given again.
    latest=()

    if [ "$(python3 -I "$scripts/appcast.py" latest-stable "$current")" = "$version" ]; then
        latest=(--latest)
    fi

    gh release edit "$tag" -R "$repo" --prerelease=false ${latest[@]+"${latest[@]}"} ${release_notes[@]+"${release_notes[@]}"}
fi

echo "Zutto $version: $message, done. GitHub Pages serve it within about ten minutes."
