-- Insert <!-- AGENT:  --> review comments in markdown and leave the cursor inside.
local M = {}

local OPEN = "<!-- AGENT: "
local TEXT = OPEN .. " -->"

local function insert_inline(row, col)
  vim.api.nvim_buf_set_text(0, row - 1, col, row - 1, col, { TEXT })
  vim.api.nvim_win_set_cursor(0, { row, col + #OPEN })
  vim.cmd("startinsert")
end

local function insert_below(row)
  local indent = vim.api.nvim_get_current_line():match("^%s*")
  vim.api.nvim_buf_set_lines(0, row, row, false, { indent .. TEXT })
  vim.api.nvim_win_set_cursor(0, { row + 1, #indent + #OPEN })
  vim.cmd("startinsert")
end

-- A line under a table row would split the table, so comment inside the cell instead.
function M.at_cursor()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  if line:match("^%s*|") then
    insert_inline(row, math.min(col + 1, #line))
  else
    insert_below(row)
  end
end

function M.after_selection()
  local row, col = unpack(vim.api.nvim_buf_get_mark(0, ">"))
  local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
  insert_inline(row, math.min(col + 1, #line))
end

-- todo-ai paints "AGENT: ..." pink with a window match, which hides the keyword on
-- todo-comments' pink background. A higher-priority match keeps the keyword readable.
local function highlight_keyword()
  vim.api.nvim_set_hl(0, "AgentKeyword", { fg = "#000000", bg = "#ff79c6", bold = true })
  for _, m in ipairs(vim.fn.getmatches()) do
    if m.group == "AgentKeyword" then return end
  end
  vim.fn.matchadd("AgentKeyword", [[\C\<AGENT:]], 20)
end

function M.setup()
  vim.api.nvim_create_autocmd({ "VimEnter", "WinEnter", "BufWinEnter", "ColorScheme" }, {
    callback = highlight_keyword,
  })
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "markdown",
    callback = function(ev)
      vim.keymap.set("n", "<leader>ac", M.at_cursor, { buffer = ev.buf, desc = "Agent comment" })
      vim.keymap.set("x", "<leader>ac", "<Esc><Cmd>lua require('agent_comment').after_selection()<CR>",
        { buffer = ev.buf, desc = "Agent comment after selection" })
      vim.keymap.set("n", "]a", function() vim.fn.search("<!-- AGENT:", "w") end, { buffer = ev.buf, desc = "Next agent comment" })
      vim.keymap.set("n", "[a", function() vim.fn.search("<!-- AGENT:", "bw") end, { buffer = ev.buf, desc = "Previous agent comment" })
    end,
  })
end

return M
