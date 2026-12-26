#!/usr/bin/env bash
# Checks that need no Tails stick and no root:
#   1. install.sh carries identical copies of tails-bigfont and tails-bigfont.1
#   2. the man page formats, whatis can read it, and it has every option
#   3. install.sh installs both, here into a temporary home, twice
# Usage: tests/check.sh   (needs groff and man-db)
#
# Copyright (c) 2026 https://github.com/doug445 [spilled-bowline0j@icloud.com]
# SPDX-License-Identifier: MIT
set -u
cd "$(dirname "$0")/.." || exit 1
for c in groff lexgrog; do command -v "$c" >/dev/null || { echo "missing tool: $c (groff, man-db)"; exit 1; }; done
fail=0
pass() { echo "PASS: $*"; }
bad()  { echo "FAIL: $*"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

embedded() { awk -v m="$1" '$0==m {exit} on {print} index($0, "<<\047" m "\047") {on=1}' install.sh; }
embedded TAILS_BIGFONT_EOF     | cmp -s - tails-bigfont   && pass "install.sh carries this tails-bigfont"   || bad "tails-bigfont differs from the copy in install.sh"
embedded TAILS_BIGFONT_MAN_EOF | cmp -s - tails-bigfont.1 && pass "install.sh carries this tails-bigfont.1" || bad "tails-bigfont.1 differs from the copy in install.sh"

out=$(groff -man -ww -Tutf8 -z tails-bigfont.1 2>&1)
if [ -z "$out" ]; then pass "the page formats without a warning"; else bad "groff: $out"; fi
names=$(lexgrog tails-bigfont.1 2>/dev/null)
for n in tails-bigfont tailsfont tailsbig; do
  case "$names" in *"\"$n - "*) pass "whatis finds $n" ;; *) bad "whatis does not find $n: $names" ;; esac
done
in_code=$(sed -n '/^# ---- args/,/^done/p' tails-bigfont | grep -oE '^ +(-[a-zA-Z]\|)?--[a-z-]+\)' | grep -oE -- '--?[a-zA-Z][a-z-]*' | sort -u)
in_page=$(sed 's/\\f[BIR]//g; s/\\-/-/g' tails-bigfont.1 | sed -n '/^\.SH OPTIONS/,/^\.SH SECURE/p' | grep -A1 '^\.TP' | grep -oE -- '(^|, )--?[a-zA-Z][a-z-]*' | tr -d ' ,' | sort -u)
if [ -n "$in_code" ] && [ "$in_code" = "$in_page" ]; then pass "the page has the options of the tool ($(echo "$in_code" | wc -l))"
else bad "options differ (< tool, > page):"; diff <(echo "$in_code") <(echo "$in_page"); fi

for o in -d --timeout -s; do
  out=$(./tails-bigfont $o 2>&1); rc=$?
  if [ "$rc" = 1 ] && [ "$out" = "tails-bigfont: $o needs a value (try --help)" ]; then pass "$o without a value is explained"; else bad "$o without a value: exit $rc: $out"; fi
done

# Without root and without sudo it installs into the home directory. So that it
# does so here too, it gets a PATH that has no sudo.
mkdir "$T/tools" "$T/home"
for c in bash id mkdir mktemp cat cp chmod rm ln awk grep tee sed; do ln -s "$(command -v "$c")" "$T/tools/$c"; done
if [ "$(id -u)" = 0 ]; then echo "SKIP: installing (as root it would go into /usr/local)"
else
  for i in 1 2; do
    out=$(env -i HOME="$T/home" PATH="$T/tools" bash install.sh 2>&1) || bad "install.sh, run $i: exit $?: $out"
  done
  L="$T/home/.local"
  if cmp -s tails-bigfont "$L/bin/tails-bigfont" && [ -x "$L/bin/tailsbig" ] && [ -x "$L/bin/tailsfont" ]; then pass "install.sh installs the commands"; else bad "commands missing: $out"; fi
  if cmp -s tails-bigfont.1 "$L/share/man/man1/tails-bigfont.1" && cmp -s tails-bigfont.1 "$L/share/man/man1/tailsbig.1" \
     && cmp -s tails-bigfont.1 "$L/share/man/man1/tailsfont.1"; then pass "install.sh installs the man page under every name"; else bad "man pages missing: $out"; fi
fi
exit $fail
