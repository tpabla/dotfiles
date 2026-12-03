import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { spawn, execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { SOCKET_SCRIPT } from "../mods/vim-nav/nav.js";

// Real nvim + nvim/lua/herdr_app_nav.lua, driven through the mod's own shell command.
const NVIM_LUA = resolve(import.meta.dirname, "../../nvim");
const hasNvim = (() => {
  try {
    execFileSync("nvim", ["--version"]);
    return true;
  } catch {
    return false;
  }
})();

let home;
const children = [];
const env = () => ({ ...process.env, HOME: home });
const socket = (id) => join(home, ".local/state/nvim", `herdr-${id}.sock`);

async function waitFor(check, ms = 5000) {
  const end = Date.now() + ms;
  while (!check()) {
    if (Date.now() > end) throw new Error("timed out waiting");
    await new Promise((r) => setTimeout(r, 20));
  }
}

async function startNvim(id, ...cmds) {
  const args = ["--headless", "-u", "NONE", "--cmd", `set rtp^=${NVIM_LUA}`,
    "-c", `lua require('herdr_app_nav').setup('${id}')`, ...cmds.flatMap((c) => ["-c", c])];
  const child = spawn("nvim", args, { env: env(), stdio: "ignore" });
  children.push(child);
  await waitFor(() => existsSync(socket(id)));
  return child;
}

const ask = (id, wincmd) =>
  execFileSync("sh", ["-c", SOCKET_SCRIPT, "sh", id, wincmd], { env: env(), encoding: "utf8" }).trim();
const expr = (id, e) =>
  execFileSync("nvim", ["--server", socket(id), "--remote-expr", e], { env: env(), encoding: "utf8" }).trim();

before(() => {
  home = mkdtempSync(join(tmpdir(), "vn-"));
});
after(() => {
  for (const c of children) c.kill("SIGKILL");
  rmSync(home, { recursive: true, force: true });
});

test("moves between nvim windows, then reports the edge", { skip: !hasNvim }, async () => {
  await startNvim("t1", "vsplit");
  assert.equal(ask("t1", "l"), "1");
  assert.equal(ask("t1", "l"), "0");
  assert.equal(ask("t1", "h"), "1");
  assert.equal(ask("t1", "j"), "0");
});

test("outside normal mode it asks for the key to be typed", { skip: !hasNvim }, async () => {
  await startNvim("t2", "vsplit");
  expr("t2", 'nvim_input("i")');
  await waitFor(() => expr("t2", "mode()") === "i");
  assert.equal(ask("t2", "h"), "-1");
});

test("a killed nvim's leftover socket is reused", { skip: !hasNvim }, async () => {
  const dead = await startNvim("t3");
  dead.kill("SIGKILL");
  await new Promise((r) => dead.once("exit", r));
  assert.ok(existsSync(socket("t3")), "socket file left behind");
  await startNvim("t3", "vsplit");
  await waitFor(() => {
    try {
      return ask("t3", "l") === "1";
    } catch {
      return false;
    }
  });
});

test("a second nvim in the same terminal leaves the first one's socket alone", { skip: !hasNvim }, async () => {
  const first = await startNvim("t4");
  const firstPid = expr("t4", "getpid()");
  const second = spawn("nvim", ["--headless", "-u", "NONE", "--cmd", `set rtp^=${NVIM_LUA}`,
    "-c", `lua vim.g.listened = require('herdr_app_nav').setup('t4')`, "--listen", join(home, "second.sock")],
    { env: env(), stdio: "ignore" });
  children.push(second);
  await waitFor(() => existsSync(join(home, "second.sock")));
  const listened = execFileSync("nvim", ["--server", join(home, "second.sock"), "--remote-expr", "g:listened"],
    { env: env(), encoding: "utf8" }).trim();
  assert.equal(listened, "false");
  assert.equal(expr("t4", "getpid()"), firstPid);
  assert.ok(first.exitCode === null);
});
