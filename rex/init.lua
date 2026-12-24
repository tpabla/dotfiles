-- tmux (prefix ctrl+b)
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })
rex.bind("ctrl+b>c", "client.tab.new")
rex.bind("ctrl+b>s", "session.switch")
rex.bind("ctrl+b>shift+4", "session.rename")
rex.bind("ctrl+b>w", "pane.go_to")
rex.bind("ctrl+b>n", "client.tab.next")
rex.bind("ctrl+b>p", "client.tab.previous")
rex.bind("ctrl+b>z", "pane.zoom")
rex.bind("ctrl+b>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+b>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+b>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+b>l", "pane.focus", { direction = "right" })
rex.bind("ctrl+b>shift+h", "pane.move", { direction = "left" })
rex.bind("ctrl+b>shift+j", "pane.move", { direction = "down" })
rex.bind("ctrl+b>shift+k", "pane.move", { direction = "up" })
rex.bind("ctrl+b>shift+l", "pane.move", { direction = "right" })
rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })
rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })
rex.bind("ctrl+b>x", "pane.close")

-- vim-aware pane navigation (tmux.conf:71-74): vim keeps the key, otherwise focus moves
local vim_names = {
  vi = true, vim = true, nvim = true, view = true, gvim = true, lvim = true,
  vimx = true, vimdiff = true, nvimdiff = true, fzf = true,
}

local function runs_vim(block_id)
  local p = rex.block.call("com.superlogical.terminal", "process", { block_id = block_id })
  local name = p and p.foreground and p.foreground.name
  return name ~= nil and vim_names[name] == true
end

local function navigate(key, direction)
  rex.bind(key, function(ctx)
    if ctx.block_id and runs_vim(ctx.block_id) then return false end
    rex.session.focus_direction{ direction = direction }
    return true
  end)
end

navigate("ctrl+h", "left")
navigate("ctrl+j", "down")
navigate("ctrl+k", "up")
navigate("ctrl+l", "right")

-- vim-rex-navigator (installed by lazy.nvim) supplies only the actions nvim calls at its edge;
-- its own key bindings stay off because they unbind Rex's alt+cmd+arrow defaults
package.path = os.getenv("HOME")
  .. "/.local/share/nvim/lazy/vim-rex-navigator/rex/?.lua;"
  .. package.path

local has_navigator, navigator = pcall(require, "vim-rex-navigator")
if has_navigator then
  navigator.setup{ focus = false, move = false, resize = false, close = false }
end

-- iTerm2 global key map
rex.bind("shift+cmd+h", "pane.focus", { direction = "left" })
rex.bind("shift+cmd+j", "pane.focus", { direction = "down" })
rex.bind("shift+cmd+k", "pane.focus", { direction = "up" })
rex.bind("shift+cmd+l", "pane.focus", { direction = "right" })
rex.bind("cmd+right", "pane.focus_next")
rex.bind("cmd+left", "pane.focus_previous")
rex.bind("shift+cmd+right", "client.tab.move", { direction = "forward" })
rex.bind("shift+cmd+left", "client.tab.move", { direction = "backward" })

-- iTerm2 profile key map (hex codes of one key)
rex.bind("ctrl+2", "pane.send_key", { key = "ctrl+space" })
rex.bind("ctrl+3", "pane.send_key", { key = "esc" })
rex.bind("ctrl+4", "pane.send_key", { key = "ctrl+\\" })
rex.bind("ctrl+5", "pane.send_key", { key = "ctrl+]" })
rex.bind("ctrl+6", "pane.send_key", { key = "ctrl+shift+6" })
rex.bind("ctrl+7", "pane.send_key", { key = "ctrl+shift+-" })
rex.bind("ctrl+8", "pane.send_key", { key = "backspace" })
rex.bind("ctrl+-", "pane.send_key", { key = "ctrl+shift+-" })
