-- Jupyter notebooks as plain text: jupytext.nvim shows .ipynb buffers as markdown,
-- molten runs code cells against a kernel, image.nvim draws image outputs
-- (kitty graphics protocol — Rex/libghostty speaks it).

-- jupytext.nvim: opening a .ipynb swaps the buffer content to markdown. The
-- filename stays .ipynb; saving syncs both files, then fires BufWritePost *.ipynb.
require("jupytext").setup({
  custom_language_formatting = {
    python = { extension = "md", style = "markdown", force_ft = "markdown" },
  },
})

-- molten reads these globals when a kernel is initialized (molten's Notebook-Setup guide)
vim.g.molten_image_provider = "image.nvim"
vim.g.molten_auto_open_output = false -- virt text stays visible; <leader>os reopens the float
-- images live in the float only: images drawn into virt text overlap the code below
-- them (molten #346/#197, still open — the float renders them correctly)
vim.g.molten_image_location = "float"
-- pad the buffer while the float is open: it pushes code down instead of covering it
vim.g.molten_output_virt_lines = true
vim.g.molten_virt_text_output = true -- text output as virtual text below the cell
vim.g.molten_virt_lines_off_by_1 = true -- float covers only the ``` fence line, not code
vim.g.molten_wrap_output = true
vim.g.molten_output_show_more = true -- footer counts hidden lines
vim.g.molten_tick_rate = 200 -- snappier kernel polling (default 500)

-- image.nvim: kitty backend (default); magick_cli shells out to Homebrew imagemagick
require("image").setup({ processor = "magick_cli" })

-- molten is a Python remote plugin: vim.pack has no build hooks, so regenerate
-- its manifest whenever the plugin is installed or updated. Takes effect on restart.
vim.api.nvim_create_autocmd("PackChanged", {
  group = vim.api.nvim_create_augroup("benben_molten_rplugin", { clear = true }),
  callback = function(args)
    local data = args.data
    local path = data and data.path or ""
    local kind = data and data.kind or ""
    if path:match("molten%-nvim") and (kind == "install" or kind == "update") then
      vim.schedule(function()
        pcall(vim.cmd.UpdateRemotePlugins)
      end)
    end
  end,
})

-- First-run guard: the autocmd above misses the very first install (it registers
-- after add()), and a fresh manifest only loads on the next start anyway
vim.schedule(function()
  if vim.fn.exists(":MoltenInfo") == 0 then
    vim.notify("molten not loaded — run :UpdateRemotePlugins, then restart nvim (ZR)", vim.log.levels.WARN)
  end
end)

-- Kernel/output sync with the underlying .ipynb (molten's Notebook-Setup pattern):
-- init a kernel + import existing outputs when a notebook buffer opens...
local imb = function(e) -- init molten buffer
  vim.schedule(function()
    local ok, kernels = pcall(vim.fn.MoltenAvailableKernels)
    if not ok then
      return -- remote plugin not loaded yet
    end
    local try_kernel_name = function()
      local metadata = vim.json.decode(io.open(e.file, "r"):read("a"))["metadata"]
      return metadata.kernelspec.name
    end
    local ok_name, kernel_name = pcall(try_kernel_name)
    if not ok_name or not vim.tbl_contains(kernels, kernel_name) then
      -- fall back to a kernel named after the active venv, else molten prompts
      kernel_name = nil
      local venv = os.getenv("VIRTUAL_ENV") or os.getenv("CONDA_PREFIX")
      if venv ~= nil then
        kernel_name = venv:match("/([^/]+)$")
      end
    end
    if kernel_name ~= nil and vim.tbl_contains(kernels, kernel_name) then
      pcall(vim.cmd, ("MoltenInit %s"):format(kernel_name))
    end
    pcall(vim.cmd, "MoltenImportOutput")
  end)
end

local notebook_group = vim.api.nvim_create_augroup("benben_molten_sync", { clear = true })

vim.api.nvim_create_autocmd("BufAdd", {
  group = notebook_group,
  pattern = { "*.ipynb" },
  callback = imb,
})

-- also catch `nvim ./file.ipynb` from the shell, where BufAdd doesn't fire
vim.api.nvim_create_autocmd("BufEnter", {
  group = notebook_group,
  pattern = { "*.ipynb" },
  callback = function(e)
    if vim.api.nvim_get_vvar("vim_did_enter") ~= 1 then
      imb(e)
    end
  end,
})

-- ...and export molten's outputs back into the .ipynb on save
vim.api.nvim_create_autocmd("BufWritePost", {
  group = notebook_group,
  pattern = { "*.ipynb" },
  callback = function()
    local ok, initialized = pcall(require("molten.status").initialized)
    if ok and initialized == "Molten" then
      pcall(vim.cmd, "MoltenExportOutput!")
    end
  end,
})

-- molten output per filetype: sticky virt text in notebooks/markdown, a float
-- that disappears with the cursor in plain python files
local set_virt_output = function(on)
  local ok, initialized = pcall(require("molten.status").initialized)
  if ok and initialized == "Molten" then
    vim.fn.MoltenUpdateOption("virt_lines_off_by_1", on)
    vim.fn.MoltenUpdateOption("virt_text_output", on)
  else
    vim.g.molten_virt_lines_off_by_1 = on
    vim.g.molten_virt_text_output = on
  end
end

vim.api.nvim_create_autocmd("BufEnter", {
  group = notebook_group,
  pattern = { "*.py" },
  callback = function()
    set_virt_output(false)
  end,
})

vim.api.nvim_create_autocmd("BufEnter", {
  group = notebook_group,
  pattern = { "*.ipynb", "*.md", "*.qmd" },
  callback = function()
    set_virt_output(true)
  end,
})

-- :NewNotebook path/name — jupytext needs a valid notebook file to convert, so
-- bootstrap one from a minimal template (kernelspec matches the registered
-- "neovim" kernel from ~/.virtualenvs/neovim)
local default_notebook = [[
 {
  "cells": [
   {
    "cell_type": "markdown",
    "metadata": {},
    "source": [""]
   }
  ],
  "metadata": {
   "kernelspec": {
    "display_name": "Python (neovim)",
    "language": "python",
    "name": "neovim"
   },
   "language_info": {
    "codemirror_mode": { "name": "ipython" },
    "file_extension": ".py",
    "mimetype": "text/x-python",
    "name": "python",
    "nbconvert_exporter": "python",
    "pygments_lexer": "ipython3"
   }
  },
  "nbformat": 4,
  "nbformat_minor": 5
}
]]

local function new_notebook(filename)
  local path = filename:match("%.ipynb$") and filename or filename .. ".ipynb"
  local file = io.open(path, "w")
  if file then
    file:write(default_notebook)
    file:close()
    vim.cmd("edit " .. path)
  else
    vim.notify("could not write " .. path, vim.log.levels.ERROR)
  end
end

vim.api.nvim_create_user_command("NewNotebook", function(opts)
  new_notebook(opts.args)
end, { nargs = 1, complete = "file", desc = "Create an empty notebook and open it" })
