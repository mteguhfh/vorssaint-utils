#!/bin/bash
# verify-intel-ventura.sh — verify an Intel/Ventura app bundle.
#
# Usage: Tools/verify-intel-ventura.sh "path/to/SaintBar for Intel Mac.app"
#
# Env (all optional):
#   EXPECT_ARCH          default x86_64
#   EXPECT_MIN_MACOS     default 13.0
#   STRICT_MINOS         1 (default): every Mach-O minos must equal
#                        EXPECT_MIN_MACOS exactly. 0: only fail when greater.
#   EXPECT_BUNDLE_ID     if set, CFBundleIdentifier + codesign identifier
#   EXPECT_DISPLAY_NAME  if set, CFBundleDisplayName (fallback CFBundleName)
#   EXPECT_ADHOC         1: signature must be ad-hoc
#
# Exits non-zero on the first violation class found; prints a table of every
# Mach-O checked. Requires: lipo, otool, codesign, PlistBuddy (Xcode/CLT).
set -euo pipefail

APP="${1:?usage: verify-intel-ventura.sh <path-to-.app>}"
EXPECT_ARCH="${EXPECT_ARCH:-x86_64}"
EXPECT_MIN_MACOS="${EXPECT_MIN_MACOS:-13.0}"
STRICT_MINOS="${STRICT_MINOS:-1}"
EXPECT_BUNDLE_ID="${EXPECT_BUNDLE_ID:-}"
EXPECT_DISPLAY_NAME="${EXPECT_DISPLAY_NAME:-}"
EXPECT_ADHOC="${EXPECT_ADHOC:-0}"
PLISTBUDDY="${PLISTBUDDY:-/usr/libexec/PlistBuddy}"

fail() { echo "FAIL: $*" >&2; exit 1; }
note() { echo "  $*"; }

[[ -d "$APP" ]] || fail "app bundle not found: $APP"
INFO_PLIST="$APP/Contents/Info.plist"
[[ -f "$INFO_PLIST" ]] || fail "missing $INFO_PLIST"

plist_get() { # plist_get <plist> <key> -> value or empty
  "$PLISTBUDDY" -c "Print :$2" "$1" 2>/dev/null || true
}

# --- Bundle identity -------------------------------------------------------
EXECUTABLE="$(plist_get "$INFO_PLIST" CFBundleExecutable)"
[[ -n "$EXECUTABLE" ]] || fail "CFBundleExecutable missing in $INFO_PLIST"
MAIN_EXE="$APP/Contents/MacOS/$EXECUTABLE"
[[ -f "$MAIN_EXE" ]] || fail "main executable missing: $MAIN_EXE"
[[ -x "$MAIN_EXE" ]] || fail "main executable not executable: $MAIN_EXE"

BUNDLE_ID="$(plist_get "$INFO_PLIST" CFBundleIdentifier)"
[[ -n "$BUNDLE_ID" ]] || fail "CFBundleIdentifier missing"
if [[ -n "$EXPECT_BUNDLE_ID" && "$BUNDLE_ID" != "$EXPECT_BUNDLE_ID" ]]; then
  fail "CFBundleIdentifier is '$BUNDLE_ID', expected '$EXPECT_BUNDLE_ID'"
fi

if [[ -n "$EXPECT_DISPLAY_NAME" ]]; then
  DISPLAY_NAME="$(plist_get "$INFO_PLIST" CFBundleDisplayName)"
  [[ -n "$DISPLAY_NAME" ]] || DISPLAY_NAME="$(plist_get "$INFO_PLIST" CFBundleName)"
  [[ "$DISPLAY_NAME" == "$EXPECT_DISPLAY_NAME" ]] \
    || fail "display name is '$DISPLAY_NAME', expected '$EXPECT_DISPLAY_NAME'"
fi

LS_MIN="$(plist_get "$INFO_PLIST" LSMinimumSystemVersion)"
[[ "$LS_MIN" == "$EXPECT_MIN_MACOS" ]] \
  || fail "LSMinimumSystemVersion is '${LS_MIN:-<missing>}', expected '$EXPECT_MIN_MACOS'"

VERSION="$(plist_get "$INFO_PLIST" CFBundleShortVersionString)"
echo "App: $APP"
note "bundle id : $BUNDLE_ID"
note "version   : ${VERSION:-<unknown>}"
note "executable: $EXECUTABLE"
note "LSMinimumSystemVersion: $LS_MIN"

# --- Every .appex: LSMinimumSystemVersion + executable present -------------
APPEX_COUNT=0
while IFS= read -r -d '' appex_plist; do
  APPEX_COUNT=$((APPEX_COUNT + 1))
  appex_dir="$(dirname "$(dirname "$appex_plist")")"
  appex_min="$(plist_get "$appex_plist" LSMinimumSystemVersion)"
  [[ "$appex_min" == "$EXPECT_MIN_MACOS" ]] \
    || fail "$appex_dir LSMinimumSystemVersion is '${appex_min:-<missing>}', expected '$EXPECT_MIN_MACOS'"
  appex_exe_name="$(plist_get "$appex_plist" CFBundleExecutable)"
  [[ -n "$appex_exe_name" ]] || fail "$appex_dir CFBundleExecutable missing"
  [[ -x "$appex_dir/Contents/MacOS/$appex_exe_name" ]] \
    || fail "$appex_dir executable missing/not executable: Contents/MacOS/$appex_exe_name"
  note "appex ok  : ${appex_dir#"$APP"/} (LSMinimum $appex_min)"
done < <(find "$APP/Contents/PlugIns" -path '*.appex/Contents/Info.plist' -print0 2>/dev/null)
note "appex count: $APPEX_COUNT"

# --- Version compare (numeric, dotted) -------------------------------------
ver_gt() { # ver_gt A B -> true if A > B
  local a="$1" b="$2" ai bi i
  local IFS=.
  # shellcheck disable=SC2206
  local -a av=($a) bv=($b)
  for i in 0 1 2; do
    ai="${av[$i]:-0}"; bi="${bv[$i]:-0}"
    ai="${ai%%[!0-9]*}"; bi="${bi%%[!0-9]*}"
    [[ -n "$ai" ]] || ai=0
    [[ -n "$bi" ]] || bi=0
    if (( 10#$ai > 10#$bi )); then return 0; fi
    if (( 10#$ai < 10#$bi )); then return 1; fi
  done
  return 1
}

# --- Mach-O sweep over the whole bundle ------------------------------------
is_macho_magic() { # first 4 bytes match a Mach-O / universal magic
  local magic
  magic="$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')"
  case "$magic" in
    feedface|cefaedfe|feedfacf|cffaedfe|cafebabe|bebafeca|cafebabf|bfbafeca)
      return 0 ;;
    *) return 1 ;;
  esac
}

must_be_macho() { # locations where a non-Mach-O file means a broken build
  case "$1" in
    *.dylib) return 0 ;;
    */Contents/MacOS/*) return 0 ;;
    */Contents/Library/LaunchServices/*) return 0 ;;
    *) return 1 ;;
  esac
}

minos_of() { # all minos/version values from LC_BUILD_VERSION / LC_VERSION_MIN_MACOSX
  otool -l "$1" 2>/dev/null | awk '
    /cmd LC_BUILD_VERSION/       { want = "minos";   next }
    /cmd LC_VERSION_MIN_MACOSX/  { want = "version"; next }
    want != "" && $1 == want     { print $2; want = "" }
  '
}

MACHO_COUNT=0
SCRIPT_COUNT=0
printf '%-72s %-10s %s\n' "Mach-O" "arch" "minos"
while IFS= read -r -d '' f; do
  rel="${f#"$APP"/}"
  if ! is_macho_magic "$f"; then
    if must_be_macho "$f"; then
      fail "$rel should be Mach-O but is not (file: $(file -b "$f"))"
    fi
    if [[ -x "$f" ]]; then
      SCRIPT_COUNT=$((SCRIPT_COUNT + 1))
      note "non-Mach-O executable (script?): $rel"
    fi
    continue
  fi

  lipo_info="$(lipo -info "$f" 2>/dev/null)" \
    || fail "$rel has Mach-O magic but lipo cannot read it (truncated/corrupt?)"
  case "$lipo_info" in
    *"are: "*)            archs="${lipo_info##*are: }" ;;
    *"is architecture: "*) archs="${lipo_info##*is architecture: }" ;;
    *) fail "$rel: unparseable lipo output: $lipo_info" ;;
  esac
  archs="$(printf '%s' "$archs" | tr -s ' ' | sed 's/^ //; s/ $//')"
  [[ "$archs" == "$EXPECT_ARCH" ]] \
    || fail "$rel arch is '$archs', expected exactly '$EXPECT_ARCH' (no arm64/fat slices allowed)"

  minos_list="$(minos_of "$f")"
  [[ -n "$minos_list" ]] \
    || fail "$rel has no LC_BUILD_VERSION/LC_VERSION_MIN_MACOSX minos"
  for minos in $minos_list; do
    if ver_gt "$minos" "$EXPECT_MIN_MACOS"; then
      fail "$rel minos $minos > $EXPECT_MIN_MACOS (would not launch on Ventura)"
    fi
    if [[ "$STRICT_MINOS" == "1" && "$minos" != "$EXPECT_MIN_MACOS" ]]; then
      fail "$rel minos is $minos, expected exactly $EXPECT_MIN_MACOS (STRICT_MINOS=1)"
    fi
  done

  MACHO_COUNT=$((MACHO_COUNT + 1))
  printf '%-72s %-10s %s\n' "$rel" "$archs" "$(printf '%s' "$minos_list" | tr '\n' ' ')"

  # Individual signature check. The .appex executable is covered by
  # verifying the .appex bundle itself below.
  case "$f" in
    *.appex/Contents/MacOS/*) : ;;
    *) codesign --verify --strict "$f" \
         || fail "codesign --verify --strict failed: $rel" ;;
  esac
done < <(find "$APP" -type f -print0)

[[ "$MACHO_COUNT" -ge 1 ]] || fail "no Mach-O files found in bundle"
# Expected shape today: main exe + fan helper + Now Playing dylib + appex exe.
if [[ "$MACHO_COUNT" -lt 4 ]]; then
  echo "WARN: only $MACHO_COUNT Mach-O file(s); expected at least 4 (app, helper, dylib, appex)" >&2
fi
note "Mach-O files verified: $MACHO_COUNT (non-Mach-O executables: $SCRIPT_COUNT)"

# --- Symlinks must stay inside the bundle ----------------------------------
while IFS= read -r -d '' link; do
  target="$(readlink "$link")"
  case "$target" in
    /*) fail "absolute symlink in bundle: ${link#"$APP"/} -> $target" ;;
  esac
done < <(find "$APP" -type l -print0)

# --- Bundle-level signature -------------------------------------------------
codesign --verify --deep --strict --verbose=2 "$APP" \
  || fail "codesign --verify --deep --strict failed for $APP"
while IFS= read -r -d '' appex; do
  codesign --verify --strict "$appex" \
    || fail "codesign --verify --strict failed for ${appex#"$APP"/}"
done < <(find "$APP/Contents/PlugIns" -name '*.appex' -print0 2>/dev/null)

SIGN_INFO="$(codesign -dv "$APP" 2>&1 || true)"
note "codesign identifier: $(printf '%s\n' "$SIGN_INFO" | sed -n 's/^Identifier=//p')"
note "codesign signature : $(printf '%s\n' "$SIGN_INFO" | sed -n 's/^Signature=//p')"
if [[ -n "$EXPECT_BUNDLE_ID" ]]; then
  printf '%s\n' "$SIGN_INFO" | grep -qx "Identifier=$EXPECT_BUNDLE_ID" \
    || fail "codesign Identifier does not match $EXPECT_BUNDLE_ID"
fi
if [[ "$EXPECT_ADHOC" == "1" ]]; then
  printf '%s\n' "$SIGN_INFO" | grep -qx "Signature=adhoc" \
    || fail "expected ad-hoc signature, got: $(printf '%s\n' "$SIGN_INFO" | grep -E '^(Signature|Authority)=' || echo '<none>')"
fi

echo "OK: $APP is $EXPECT_ARCH-only, minos $EXPECT_MIN_MACOS, LSMinimum $EXPECT_MIN_MACOS, signature valid."
