export const KEYS = { left: "ctrl+h", down: "ctrl+j", up: "ctrl+k", right: "ctrl+l" };
const WINCMD = { left: "h", down: "j", up: "k", right: "l" };
const VIM = /^g?\.?(view|l?n?vim?x?|fzf)(diff)?(-wrapped)?$/i;

// A blocked nvim (hit-enter prompt) never answers; give up and move the pane.
export const SOCKET_TIMEOUT_MS = 1000;

// nvim/lua/herdr_app_nav.lua listens here; $HOME is the home of the machine nvim runs on.
export const SOCKET_SCRIPT =
  'exec nvim --server "$HOME/.local/state/nvim/herdr-$1.sock" --remote-expr "v:lua.HerdrNav(\'$2\')"';

export const isVim = (program) => !!program && (VIM.test(program.key) || VIM.test(program.name));

// "studio/t5g" -> { machine: "studio", id: "t5g" }; local terminals have no machine.
export function splitAddress(address) {
  const slash = address.lastIndexOf("/");
  return slash < 0
    ? { machine: null, id: address }
    : { machine: address.slice(0, slash), id: address.slice(slash + 1) };
}

// HerdrNav answers 1 (moved within nvim), 0 (at an edge) or -1 (not in normal mode).
async function askNvim(address, dir, exec) {
  const { machine, id } = splitAddress(address);
  try {
    const r = await exec("sh", ["-c", SOCKET_SCRIPT, "sh", id, WINCMD[dir]], {
      on: machine,
      timeout: SOCKET_TIMEOUT_MS,
    });
    return r.code === 0 ? Number(r.stdout.trim()) : null;
  } catch {
    return null;
  }
}

// Ctrl-h/j/k/l: nvim moves between its own windows and hands off at an edge; vim and fzf
// get the key; anything else moves between panes. Returns what it did.
export async function navigate(dir, { focused, terminals, exec, run }) {
  const address = focused()?.terminal;
  const program = address && terminals().find((t) => t.address === address)?.program;
  const sendKey = async () => {
    await exec("hc", ["keys", address, KEYS[dir]]);
    return "key";
  };
  const movePane = () => {
    run("pane.go", { direction: dir });
    return "pane";
  };

  if (program?.key === "nvim") {
    const answer = await askNvim(address, dir, exec);
    if (answer === 1) return "nvim";
    if (answer === -1) return sendKey();
    return movePane();
  }
  if (isVim(program)) return sendKey();
  return movePane();
}
