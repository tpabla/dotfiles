-- Rex only; its Rex half is loaded from ~/.config/rex/init.lua.
return {
  "pankrashin/vim-rex-navigator",
  main = "vim-rex-navigator",
  cond = function()
    return vim.env.REX_BLOCK ~= nil
      and vim.env.TMUX == nil
      and vim.env.HERDR_PANE_ID == nil
      and vim.env.HC_TERMINAL_ID == nil
  end,
  lazy = false,
  opts = { focus = false, move = false, resize = false, close = false },
  keys = {
    { "<C-h>", "<cmd>RexFocusLeft<cr>", desc = "Focus left (vim or Rex)" },
    { "<C-j>", "<cmd>RexFocusDown<cr>", desc = "Focus down (vim or Rex)" },
    { "<C-k>", "<cmd>RexFocusUp<cr>", desc = "Focus up (vim or Rex)" },
    { "<C-l>", "<cmd>RexFocusRight<cr>", desc = "Focus right (vim or Rex)" },
  },
}
