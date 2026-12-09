set shell := ["bash", "-uc"]

bundle := "build/linux/x64/release/bundle"
deb := "epitaka-linux-x64.deb"

# Upstream tags releases without bumping pubspec (v1.1.1 sits on a pubspec that
# still reads 1.1.0), so the tag is the truer version. It is stamped into the
# build as well as the package, otherwise the app compares its stale pubspec
# version against the GitHub tag and nags about an update it already is.
# The highest tag in the history, not `git describe`: that gives the NEAREST
# tag, which was v1.1.14 while v1.1.15 was also merged (2026-12-09).
version := `t=$(git tag --merged HEAD 2>/dev/null | grep -E '^v?[0-9]+(\.[0-9]+)+$' | sed 's/^v//' | sort -V | tail -1); t=${t%%+*}; echo "${t:-$(grep -E '^version:' pubspec.yaml | cut -d' ' -f2 | cut -d'+' -f1)}"`
# The build number always comes from pubspec — tags carry no equivalent, and
# omitting it while passing --build-name makes flutter drop it to 0.
build_number := `v=$(grep -E '^version:' pubspec.yaml | cut -d' ' -f2); n=${v#*+}; echo "$([ "$n" = "$v" ] && echo 0 || echo "$n")"`

# List all commands
default:
    @just --list

# Rebuild the Linux release from the current source, repackage, install and restart
linux-update: linux-build linux-deb linux-install linux-restart

# Update this checkout from upstream main, with its release tags
pull:
    git pull --ff-only origin main
    git fetch origin --tags --force

# Build the Linux release, stamped with the release tag's version
linux-build:
    @echo "Building version {{version}} ({{build_number}})"
    dart run tool/gen_app_version.dart
    flutter build linux --release --build-name={{version}} --build-number={{build_number}} --dart-define=APP_VERSION={{version}} --dart-define=APP_BUILD_NUMBER={{build_number}}

# Package the Linux build as a .deb
linux-deb:
    install/linux/build-deb.sh "{{version}}" "{{bundle}}" "{{deb}}"

# Local builds keep the pubspec version, so apt sees "already the newest
# version" and silently skips the install; --reinstall forces it. The check
# fails the recipe (and so the restart) if the old app code is still in place.
# Install the .deb, forcing a reinstall, and check it landed
linux-install:
    sudo apt install --reinstall -y ./{{deb}}
    cmp -s {{bundle}}/lib/libapp.so /opt/epitaka/lib/libapp.so || { echo "Install did not land: /opt/epitaka/lib/libapp.so differs from the new build" >&2; exit 1; }

# Restart the installed Linux app
linux-restart:
    #!/usr/bin/env bash
    set -uo pipefail
    pkill -x epitaka && sleep 1
    gtk-launch epitaka >/dev/null 2>&1 &
    echo "ePitaka restarted"

# A debug build with hot reload: in this terminal, r loads code changes in
# about a second, R restarts the app, q quits. It shares the installed app's
# databases and settings, so the installed copy is closed first. flutter run
# cannot stamp the release tag's version, so the app may offer an update on
# start (see the version note at the top).
# Run the current source live on Linux, with hot reload
linux-run:
    -pkill -x epitaka
    flutter run -d linux

# The dictionary database is built in the dpd-db repo and lands in its exporter/share folder.
# Its stamp lives under build/, like the phone's, so `flutter clean` re-copies.
linux_docs_dbs := "dpd-mobile.db"
linux_export_dir := "../dpd-db/exporter/share"
linux_sent_dir := "build/linux-db-sent"

# The source file is open with unsaved pages in its -wal file, so it is
# snapshotted. A stale -wal next to a replaced file would be replayed onto it.
# Copy the dictionary database from the dpd-db export folder into the Linux app
linux-db:
    #!/usr/bin/env bash
    set -euo pipefail
    dest=$(cat "$HOME/.local/share/epitaka_db_path" 2>/dev/null || echo "$HOME/.local/share/com.dn.epitaka")
    mkdir -p "{{linux_sent_dir}}" "$dest"
    for db in {{linux_docs_dbs}}; do
        src="{{linux_export_dir}}/$db"
        stamp=$(stat -c '%s %Y' "$src" "$src-wal" 2>/dev/null | tr '\n' ' ' || true)
        if [ -e "$dest/$db" ] && [ "$stamp" = "$(cat "{{linux_sent_dir}}/$db" 2>/dev/null)" ]; then
            echo "$db: unchanged since the last copy, kept"
            continue
        fi
        pkill -x epitaka || true
        sleep 1
        echo "$db: snapshot and copy…"
        sqlite3 "$src" ".backup '$dest/$db.new'"
        mv "$dest/$db.new" "$dest/$db"
        rm -f "$dest/$db-wal" "$dest/$db-shm"
        echo "$stamp" > "{{linux_sent_dir}}/$db"
        echo "$db: copied ($(stat -c %s "$dest/$db") bytes)"
    done

android_pkg := "com.dn.epitaka"
android_apk := "build/app/outputs/flutter-apk/app-prod-debug.apk"
# Content databases: re-sent when the desktop copy changed since the last send.
android_content_dbs := "epitaka.db epitaka_en.db dpd-mobile.db"
# User data (bookmarks, history, notes, search index): sent only when the
# phone has none, never overwritten, so nothing added on the phone is lost.
android_user_dbs := "app_data.db"
# What was last sent, per database. Under build/, so `flutter clean` just
# makes the next android-db re-send everything.
android_sent_dir := "build/android-db-sent"

# Build the current source, replace the app on the connected phone and start it
android-update: android-build android-install android-start

# Debug, because only a debuggable app accepts files into its private folder
# (run-as), and a release build needs the developer's signing key.
# Build a debug APK of the current source
android-build:
    flutter build apk --debug --flavor prod

# A Play Store install is signed with the developer's key, so Android refuses
# to update it with this build; it is uninstalled first, which deletes its
# data. Later runs update in place and keep the phone's data.
# Install the APK on the phone, replacing the app
android-install:
    #!/usr/bin/env bash
    set -euo pipefail
    adb get-state >/dev/null
    if ! out=$(adb install -r "{{android_apk}}" 2>&1); then
        if grep -q INSTALL_FAILED_UPDATE_INCOMPATIBLE <<<"$out"; then
            echo "The installed app is signed with another key. Uninstalling it (its data on the phone is deleted)."
            adb uninstall "{{android_pkg}}"
            adb install "{{android_apk}}"
        else
            echo "$out" >&2
            exit 1
        fi
    fi
    echo "Installed $(adb shell dumpsys package {{android_pkg}} | grep -m1 versionName | tr -d ' ')"

# The app writes indexes into its databases on both machines, so the phone's
# copy never matches the desktop's; the change check compares the desktop
# file (and its -wal) against what was last sent instead. The desktop files
# are open with unsaved pages in their -wal files, so each is snapshotted.
# Copy new or changed desktop databases into the app on the phone
android-db:
    #!/usr/bin/env bash
    set -euo pipefail
    src=$(cat "$HOME/.local/share/epitaka_db_path" 2>/dev/null || echo "$HOME/.local/share/com.dn.epitaka")
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p "{{android_sent_dir}}"
    adb shell am force-stop "{{android_pkg}}"
    adb shell run-as "{{android_pkg}}" mkdir -p app_flutter
    send() {
        local db=$1 stamp=$2
        echo "$db: snapshot and copy…"
        sqlite3 "$src/$db" ".backup '$tmp/$db'"
        adb push "$tmp/$db" "/data/local/tmp/$db"
        adb shell "cat /data/local/tmp/$db | run-as {{android_pkg}} sh -c 'cat > app_flutter/$db'"
        adb shell rm "/data/local/tmp/$db"
        # A stale -wal next to a replaced file would be replayed onto it.
        adb shell run-as "{{android_pkg}}" rm -f "app_flutter/$db-wal" "app_flutter/$db-shm"
        local sent got
        sent=$(stat -c %s "$tmp/$db")
        got=$(adb shell run-as "{{android_pkg}}" stat -c %s "app_flutter/$db")
        rm "$tmp/$db"
        if [ "$sent" != "$got" ]; then
            echo "$db: copy is incomplete ($got of $sent bytes)" >&2
            exit 1
        fi
        echo "$stamp" > "{{android_sent_dir}}/$db"
        echo "$db: copied ($sent bytes)"
    }
    on_phone() { adb shell run-as "{{android_pkg}}" test -e "app_flutter/$1"; }
    for db in {{android_content_dbs}}; do
        stamp=$(stat -c '%s %Y' "$src/$db" "$src/$db-wal" 2>/dev/null | tr '\n' ' ' || true)
        if on_phone "$db" && [ "$stamp" = "$(cat "{{android_sent_dir}}/$db" 2>/dev/null)" ]; then
            echo "$db: unchanged since the last send, kept"
        else
            send "$db" "$stamp"
        fi
    done
    for db in {{android_user_dbs}}; do
        if on_phone "$db"; then
            echo "$db: the phone has its own, kept"
        else
            send "$db" "first copy"
        fi
    done

# Profile build: compiled like a release, so timings are real; the plugin signs it
# with the debug key, so it updates the installed app in place and keeps its data.
# Build a profile APK and install it on the phone (never uninstalls)
android-profile:
    flutter build apk --profile --flavor prod
    adb install -r build/app/outputs/flutter-apk/app-prod-profile.apk

# Same as android-build and android-install, but with hot reload: in this
# terminal, r loads code changes in about a second, R restarts the app, q quits.
# It uses the same debug build and app id, so the phone's data is kept. If the
# installed app is signed with another key, run android-install once first.
# Run the current source live on the phone, with hot reload
android-run:
    flutter run --flavor prod

# Start the app on the phone
android-start:
    adb shell monkey -p "{{android_pkg}}" -c android.intent.category.LAUNCHER 1 >/dev/null
    @echo "ePitaka started on the phone"

# The files share eight processes, so the compiler is not the queue. A leak
# between files can show here; `just test-files` is the check before a PR.
# Run every test through the combined files (the routine full run)
test:
    uv run scripts/combine_tests.py
    mkdir -p build
    flutter test --file-reporter json:build/test_combined.json test/_combined/shard_*.dart

# One process per file, as before. Slow, but no file can affect another.
# Run every test file on its own (once before each PR)
test-files:
    mkdir -p build
    flutter test --file-reporter json:build/test_files.json $(find test -name "*_test.dart" ! -name mdx_repro_test.dart ! -path "test/_combined/*" | sort)
