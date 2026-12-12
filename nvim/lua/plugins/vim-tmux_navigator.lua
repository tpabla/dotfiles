return {
    "christoomey/vim-tmux-navigator",
    cond = function()
        if vim.env.HERDR_PANE_ID ~= nil or vim.env.HC_TERMINAL_ID ~= nil then
            return false
        end
        -- in Rex without tmux, vim-rex-navigator owns the keys
        return vim.env.REX_BLOCK == nil or vim.env.TMUX ~= nil
    end,
}
