-- Trigger LazyVim's nvim-treesitter setup and wait for every configured parser
-- and query directory to finish installing. We only inspect the filesystem here:
-- calling vim.treesitter.language.add while nvim-treesitter is still copying a
-- parser .so can load a partially written shared object and crash Neovim.

vim.cmd("doautocmd User VeryLazy")

local loaded = vim.wait(30000, function()
  return package.loaded["nvim-treesitter.config"] ~= nil and type(LazyVim) == "table"
end, 100)
if not loaded then
  io.stderr:write("PREWARM_FAIL: nvim-treesitter did not load\n")
  vim.cmd("cquit 1")
end

local opts = LazyVim.opts("nvim-treesitter")
local langs = require("nvim-treesitter.config").norm_languages(
  opts.ensure_installed or {},
  { unsupported = true }
)
local site = vim.fs.joinpath(vim.fn.stdpath("data"), "site")
local parsers = require("nvim-treesitter.parsers")
local missing = {}

-- Query-only entries (html_tags, ecma, jsx, ...) have no install_info and no
-- parser shared object to copy; only parser-bearing languages can race with
-- vim.treesitter.language.add.
local wait_langs = {}
for _, lang in ipairs(langs) do
  if parsers[lang] and parsers[lang].install_info ~= nil then
    table.insert(wait_langs, lang)
  end
end

local function ready()
  missing = {}
  for _, lang in ipairs(wait_langs) do
    local parser = vim.uv.fs_stat(vim.fs.joinpath(site, "parser", lang .. ".so"))
    local queries = vim.uv.fs_stat(vim.fs.joinpath(site, "queries", lang))
    if not parser or parser.size == 0 or not queries then
      table.insert(missing, lang)
    end
  end
  return #missing == 0
end

if not vim.wait(240000, ready, 250) then
  io.stderr:write("PREWARM_FAIL: missing parsers/queries: " .. table.concat(missing, ", ") .. "\n")
  vim.cmd("cquit 1")
end
-- Let the last task finish writing its revision file / cleaning temp dirs.
vim.wait(500, function()
  return false
end, 500)
print(("prewarmed %d treesitter parsers"):format(#wait_langs))
