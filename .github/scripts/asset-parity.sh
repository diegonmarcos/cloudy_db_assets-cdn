#!/usr/bin/env bash
# Asset parity (#2423): every file under b-Media and b_Media at <base> is still at the same path in
# <head> (its published URL resolves) with the same content. b-Media is the old public path of the
# same assets: raw and jsDelivr do not follow directory symlinks, so it can only resolve as real
# tree entries, and each must stay identical to its b_Media twin. Needs only trees.
#   asset-parity.sh <base> <head> | asset-parity.sh --self-test
set -euo pipefail

parity() {
  local base head
  base="$(git -c core.quotepath=false ls-tree -r "$1" -- b-Media b_Media)"
  head="$(git -c core.quotepath=false ls-tree -r "$2" -- b-Media b_Media)"
  awk -F'\t' '
    NF == 2 { split($1, m, " "); if (FNR == NR) was[$2] = m[3]; else now[$2] = m[3] }
    END {
      for (p in was) if (!(p in now)) { print "URL broken: " p; bad++ } else if (now[p] != was[p]) { print "content changed: " p; bad++ }
      for (p in now) if (p ~ /^b-Media\//) { t = p; sub(/^b-Media/, "b_Media", t); if (now[t] != now[p]) { print "differs from twin: " p; bad++ } }
      for (p in was) total++
      printf "%d baseline files, %d failures\n", total, bad
      exit (bad || !total) ? 1 : 0
    }' <(printf '%s\n' "$base") <(printf '%s\n' "$head")
}

self_test() {
  d="$(mktemp -d)"; trap 'rm -rf "$d"' EXIT
  cd "$d"; git init -q .; git config user.email t@t; git config user.name t
  mkdir b-Media b_Media; echo a > b-Media/a; echo a > b_Media/a; echo b > b_Media/b
  git add b-Media b_Media; git commit -qm base
  parity HEAD HEAD >/dev/null || { echo "SELF-TEST FAIL: unchanged tree flagged"; return 1; }
  mutant() { git commit -qam m; if parity HEAD~1 HEAD >/dev/null; then echo "SELF-TEST FAIL: mutant survived: $1"; exit 1; fi; git reset -q --hard HEAD~1; }
  git rm -q b-Media/a; mutant "dropped URL"
  git rm -q b_Media/b; mutant "dropped asset"
  echo x > b_Media/a; mutant "alias diverged"
  echo "self-test ok: unchanged passes, three mutants fail"
}

if [ "${1:-}" = "--self-test" ]; then self_test; else parity "${1:?base}" "${2:-HEAD}"; fi
