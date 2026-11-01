-- Running time-sum hints for markdown task lists.
--
-- When the cursor sits on a line ending with a time qualifier (`1h`, `3h 40m`,
-- `1h30m`, `1.5h`, `40m`), shows virtual text at the end of that line with the
-- sum of every qualifier from the start of the paragraph through it:
--
--   Create a temporary file - 1h
--   Write a test - 3h 30m          - 4h 30m   <- cursor here
--   Test the test - 1.5h
--
-- Normal mode only. Paragraphs are delimited by blank lines; lines without a
-- qualifier are skipped.

local M = {}

local ns = vim.api.nvim_create_namespace("md-time-sum")

local defaults = {
  filetypes = { "markdown" },
  prefix = " - ",
  hl = "MdTimeSumHint",
  enabled = true,
}

M.opts = vim.deepcopy(defaults)

-- Trailing time qualifiers, most specific first.
local shapes = {
  { pat = "(%d*%.?%d+)%s*[hH]%s*(%d*%.?%d+)%s*[mM]$", minutes = function(h, m) return h * 60 + m end },
  { pat = "(%d*%.?%d+)%s*[hH]$",                      minutes = function(h) return h * 60 end },
  { pat = "(%d*%.?%d+)%s*[mM]$",                      minutes = function(m) return m end },
}

--- Minutes encoded by the time qualifier at the end of `line`, or nil.
function M.parse_time(line)
  local s = line:gsub("%s+$", "")
  for _, shape in ipairs(shapes) do
    local from, _, a, b = s:find(shape.pat)
    -- a qualifier glued to a word (`v1.5h`) is not a qualifier
    if from and not (from > 1 and s:sub(from - 1, from - 1):match("%w")) then
      return math.floor(shape.minutes(tonumber(a), tonumber(b)) + 0.5)
    end
  end
  return nil
end

--- Sum of the qualifiers from the start of the paragraph containing `lnum`
--- (1-based) through `lnum` itself, or nil when that line carries none.
function M.running_total(bufnr, lnum)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, lnum, false)
  if not lines[lnum] or not M.parse_time(lines[lnum]) then
    return nil
  end

  local total = 0
  for i = lnum, 1, -1 do
    if lines[i]:match("^%s*$") then
      break
    end
    total = total + (M.parse_time(lines[i]) or 0)
  end
  return total
end

--- 360 -> "6h", 270 -> "4h 30m", 45 -> "45m"
function M.format(minutes)
  local h, m = math.floor(minutes / 60), minutes % 60
  if h == 0 then
    return string.format("%dm", m)
  elseif m == 0 then
    return string.format("%dh", h)
  end
  return string.format("%dh %dm", h, m)
end

local function clear(bufnr)
  if vim.api.nvim_buf_is_valid(bufnr) then
    vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  end
end

--- Redraw the hint for `bufnr` (default: the current buffer).
function M.refresh(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  clear(bufnr)

  -- the cursor only means something for the focused buffer, and the hint is
  -- normal-mode-only (this also hides it in visual/operator-pending)
  if not M.opts.enabled
    or vim.api.nvim_get_current_buf() ~= bufnr
    or vim.fn.mode():sub(1, 1) ~= "n" then
    return
  end

  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  local total = M.running_total(bufnr, lnum)
  if not total then
    return
  end

  vim.api.nvim_buf_set_extmark(bufnr, ns, lnum - 1, 0, {
    virt_text = { { M.opts.prefix .. M.format(total), M.opts.hl } },
    virt_text_pos = "eol",
    hl_mode = "combine",
  })
end

function M.setup(opts)
  M.opts = vim.tbl_extend("force", vim.deepcopy(defaults), opts or {})

  vim.api.nvim_set_hl(0, "MdTimeSumHint", { link = "Comment", default = true })

  local group = vim.api.nvim_create_augroup("MdTimeSum", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = M.opts.filetypes,
    callback = function(args)
      vim.api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "InsertLeave" }, {
        group = group,
        buffer = args.buf,
        callback = function() M.refresh(args.buf) end,
      })
      vim.api.nvim_create_autocmd("InsertEnter", {
        group = group,
        buffer = args.buf,
        callback = function() clear(args.buf) end,
      })
      M.refresh(args.buf)
    end,
  })

  vim.api.nvim_create_user_command("MdTimeSumToggle", function()
    M.opts.enabled = not M.opts.enabled
    M.refresh()
    vim.notify("md-time-sum: " .. (M.opts.enabled and "on" or "off"))
  end, { desc = "Toggle markdown running time-sum hints" })
end

return M
