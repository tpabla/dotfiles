#!/bin/sh
# Lists running Neovim instances, one per line: socket <TAB> cwd <TAB> note.
# The note is "same-tab" for a Neovim in this session's herdr-app tab.

mates=""
if [ -n "$HC_TERMINAL_ID" ] && command -v herdr-app >/dev/null 2>&1; then
  mates=$(herdr-app ls 2>/dev/null | python3 -c '
import json, os, sys
me = os.environ["HC_TERMINAL_ID"]
def tabs(o):
    if isinstance(o, dict):
        if isinstance(o.get("terminals"), list) and "id" in o:
            yield o
        for v in o.values():
            yield from tabs(v)
    elif isinstance(o, list):
        for v in o:
            yield from tabs(v)
for tab in tabs(json.load(sys.stdin)):
    ids = [t.get("terminal", "") for t in tab["terminals"]]
    if me in ids:
        print(" ".join(i for i in ids if i != me))
' 2>/dev/null)
fi

seen=""
for s in "$HOME"/.local/state/nvim/herdr-*.sock \
         "${TMPDIR:-/tmp}"/nvim."$USER"/*/nvim.*.0 \
         "${XDG_RUNTIME_DIR:-/nonexistent}"/nvim.*.0; do
  [ -S "$s" ] || continue
  # a Neovim stuck at a prompt never answers: give each one five seconds
  info=$(perl -e 'alarm 5; exec @ARGV' nvim --server "$s" --remote-expr 'getpid() . "|" . getcwd()' 2>/dev/null) || continue
  [ -n "$info" ] || continue
  pid=${info%%|*}
  case " $seen " in *" $pid "*) continue ;; esac
  seen="$seen $pid"
  note=""
  id=$(basename "$s" .sock)
  id=${id#herdr-}
  case " $mates " in *" $id "*) note="same-tab" ;; esac
  printf '%s\t%s\t%s\n' "$s" "${info#*|}" "$note"
done
