-- Tour player. Shows one slide of a markdown deck in a locked, read-only
-- drawer under the code it describes, in a tab of its own.
--
--   dofile(".../tour.lua").show(deck, n)   show slide n, returns a status line
--   dofile(".../tour.lua").status()        where the reader is now
--   dofile(".../tour.lua").close()         close the tour tab

local M = {}
local ns = vim.api.nvim_create_namespace("tour")
local script = debug.getinfo(1, "S").source:sub(2)

-- survives each dofile: { tab, deck, n, total }
_G.__tour_state = _G.__tour_state or {}
local state = _G.__tour_state

local function trim(lines)
  while lines[1] and lines[1]:match("^%s*$") do table.remove(lines, 1) end
  while lines[#lines] and lines[#lines]:match("^%s*$") do lines[#lines] = nil end
  return lines
end

-- Slides are separated by a line of three or more dashes outside code fences.
local function parse(deck)
  local slides, cur, fenced = {}, {}, false
  for line in io.lines(deck) do
    if line:match("^%s*```") then fenced = not fenced end
    if not fenced and line:match("^%-%-%-+%s*$") then
      slides[#slides + 1] = cur
      cur = {}
    else
      cur[#cur + 1] = line
    end
  end
  slides[#slides + 1] = cur
  local out = {}
  for _, s in ipairs(slides) do
    if #trim(s) > 0 then out[#out + 1] = s end
  end
  return out
end

-- "**Showing:** `path` lines 9-10, 14" -> absolute path, { {9, 10}, {14, 14} }
local function target(slide, deck)
  for _, line in ipairs(slide) do
    local path, rest = line:match("^%**Showing:%**%s*`([^`]+)`(.*)$")
    if path then
      local ranges = {}
      for a, b in rest:gmatch("(%d+)%s*%-?%s*(%d*)") do
        ranges[#ranges + 1] = { tonumber(a), tonumber(b) or tonumber(a) }
      end
      path = vim.fn.expand(path)
      if not path:match("^/") then
        local dir = vim.fn.fnamemodify(deck, ":h")
        if vim.fn.fnamemodify(dir, ":t") == ".tour" then dir = vim.fn.fnamemodify(dir, ":h") end
        path = dir .. "/" .. path
      end
      return path, ranges
    end
  end
end

local function heading(slide, n)
  for _, line in ipairs(slide) do
    local h = line:match("^#+%s+(.*)$")
    if h then return h end
  end
  return "slide " .. n
end

local function is_drawer(win)
  return vim.b[vim.api.nvim_win_get_buf(win)].tour_slide == true
end

-- The tour tab's code window and drawer window (either may be nil).
local function windows()
  local code, drawer
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(state.tab)) do
    if vim.api.nvim_win_get_config(w).relative == "" then
      if is_drawer(w) then drawer = drawer or w else code = code or w end
    end
  end
  return code, drawer
end

local function show_code(win, path, ranges)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) then vim.api.nvim_buf_clear_namespace(b, ns, 0, -1) end
  end
  if not path then return "no code" end
  if vim.fn.filereadable(path) == 0 then return "missing " .. path end
  vim.api.nvim_set_current_win(win)
  vim.cmd("hide edit " .. vim.fn.fnameescape(path))
  local buf, last = vim.api.nvim_get_current_buf(), vim.api.nvim_buf_line_count(0)
  for _, r in ipairs(ranges) do
    for l = math.min(r[1], last), math.min(r[2], last) do
      vim.api.nvim_buf_set_extmark(buf, ns, l - 1, 0, { line_hl_group = "TourLine" })
    end
  end
  vim.api.nvim_win_set_cursor(win, { ranges[1] and math.min(ranges[1][1], last) or 1, 0 })
  vim.cmd("normal! zz")
  return vim.fn.fnamemodify(path, ":~:.")
end

local function show_slide(drawer, slide, title, height)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.b[buf].tour_slide = true
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, slide)
  if drawer then
    vim.api.nvim_set_current_win(drawer)
    vim.wo.winfixbuf = false
  else
    vim.cmd("botright " .. height .. "split")
    drawer = vim.api.nvim_get_current_win()
  end
  vim.api.nvim_win_set_buf(drawer, buf)
  pcall(vim.api.nvim_buf_set_name, buf, "tour: " .. title)
  -- after the buffer is in a window, so render-markdown and snacks attach
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  vim.bo[buf].readonly = true
  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.wo.winfixheight = true
  vim.wo.winfixbuf = true
  vim.api.nvim_win_set_cursor(drawer, { 1, 0 })
  vim.api.nvim_create_autocmd("InsertEnter", {
    buffer = buf,
    callback = function() vim.cmd("stopinsert") end,
  })
  local function map(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, desc = desc })
  end
  map("q", "<cmd>close<cr>", "Close slide")
  map("n", function() dofile(script).step(1) end, "Next slide")
  map("p", function() dofile(script).step(-1) end, "Previous slide")
  return drawer
end

local function commands()
  local function cmd(name, fn, opts)
    vim.api.nvim_create_user_command(name, fn, vim.tbl_extend("force", { force = true }, opts or {}))
  end
  local function next() dofile(script).step(1) end
  local function prev() dofile(script).step(-1) end
  -- :tnext and :tprev are Vim's own tag commands, so these are capitalised
  cmd("Tnext", next)
  cmd("Tprev", prev)
  cmd("TourShow", function(o) dofile(script).show(state.deck, tonumber(o.args)) end, { nargs = 1 })
  cmd("TourClose", function() dofile(script).close() end)
  vim.keymap.set("n", "<leader>tn", next, { desc = "Tour: next slide" })
  vim.keymap.set("n", "<leader>tp", prev, { desc = "Tour: previous slide" })
end

local function uncommands()
  for _, name in ipairs({ "Tnext", "Tprev", "TourShow", "TourClose" }) do
    pcall(vim.api.nvim_del_user_command, name)
  end
  pcall(vim.keymap.del, "n", "<leader>tn")
  pcall(vim.keymap.del, "n", "<leader>tp")
end

function M.show(deck, n, opts)
  opts = opts or {}
  deck = vim.fn.fnamemodify(vim.fn.expand(deck), ":p")
  local slides = parse(deck)
  if #slides == 0 then error("no slides in " .. deck) end
  -- n may be a number or part of a slide's heading
  if type(n) == "string" and not tonumber(n) then
    local want, found = n:lower(), nil
    for i, s in ipairs(slides) do
      if heading(s, i):lower():find(want, 1, true) then found = found or i end
    end
    if not found then error("no slide titled " .. n) end
    n = found
  end
  n = math.max(1, math.min(tonumber(n) or 1, #slides))
  local slide = trim(slides[n])
  local title = heading(slide, n)

  if state.tab and vim.api.nvim_tabpage_is_valid(state.tab) then
    vim.api.nvim_set_current_tabpage(state.tab)
  else
    vim.cmd("tabnew")
    vim.bo.bufhidden = "wipe"
    state.tab = vim.api.nvim_get_current_tabpage()
  end
  local from_drawer = is_drawer(vim.api.nvim_get_current_win())
  local code, drawer = windows()
  if not code then
    vim.cmd("topleft new")
    code = vim.api.nvim_get_current_win()
  end

  vim.api.nvim_set_hl(0, "TourLine", { bg = "#4a2f5c", default = true })
  local path, ranges = target(slide, deck)
  local shown = show_code(code, path, ranges or {})
  drawer = show_slide(drawer, slide, title, opts.height or 18)
  vim.wo[drawer].winbar = (" %d/%d  %s"):format(n, #slides, (title:gsub("%%", "%%%%")))
  vim.api.nvim_set_current_win(from_drawer and drawer or code)

  state.deck, state.n, state.total = deck, n, #slides
  commands()
  return ("slide %d/%d: %s | %s"):format(n, #slides, title, shown)
end

function M.step(delta)
  if not state.deck then return "no tour" end
  local to = (state.n or 1) + delta
  if to < 1 or to > (state.total or 1) then
    vim.notify(("Tour: no %s slide (%d/%d)"):format(delta > 0 and "next" or "previous", state.n, state.total))
    return "at the end"
  end
  return M.show(state.deck, to)
end

function M.status()
  if not (state.tab and vim.api.nvim_tabpage_is_valid(state.tab)) then return "closed" end
  local _, drawer = windows()
  return ("slide %d/%d of %s%s"):format(state.n, state.total, state.deck, drawer and "" or " (drawer closed)")
end

function M.close()
  if state.tab and vim.api.nvim_tabpage_is_valid(state.tab) then
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) then vim.api.nvim_buf_clear_namespace(b, ns, 0, -1) end
    end
    if #vim.api.nvim_list_tabpages() > 1 then
      vim.cmd("tabclose " .. vim.api.nvim_tabpage_get_number(state.tab))
    else
      local _, drawer = windows()
      if drawer then vim.api.nvim_win_close(drawer, true) end
    end
  end
  state.tab = nil
  uncommands()
  return "closed"
end

return M
