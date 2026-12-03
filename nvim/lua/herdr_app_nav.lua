-- Window navigation for herdr-app. Its vim-nav mod calls HerdrNav over a socket
-- named after the terminal, on whichever machine nvim runs, and moves the pane
-- itself at an edge, so it works when the viewing app is on another machine.
local M = {}

function M.socket_path(id)
  return vim.fn.expand("~/.local/state/nvim/herdr-" .. id .. ".sock")
end

-- 1: moved to another window, 0: already at that edge, -1: not in normal mode,
-- so the mod types the key instead (ctrl-h stays backspace in insert mode).
function M.navigate(wincmd)
  if vim.api.nvim_get_mode().mode ~= "n" then return -1 end
  local win = vim.api.nvim_get_current_win()
  vim.cmd("wincmd " .. wincmd)
  return vim.api.nvim_get_current_win() ~= win and 1 or 0
end

-- A live nvim keeps its socket (an nvim nested in :terminal shares the id); a
-- killed one leaves the file behind, which is removed and reused.
function M.listen(path)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  if pcall(vim.fn.serverstart, path) then return true end
  local ok, chan = pcall(vim.fn.sockconnect, "pipe", path, { rpc = true })
  if ok and chan > 0 then
    vim.fn.chanclose(chan)
    return false
  end
  os.remove(path)
  return (pcall(vim.fn.serverstart, path))
end

function M.setup(id)
  _G.HerdrNav = M.navigate
  return M.listen(M.socket_path(id))
end

return M
