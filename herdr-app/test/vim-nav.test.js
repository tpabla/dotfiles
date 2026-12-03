import { test } from "node:test";
import assert from "node:assert/strict";
import { navigate, splitAddress, SOCKET_TIMEOUT_MS } from "../mods/vim-nav/nav.js";

const NVIM = { key: "nvim", name: "Neovim" };
const VIM = { key: "vim", name: "Vim" };
const FZF = { key: "program", name: "fzf" };
const SHELL = { key: "shell", name: "fish" };

// Fake herdr API: `answer` is what the nvim socket call resolves to (or an Error to reject).
function herdr(opts = {}) {
  const { program = NVIM, answer = { code: 0, stdout: "1", stderr: "" } } = opts;
  const address = "address" in opts ? opts.address : "t1";
  const calls = { exec: [], run: [] };
  const deps = {
    focused: () => (address === undefined ? null : { terminal: address }),
    terminals: () => (address ? [{ address, program }] : []),
    exec: async (command, args, options) => {
      calls.exec.push({ command, args, options });
      if (command === "hc") return { code: 0, stdout: "", stderr: "" };
      if (answer instanceof Error) throw answer;
      return answer;
    },
    run: (name, args) => calls.run.push({ name, args }),
  };
  return { deps, calls };
}

const socketCalls = (calls) => calls.exec.filter((c) => c.command === "sh");
const keyCalls = (calls) => calls.exec.filter((c) => c.command === "hc").map((c) => c.args);

test("splitAddress: local and remote terminals", () => {
  assert.deepEqual(splitAddress("t5g"), { machine: null, id: "t5g" });
  assert.deepEqual(splitAddress("studio/t5g"), { machine: "studio", id: "t5g" });
});

test("nvim that moved: no pane move, no key", async () => {
  const { deps, calls } = herdr();
  assert.equal(await navigate("left", deps), "nvim");
  assert.deepEqual(calls.run, []);
  assert.deepEqual(keyCalls(calls), []);
});

test("local nvim is asked on this machine with its id and wincmd", async () => {
  const { deps, calls } = herdr({ address: "t61" });
  await navigate("down", deps);
  const [call] = socketCalls(calls);
  assert.deepEqual(call.args.slice(2), ["sh", "t61", "j"]);
  assert.deepEqual(call.options, { on: null, timeout: SOCKET_TIMEOUT_MS });
});

test("remote nvim is asked on its own machine with the bare id", async () => {
  const { deps, calls } = herdr({ address: "studio/t5g" });
  await navigate("right", deps);
  const [call] = socketCalls(calls);
  assert.deepEqual(call.args.slice(2), ["sh", "t5g", "l"]);
  assert.equal(call.options.on, "studio");
});

test("nvim at an edge moves the pane in this app", async () => {
  const { deps, calls } = herdr({ address: "studio/t5g", answer: { code: 0, stdout: "0", stderr: "" } });
  assert.equal(await navigate("up", deps), "pane");
  assert.deepEqual(calls.run, [{ name: "pane.go", args: { direction: "up" } }]);
});

test("nvim outside normal mode gets the key typed", async () => {
  const { deps, calls } = herdr({ address: "studio/t5g", answer: { code: 0, stdout: "-1", stderr: "" } });
  assert.equal(await navigate("left", deps), "key");
  assert.deepEqual(keyCalls(calls), [["keys", "studio/t5g", "ctrl+h"]]);
  assert.deepEqual(calls.run, []);
});

test("unreachable nvim socket falls back to moving the pane", async () => {
  for (const answer of [
    new Error("timed out"),
    { code: 2, stdout: "", stderr: "connection refused" },
    { code: 0, stdout: "", stderr: "" },
  ]) {
    const { deps, calls } = herdr({ answer });
    assert.equal(await navigate("right", deps), "pane");
    assert.deepEqual(calls.run, [{ name: "pane.go", args: { direction: "right" } }]);
    assert.deepEqual(keyCalls(calls), []);
  }
});

test("vim and fzf get the key without a socket call", async () => {
  for (const program of [VIM, FZF]) {
    const { deps, calls } = herdr({ address: "studio/t9", program });
    assert.equal(await navigate("down", deps), "key");
    assert.deepEqual(keyCalls(calls), [["keys", "studio/t9", "ctrl+j"]]);
    assert.deepEqual(socketCalls(calls), []);
  }
});

test("a shell, or no focused terminal, moves the pane", async () => {
  for (const setup of [{ program: SHELL }, { address: undefined }, { address: null }]) {
    const { deps, calls } = herdr(setup);
    assert.equal(await navigate("left", deps), "pane");
    assert.deepEqual(calls.run, [{ name: "pane.go", args: { direction: "left" } }]);
    assert.deepEqual(calls.exec, []);
  }
});
