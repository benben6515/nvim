-- Colorschemes: everforest (default), catppuccin, sonokai, dracula — switch
-- via the colorscheme picker. Plus the local :colorscheme benben.

-- Theme-agnostic italics/styles (read when the colorscheme loads)
vim.g.everforest_enable_italic = true
vim.g.everforest_background = "soft"
vim.g.sonokai_enable_italic = true
vim.g.sonokai_style = "atlantis"
vim.g.sonokai_better_performance = 1

-- Transparent background: the terminal's blur shows through
require("transparent").setup({
  groups = {
    "Normal",
    "NormalNC",
    "Comment",
    "Constant",
    "Special",
    "Identifier",
    "Statement",
    "PreProc",
    "Type",
    "Underlined",
    "Todo",
    "String",
    "Function",
    "Conditional",
    "Repeat",
    "Operator",
    "Structure",
    "LineNr",
    "NonText",
    "SignColumn",
    "CursorLine",
    "CursorLineNr",
    "StatusLine",
    "StatusLineNC",
    "EndOfBuffer",
  },
  extra_groups = { "NormalFloat", "NvimTreeNormal" },
  exclude_groups = {},
})
require("transparent").clear_prefix("BufferLine")
require("transparent").clear_prefix("NeoTree")
require("transparent").clear_prefix("RenderMarkdown")

-- Local theme: neon cyberpunk I wrote — loads via :colorscheme benben
-- (colors/benben.lua shim); not loaded at startup since everforest is default
vim.cmd.colorscheme("everforest")

-- Brighten dim UI lines: dracula/catppuccin pick near-invisible greys on the
-- transparent near-black terminal bg
local overrides = {
  WinSeparator = { fg = "#7f849c" },
  VertSplit = { fg = "#7f849c" },
  LineNr = { fg = "#6c7086" },
  FoldColumn = { fg = "#6c7086" },
  EndOfBuffer = { fg = "#45475a" },
  -- SnacksPickerPathIgnored / GitStatusIgnored fall back to NonText;
  -- dracula-soft's #3B4048 is near-invisible (~1.4:1) on the dark bg
  NonText = { fg = "#6272a4" },
  SnacksPickerPathHidden = { fg = "#565f89" },
  SnacksPickerGitStatusIgnored = { fg = "#6272a4" },
}

local function apply_overrides()
  for group, opts in pairs(overrides) do
    vim.api.nvim_set_hl(0, group, opts)
  end
end

apply_overrides()

-- Re-apply after any :colorscheme switch back to these themes
vim.api.nvim_create_autocmd("ColorScheme", {
  pattern = { "catppuccin", "dracula-soft" },
  callback = apply_overrides,
})

-- EXPERIMENT (not committed): sweep every remaining bg the colorscheme sets
-- so all UI chrome (floats, pickers, statusline, bufferline) shows the
-- terminal's blur. Groups that lose their meaning without a bg are kept.
local keep_bg = {
  Cursor = true, CursorIM = true, lCursor = true,
  Visual = true, VisualNOS = true,
  Search = true, IncSearch = true, CurSearch = true, MatchParen = true,
  SnacksPickerSearch = true, SnacksPickerMatch = true,
  ColorColumn = true,
  FloatShadow = true, FloatShadowThrough = true, PmenuShadow = true, PmenuShadowThrough = true,
  SnippetTabstop = true, SnippetTabstopActive = true,
  YankyPut = true, YankyYanked = true,
}
local function keep_group(name)
  if keep_bg[name] then return true end
  -- diff/git line tints and markdown code blocks carry meaning, keep them
  if name:match("^Diff") or name:match("^Git") then return true end
  if name:match("^RenderMarkdown") then return true end
  -- nvim internals/debug only (but not nvim-tree, which is UI)
  if name:match("^RedrawDebug") then return true end
  if name:match("^Nvim") and not name:match("^NvimTree") then return true end
  return false
end
local function clear_all_bg()
  for _, name in ipairs(vim.fn.getcompletion("", "highlight")) do
    if not keep_group(name) then
      local ok, def = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
      if ok and def and def.bg then
        def.bg = nil
        vim.api.nvim_set_hl(0, name, def)
      end
    end
  end
end
-- Plugins re-set their highlights lazily (bufferline on UIEnter, blink on
-- first completion), so sweep once now and again once the UI is up.
clear_all_bg()
vim.api.nvim_create_autocmd({ "ColorScheme", "UIEnter" }, { pattern = "*", callback = clear_all_bg })
vim.defer_fn(clear_all_bg, 500)

-- Picker matches: colorschemes style them as fg-only text (everforest green
-- bold), so link them to Search for a bg. Re-applied on every :colorscheme.
local function picker_match_bg()
  vim.api.nvim_set_hl(0, "SnacksPickerMatch", { link = "Search" })
end
picker_match_bg()
vim.api.nvim_create_autocmd("ColorScheme", { callback = picker_match_bg })
