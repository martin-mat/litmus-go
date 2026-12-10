#!/usr/bin/env bash
# Usage: check.sh <mode> <case>...
# mode "fix817" or "fix818" expects that branch's behaviour, "released" the
# behaviour of the released go-runner, which the issues describe. Reads out/<case>.*.
set -uo pipefail
mode=$1; shift
fail=0
err() { echo "::error::$mode/$case: $*"; fail=1; }
num() { grep -oE "$1" "out/$case.helper" | grep -oE '[0-9]+$' | tail -1; }
between() { [ -n "$1" ] && [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
for case in "$@"; do
  v=$(cat "out/$case.verdict"); size=$(num 'SizeToFill\(KB\)"?[=:] ?[0-9]+'); used=$(num 'used ephemeral storage space: [0-9]+')
  echo "$mode/$case: verdict=$v size=${size:-?}KB used=${used:-?}KB"
  case "$mode/$case" in
    fix817/nohome)
      [ "$v" = Pass ] || err "verdict $v, expected Pass"
      grep -qE 'of=/proc/[0-9]+/root/diskfill ' "out/$case.helper" || err "did not fill /diskfill" ;;
    released/nohome)
      [ "$v" != Pass ] || err "verdict Pass, expected the /home failure"
      grep -q "root/home/diskfill': No such file or directory" "out/$case.result" || err "no /home error" ;;
    */withhome)
      [ "$v" = Pass ] || err "verdict $v, expected Pass"
      grep -qE 'of=/proc/[0-9]+/root/home/diskfill ' "out/$case.helper" || err "did not fill /home/diskfill"
      if [ "$mode" = fix818 ]; then between "$size" 50000 51200 || err "size $size, expected 50 % of 100Mi in KiB less the layer"
      else [ "$size" = 52429 ] || err "size $size, expected 52429 (kB-based, nothing subtracted)"; fi ;;
    fix817/emptysize)
      [ "$v" != Pass ] || err "verdict Pass, expected an error"
      grep -q "either provide ephemeral storage limit" "out/$case.result" || err "no size error" ;;
    released/emptysize)
      [ "$v" = Pass ] || err "verdict $v, expected the empty Pass"
      grep -q "No required free space found" "out/$case.helper" || err "the helper did fill" ;;
    */partial)
      [ "$v" != Pass ] || err "verdict Pass, expected the fill to fail"
      grep -q "No space left on device" "out/$case.result" || err "no ENOSPC"
      left=$(kubectl -n demo exec deploy/smallhome -- sh -c 'ls -l /home/diskfill 2>/dev/null || echo none')
      echo "  /home/diskfill after the run: $left"
      if [ "$mode" = fix817 ]; then [ "$left" = none ] || err "partial file left: $left"
      else [ "$left" != none ] || err "expected the partial file left behind"; fi
      kubectl -n demo exec deploy/smallhome -- rm -f /home/diskfill || true ;;
    fix818/used)
      [ "$v" = Pass ] || err "verdict $v, expected Pass"
      between "$used" 30720 33000 || err "used $used, expected about 30720 (30Mi)"
      between "$size" 18000 20480 || err "size $size, expected 51200 less the used size" ;;
    released/used)
      [ "$size" = 52429 ] || err "size $size, expected 52429: nothing subtracted"
      [ "${used:-0}" = 0 ] || err "used $used, expected du's 0" ;;
    *) err "no expectation for this case" ;;
  esac
done
exit $fail
