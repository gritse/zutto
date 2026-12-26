#!/bin/sh
#
# Writes the commit the app is built from into the app, as ZuttoCommit.txt among its
# resources: the short name of the checkout's commit, with `+` after it when a file
# that git does not ignore, one it does not follow yet too, says something else than
# the commit does, and an empty line when the source is no checkout or git cannot say.
# The app's engine reads it when the store is made and hands it to the screens
# (`ZuttoStore.build`, `AppBuild.commit`), so that a person can tell which Zutto is on
# the phone.
#
# The source is a checkout only when its top is the project's folder: a copy without
# git that lies inside another repository would otherwise say that repository's commit.
#
# The target's build phase "Say the commit" runs it in every build, as nothing a build
# can be told of says that the commit changed. It asks git, which reads wherever the
# checkout keeps its files, so the target's scripts are not sandboxed
# (ENABLE_USER_SCRIPT_SANDBOXING). The file is written only when it would say something
# else, so that a build that changed nothing signs nothing again.

set -u

file="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ZuttoCommit.txt"

commit=

if prefix=$(git -C "$SRCROOT" rev-parse --show-prefix 2> /dev/null) && [ -z "$prefix" ]; then
    commit=$(git -C "$SRCROOT" rev-parse --short=8 HEAD 2> /dev/null) || commit=

    # Without the locks git takes only to save itself work: a build must not hold up
    # whatever else uses the checkout meanwhile.
    if [ -n "$commit" ] && [ -n "$(git --no-optional-locks -C "$SRCROOT" status --porcelain 2> /dev/null)" ]; then
        commit="$commit+"
    fi
fi

if [ -f "$file" ] && [ "$(cat "$file")" = "$commit" ]; then
    exit 0
fi

mkdir -p "$(dirname "$file")"
printf '%s\n' "$commit" > "$file"
