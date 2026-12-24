-- Deep Neovim environment checks. Run with:
--   nvim --headless -c 'luafile tests/nvim/deep.lua' -c 'qa!'
-- Creates its own fixtures and exits non-zero when any check fails.

local failures = {}

local function pass(msg)
  print("PASS: " .. msg)
end

local function fail(msg, detail)
  local text = msg .. (detail and (": " .. detail) or "")
  table.insert(failures, text)
  print("FAIL: " .. text)
end

local function check(cond, msg, detail)
  if cond then
    pass(msg)
  else
    fail(msg, detail)
  end
end

local function eq(got, want, msg)
  if vim.deep_equal(got, want) then
    pass(msg)
  else
    fail(msg, ("got %s want %s"):format(vim.inspect(got), vim.inspect(want)))
  end
end

local function contains(haystack, needle, msg)
  local h = tostring(haystack)
  if h:find(needle, 1, true) then
    pass(msg)
  else
    fail(msg, ("missing %q in %s"):format(needle, h:sub(1, 240)))
  end
end

local function group(name, fn)
  print("== " .. name .. " ==")
  local ok, err = pcall(fn)
  if not ok then
    fail(name .. " crashed", tostring(err))
  end
end

local function safe_edit(path)
  local ok, err = pcall(vim.cmd, "silent edit! " .. vim.fn.fnameescape(path))
  if not ok then
    return false, err
  end
  return true
end

local function load_plugins(names)
  local lazycfg = require("lazy.core.config")
  local misses = {}
  for _, n in ipairs(names) do
    if lazycfg.plugins[n] == nil then
      table.insert(misses, n)
    end
  end
  check(#misses == 0, "lazy knows plugins", #misses > 0 and ("missing " .. table.concat(misses, ", ")) or nil)
  local ok, err = pcall(require("lazy").load, { plugins = names }, { wait = true })
  check(ok, "plugins load without error", ok and nil or tostring(err))
  vim.wait(100)
end

local function maparg(mode, lhs)
  local r = vim.fn.maparg(vim.keycode(lhs), mode, false, true)
  if type(r) == "table" and next(r) ~= nil then
    return r
  end
  return nil
end

local fx = "/tmp/nvim-deep-fx"
vim.fn.delete(fx, "rf")
vim.fn.mkdir(fx .. "/nixproj", "p")
vim.fn.mkdir(fx .. "/pyproj", "p")
vim.fn.writefile({ "{ inputs = {}; outputs = { self }: {}; }" }, fx .. "/nixproj/flake.nix")

vim.cmd("doautocmd User VeryLazy")

-- The first nvim launch may still be installing missing tree-sitter parsers
-- asynchronously; wait for the configured set before running parser checks.
local function parser_available(lang)
  local ok, res = pcall(vim.treesitter.language.add, lang)
  return ok and res ~= nil and res ~= false
end

local required_parsers = {
  "clingo", "cypher", "turtle", "tlaplus", "nim", "nim_format_string",
  "rust", "mermaid", "python", "lua", "yaml", "json", "typescript",
  "latex", "markdown", "bash", "regex",
}
local missing_parsers = {}
for _, lang in ipairs(required_parsers) do
  if not parser_available(lang) then
    table.insert(missing_parsers, lang)
  end
end
if #missing_parsers > 0 then
  vim.wait(120000, function()
    for _, lang in ipairs(required_parsers) do
      if not parser_available(lang) then
        return false
      end
    end
    return true
  end, 250)
end

group("options", function()
  eq(vim.g.colors_name, "tokyonight-moon", "default colorscheme")
  eq(vim.o.relativenumber, true, "relativenumber option")
  eq(vim.o.exrc, true, "exrc option")
  eq(vim.o.synmaxcol, 500, "synmaxcol option")
  eq(vim.o.showtabline, 0, "showtabline option")
  check(vim.tbl_contains(vim.opt.clipboard:get(), "unnamedplus"), "clipboard includes unnamedplus")
  eq(vim.g.lazyvim_python_lsp, "basedpyright", "LazyVim python LSP is basedpyright")
  eq(vim.g.lazyvim_inlay_hints, true, "inlay hints enabled")
  eq(vim.g.mapleader, " ", "leader key is space")
  eq(vim.fn.hlexists("@comment.documentation"), 1, "documentation highlight exists")
  contains(table.concat(vim.opt.diffopt:get(), ","), "context:3", "snacks-diff context setting")

  local ok, err = pcall(vim.cmd.colorscheme, "tokyonight-night")
  check(ok, "colorscheme tokyonight-night switches", not ok and tostring(err) or nil)
  if ok then
    eq(vim.g.colors_name, "tokyonight-night", "colorscheme name updates")
  end
  pcall(vim.cmd.colorscheme, "tokyonight-moon")

  local colors = vim.fn.getcompletion("", "color")
  check(#colors >= 20, "many colorschemes registered", "count=" .. #colors)
end)

group("plugins", function()
  local lazycfg = require("lazy.core.config")
  local plugins = lazycfg.plugins
  local count = vim.tbl_count(plugins)
  check(count >= 60, "plugin spec count", "count=" .. count)

  local expected = {
    "LazyVim",
    "lazy.nvim",
    "nvim-lspconfig",
    "nvim-treesitter",
    "blink.cmp",
    "snacks.nvim",
    "obsidian.nvim",
    "sqmeow.nvim",
    "nvim-dap",
    "nvim-dap-python",
    "nvim-dap-view",
    "conform.nvim",
    "csvview.nvim",
    "clingo.nvim",
    "render-markdown.nvim",
    "noice.nvim",
    "which-key.nvim",
    "telescope.nvim",
    "fzf-lua",
    "gitsigns.nvim",
    "venv-selector.nvim",
    "bookmarks.nvim",
    "iron.nvim",
    "diffview.nvim",
    "grug-far.nvim",
    "rustowl",
    "lean.nvim",
    "nvim-lint",
    "todo-comments.nvim",
    "trouble.nvim",
  }
  local missing_specs = {}
  for _, name in ipairs(expected) do
    if plugins[name] == nil then
      table.insert(missing_specs, name)
    end
  end
  check(#missing_specs == 0, "expected plugins are configured", #missing_specs > 0 and table.concat(missing_specs, ", ") or nil)

  for _, disabled in ipairs({ "mason.nvim", "mason-lspconfig.nvim", "bufferline.nvim", "markview.nvim", "vimtex", "nvim-dap-ui", "nvim-dap-virtual-text" }) do
    local p = plugins[disabled]
    if p then
      check(p.enabled == false or p._.disabled == true, "plugin disabled: " .. disabled)
    end
  end

  local missing_dirs, mismatches = {}, {}
  local lock_path = vim.fn.stdpath("config") .. "/lazy-lock.json"
  local ok_lock, lock = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(lock_path), "\n"))
  end)
  check(ok_lock and type(lock) == "table", "lazy-lock.json parses")
  for name, p in pairs(plugins) do
    if p.enabled ~= false and p.dir then
      if vim.uv.fs_stat(p.dir) == nil then
        table.insert(missing_dirs, name)
      elseif ok_lock and lock[name] and lock[name].commit then
        local head = vim.fn.systemlist({ "git", "-C", p.dir, "rev-parse", "HEAD" })
        if vim.v.shell_error ~= 0 or vim.trim(head[1] or "") ~= lock[name].commit then
          table.insert(mismatches, name .. "=" .. vim.trim(head[1] or "?") .. "!=" .. lock[name].commit:sub(1, 8))
        end
      end
    end
  end
  check(#missing_dirs == 0, "all enabled plugin directories are installed", #missing_dirs > 0 and table.concat(missing_dirs, ", ") or nil)
  check(#mismatches == 0, "installed plugins match lazy-lock.json commits", #mismatches > 0 and table.concat(mismatches, ", ") or nil)
end)

group("commands and modules", function()
  load_plugins({
    "sqmeow.nvim",
    "render-markdown.nvim",
    "venv-selector.nvim",
    "conform.nvim",
    "diffview.nvim",
    "grug-far.nvim",
    "neo-tree.nvim",
    "which-key.nvim",
    "nvim-lspconfig",
    "nvim-dap",
    "nvim-dap-python",
    "nvim-dap-view",
    "blink.cmp",
    "iron.nvim",
    "bookmarks.nvim",
    "telescope.nvim",
    "fzf-lua",
    "gitsigns.nvim",
    "snacks.nvim",
    "noice.nvim",
    "csvview.nvim",
    "clingo.nvim",
    "lualine.nvim",
    "nvim-treesitter",
    "nvim-web-devicons",
    "todo-comments.nvim",
    "trouble.nvim",
    "lazydev.nvim",
  })

  local modules = {
    "lazy",
    "snacks",
    "noice",
    "lualine",
    "which-key",
    "telescope",
    "conform",
    "dap",
    "dap-python",
    "sqmeow",
    "render-markdown",
    "venv-selector",
    "grug-far",
    "neo-tree",
    "diffview",
    "iron.core",
    "csvview",
    "clingo_lsp",
    "nvim-treesitter",
    "nvim-ai-complete",
    "utils.binary",
    "config.snippet_picker",
    "blink.cmp",
    "gitsigns",
  }
  local bad_modules = {}
  for _, m in ipairs(modules) do
    local ok = pcall(require, m)
    if not ok then
      table.insert(bad_modules, m)
    end
  end
  check(#bad_modules == 0, "plugin Lua modules require cleanly", #bad_modules > 0 and table.concat(bad_modules, ", ") or nil)

  local cmds = {
    "Lazy",
    "Sqmeow",
    "Daily",
    "CsvViewEnable",
    "CsvViewToggle",
    "RenderMarkdown",
    "DiffviewOpen",
    "DiffviewFileHistory",
    "Trouble",
    "TodoTrouble",
    "GrugFar",
    "Neotree",
    "BookmarksMark",
    "BookmarksGoto",
    "BookmarksLists",
    "DapContinue",
    "DapViewOpen",
    "DapViewToggle",
    "IronRepl",
    "IronFocus",
    "IronHide",
    "ConformInfo",
    "VenvSelect",
    "Telescope",
    "WhichKey",
  }
  local missing_cmds = {}
  for _, c in ipairs(cmds) do
    if vim.fn.exists(":" .. c) ~= 2 then
      table.insert(missing_cmds, c)
    end
  end
  check(#missing_cmds == 0, "plugin command groups are registered", #missing_cmds > 0 and table.concat(missing_cmds, ", ") or nil)

  local maps = {
    { "n", "<leader>gf" },
    { "n", "<leader>ux" },
    { "n", "<leader>j" },
    { "n", "<leader>sm" },
    { "n", "<leader>sn" },
    { "n", "<leader>sg" },
    { "n", "<leader>v" },
    { "n", "<leader><space>" },
    { "n", "<leader>gd" },
    { "n", "<leader>gF" },
    { "n", "<leader>on" },
    { "n", "<leader>oo" },
    { "n", "<leader>os" },
    { "n", "<leader>od" },
    { "n", "<leader>of" },
    { "n", "<leader>oy" },
    { "n", "<leader>ob" },
    { "n", "<leader>ol" },
    { "n", "<leader>ot" },
    { "n", "<leader>op" },
    { "n", "<leader>rr" },
    { "n", "<leader>rl" },
    { "n", "<leader>du" },
    { "n", "<leader>dv" },
  }
  local missing_maps = {}
  for _, m in ipairs(maps) do
    if maparg(m[1], m[2]) == nil then
      table.insert(missing_maps, m[2])
    end
  end
  check(#missing_maps == 0, "custom keymaps are registered", #missing_maps > 0 and table.concat(missing_maps, ", ") or nil)

  local ai_descs = {}
  for _, m in ipairs(vim.api.nvim_get_keymap("i")) do
    if m.desc and m.desc:find("AI completion:", 1, true) then
      ai_descs[m.desc] = true
    end
  end
  check(
    ai_descs["AI completion: trigger"]
      and ai_descs["AI completion: accept"]
      and ai_descs["AI completion: next"]
      and ai_descs["AI completion: dismiss"],
    "nvim-ai-complete insert-mode keymaps are registered",
    vim.inspect(vim.tbl_keys(ai_descs))
  )

  local binary = require("utils.binary")
  check(binary.is_binary("photo.png") == true, "binary detector classifies png")
  check(binary.is_binary("module.lua") == false, "binary detector classifies lua as text")
  local binpath = fx .. "/sample.png"
  vim.fn.writefile({ "not really a png" }, binpath)
  binary.open_binary(binpath)
  eq(vim.bo.filetype, "binary", "binary buffer filetype")
  check(vim.bo.modifiable == false, "binary buffer is read-only")
  contains(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"), "Binary file:", "binary buffer explains the file")
  vim.cmd("enew")

  local cb = maparg("n", "<leader>ux")
  if cb and cb.callback then
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "- [ ] task" })
    local ok = pcall(cb.callback)
    check(ok and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "- [x] task", "checkbox toggle marks [x]")
    pcall(cb.callback)
    check(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "- [ ] task", "checkbox toggle unmarks [ ]")
  else
    fail("checkbox keymap callback is callable")
  end
end)

group("filetypes and treesitter", function()
  local fixtures = {
    ["test.cypher"] = "MATCH (n:Person) RETURN n.name\n",
    ["good.lp"] = "a.\nb :- a.\n#show a/0.\n",
    ["bad.lp"] = "a :- 1.\nb :- c.\n",
    ["test.ttl"] = "@prefix ex: <http://example.org/> .\nex:a ex:b ex:c .\n",
    ["test.tla"] = "---- MODULE Test ----\nVARIABLE x\nInit == x = 0\n====\n",
    ["test.nim"] = 'echo "hello"\n',
    ["test.sql"] = "select * from users where id = 1;\n",
    ["test.csv"] = "name,age\nAlice,30\nBob,25\n",
    ["test.md"] = "# Title\n\n- [ ] todo\n- [x] done\n\n**bold**\n",
    ["test.lua"] = "local x = 1\n",
    ["test.py"] = "x = 1\n",
    ["test.yaml"] = "name: test\nvalue: 1\n",
    ["test.json"] = '{"name":"test"}\n',
    ["test.ts"] = "const x: number = 1;\n",
    ["test.tex"] = "\\documentclass{article}\n\\begin{document}\nhi\n\\end{document}\n",
    ["test.rs"] = "fn main() {}\n",
    ["nixproj/test.nix"] = "{ a = 1; }\n",
    ["standalone.nix"] = "{ b = 2; }\n",
  }
  for name, content in pairs(fixtures) do
    vim.fn.mkdir(vim.fn.fnamemodify(fx .. "/" .. name, ":h"), "p")
    vim.fn.writefile(vim.split(content, "\n"), fx .. "/" .. name)
  end

  local fts = {
    ["test.cypher"] = "cypher",
    ["good.lp"] = "clingo",
    ["bad.lp"] = "clingo",
    ["test.ttl"] = "turtle",
    ["test.tla"] = "tla",
    ["test.nim"] = "nim",
    ["test.sql"] = "sql",
    ["test.csv"] = "csv",
    ["test.md"] = "markdown",
    ["test.lua"] = "lua",
    ["test.py"] = "python",
    ["test.yaml"] = "yaml",
    ["test.json"] = "json",
    ["test.ts"] = "typescript",
    ["test.tex"] = "tex",
    ["test.rs"] = "rust",
    ["nixproj/test.nix"] = "nix",
  }
  local bad_fts = {}
  for name, want in pairs(fts) do
    local ok, err = safe_edit(fx .. "/" .. name)
    if not ok then
      table.insert(bad_fts, name .. ":edit:" .. tostring(err):sub(1, 80))
    elseif vim.bo.filetype ~= want then
      table.insert(bad_fts, name .. "=" .. vim.bo.filetype .. "!=" .. want)
    end
  end
  check(#bad_fts == 0, "custom and common filetype detection", #bad_fts > 0 and table.concat(bad_fts, "; ") or nil)

  local standalone_ok, standalone_err = safe_edit(fx .. "/standalone.nix")
  check(standalone_ok and vim.bo.filetype == "nix", "standalone nix file opens without nixd crash", not standalone_ok and tostring(standalone_err) or nil)

  local parsers = {
    ["test.cypher"] = "cypher",
    ["good.lp"] = "clingo",
    ["test.ttl"] = "turtle",
    ["test.tla"] = "tlaplus",
    ["test.nim"] = "nim",
    ["test.lua"] = "lua",
    ["test.py"] = "python",
    ["test.yaml"] = "yaml",
    ["test.json"] = "json",
    ["test.ts"] = "typescript",
    ["test.rs"] = "rust",
    ["test.tex"] = "latex",
    ["test.md"] = "markdown",
    ["test.ttl"] = "turtle",
  }
  local bad_parsers = {}
  for name, lang in pairs(parsers) do
    if safe_edit(fx .. "/" .. name) then
      local ok_lang = vim.treesitter.language.add(lang)
      local ok_parser, parser = pcall(vim.treesitter.get_parser, 0)
      local start_ok = pcall(vim.treesitter.start, 0)
      if not (ok_lang and ok_parser and parser and start_ok) then
        table.insert(bad_parsers, name .. "(" .. lang .. ")")
      end
    end
  end
  check(#bad_parsers == 0, "treesitter parsers load and start", #bad_parsers > 0 and table.concat(bad_parsers, ", ") or nil)

  check(vim.treesitter.language.add("mermaid") ~= nil, "mermaid parser available")
  check(vim.treesitter.language.add("nim_format_string") ~= nil, "nim_format_string parser available")
  check(vim.treesitter.language.add("bash") ~= nil, "bash parser available")
  check(vim.treesitter.language.add("regex") ~= nil, "regex parser available")

  safe_edit(fx .. "/test.cypher")
  local cypher_ok, cypher_query = pcall(vim.treesitter.query.get, "cypher", "highlights")
  check(cypher_ok and cypher_query ~= nil, "cypher highlights query loads")
  safe_edit(fx .. "/good.lp")
  local clingo_ok, clingo_query = pcall(vim.treesitter.query.get, "clingo", "highlights")
  check(clingo_ok and clingo_query ~= nil, "clingo highlights query loads")
  safe_edit(fx .. "/test.tla")
  local tla_parser = vim.treesitter.get_parser(0)
  eq(tla_parser:lang(), "tlaplus", "tlaplus parser selected for .tla")
end)

group("clingo lsp", function()
  safe_edit(fx .. "/bad.lp")
  local found = vim.wait(5000, function()
    local diags = vim.diagnostic.get(0)
    for _, d in ipairs(diags) do
      if d.source == "clingo" then
        return true
      end
    end
    return false
  end, 100)
  local diags = vim.diagnostic.get(0)
  check(found, "clingo diagnostics arrive for invalid ASP", vim.inspect(diags))
  local sources = {}
  for _, d in ipairs(diags) do
    sources[d.source or "?"] = true
  end
  check(sources["clingo"] == true, "clingo diagnostic source present", vim.inspect(vim.tbl_keys(sources)))

  safe_edit(fx .. "/good.lp")
  vim.wait(800)
  local errs = {}
  for _, d in ipairs(vim.diagnostic.get(0)) do
    if d.severity == vim.diagnostic.severity.ERROR then
      table.insert(errs, d.message)
    end
  end
  check(#errs == 0, "valid ASP file has no error diagnostics", table.concat(errs, "; "))

  safe_edit(fx .. "/test.csv")
  vim.wait(400)
  eq(vim.b._csvview, true, "csvview auto-enables for CSV")
  local marks = vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })
  check(#marks > 0, "csvview renders virtual columns", "marks=" .. #marks)
end)

group("conform formatting", function()
  local function format_file(name, lines, expected_line)
    vim.fn.writefile(lines, fx .. "/" .. name)
    check(safe_edit(fx .. "/" .. name), "edit format fixture " .. name)
    local ok, result = pcall(require("conform").format, { bufnr = 0, async = false, lsp_format = "never" })
    local got = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    check(ok and result == true, "conform formats " .. name, ok and tostring(result) or tostring(result))
    eq(got[1], expected_line, "conform output matches for " .. name)
  end
  format_file("fmt.lua", { "local  x=1" }, "local x = 1")
  format_file("nixproj/fmt.nix", { "{a=1;}" }, "{ a = 1; }")
  format_file("fmt.json", { '{"a":1}' }, '{ "a": 1 }')
end)

group("render-markdown", function()
  safe_edit(fx .. "/test.md")
  vim.wait(400)
  local ok, mod = pcall(require, "render-markdown")
  check(ok and type(mod) == "table", "render-markdown module loads")
  eq(vim.fn.exists(":RenderMarkdown"), 2, "RenderMarkdown command registered")
  local marks = vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })
  check(#marks > 0, "render-markdown adds extmarks", "marks=" .. #marks)
end)

group("obsidian", function()
  local vault = "/root/projects/personal/notes"
  vim.fn.delete(vault .. "/private/daily", "rf")
  vim.fn.mkdir(vault .. "/private/daily", "p")
  vim.fn.mkdir(vault .. "/templates", "p")
  vim.fn.writefile({ "# Daily {{date}}", "", "Generated {{time}}" }, vault .. "/templates/daily-note.md")
  vim.fn.writefile({ "# Note", "", "hello" }, vault .. "/note.md")
  vim.fn.chdir(vault)
  local ok, err = safe_edit(vault .. "/note.md")
  check(ok, "open markdown note in vault", not ok and tostring(err) or nil)
  vim.wait(700)
  check(vim.fn.exists(":Obsidian") > 0, "Obsidian command registered")
  local req_ok, obs = pcall(require, "obsidian")
  check(req_ok and type(obs) == "table", "obsidian module loads")
  local client_ok, client = pcall(function()
    return require("obsidian").get_client()
  end)
  check(client_ok and client ~= nil, "obsidian client initialises", not client_ok and tostring(client) or nil)

  local today_ok, today_err = pcall(vim.cmd, "ObsidianToday")
  check(today_ok, "ObsidianToday succeeds", not today_ok and tostring(today_err) or nil)
  vim.wait(400)
  local date = os.date("%Y-%m-%d")
  local daily = vault .. "/private/daily/" .. date .. ".md"
  check(vim.fn.filereadable(daily) == 1, "ObsidianToday creates daily note", daily)
  if vim.fn.filereadable(daily) == 1 then
    local content = table.concat(vim.fn.readfile(daily), "\n")
    contains(content, 'id: "' .. date .. '"', "daily note has date frontmatter")
    contains(content, "# Daily " .. date, "daily note template date substituted")
  end

  local calendar = maparg("n", "<leader>of")
  check(calendar ~= nil and type(calendar.callback) == "function", "calendar keymap callback present")
  if calendar and calendar.callback then
    local wins_before = #vim.api.nvim_list_wins()
    local cok, cerr = pcall(calendar.callback)
    check(cok, "calendar picker opens", not cok and tostring(cerr) or nil)
    check(#vim.api.nvim_list_wins() > wins_before, "calendar picker creates a window")
    local wins = vim.api.nvim_list_wins()
    if #wins > wins_before then
      local wb = vim.api.nvim_win_get_buf(wins[#wins])
      local lines = table.concat(vim.api.nvim_buf_get_lines(wb, 0, 4, false), "\n")
      contains(lines, "Su Mo Tu We Th Fr Sa", "calendar picker renders a month")
      pcall(vim.api.nvim_win_close, wins[#wins], true)
    end
  end
end)

group("lsp", function()
  local servers = {
    "basedpyright-langserver",
    "lua-language-server",
    "ruff",
    "yaml-language-server",
    "gopls",
    "svelteserver",
    "vtsls",
    "markdown-oxide",
    "marksman",
    "sqls",
    "nixd",
    "nil",
    "rust-analyzer",
    "nimlangserver",
    "debugpy-adapter",
  }
  local missing = {}
  for _, s in ipairs(servers) do
    if vim.fn.executable(s) ~= 1 then
      table.insert(missing, s)
    end
  end
  check(#missing == 0, "configured LSP/debug binaries are installed", #missing > 0 and table.concat(missing, ", ") or nil)

  vim.fn.mkdir(fx .. "/pyproj", "p")
  vim.fn.writefile({ "[project]", 'name = "demo"', 'version = "0.1.0"' }, fx .. "/pyproj/pyproject.toml")
  vim.fn.writefile({ "def add(a, b):", "    return a + b", "" }, fx .. "/pyproj/main.py")
  check(safe_edit(fx .. "/pyproj/main.py"), "edit python project file")
  local attached = vim.wait(15000, function()
    return #vim.lsp.get_clients({ bufnr = 0 }) > 0
  end, 200)
  local clients = vim.lsp.get_clients({ bufnr = 0 })
  local names = {}
  for _, c in ipairs(clients) do
    names[c.name] = true
  end
  check(attached and #clients > 0, "LSP client attaches to python file", "clients=" .. vim.inspect(vim.tbl_keys(names)))
  check(names["ruff"] == true or names["basedpyright"] == true, "expected python LSP attached", vim.inspect(vim.tbl_keys(names)))

  local dap_ok, dap = pcall(require, "dap")
  check(dap_ok and type(dap) == "table", "nvim-dap module loads")
  eq(vim.fn.executable("debugpy-adapter"), 1, "debugpy-adapter is executable")
  local dapp_ok, dapp = pcall(require, "dap-python")
  check(dapp_ok and type(dapp) == "table", "nvim-dap-python module loads")
  local py_ok, py_path = pcall(function()
    return dapp.resolve_python()
  end)
  check(py_ok and type(py_path) == "string" and vim.fn.executable(py_path) == 1, "dap-python resolves python3", py_ok and tostring(py_path) or tostring(py_path))
end)

group("ai integration bits", function()
  local ok, ai = pcall(require, "nvim-ai-complete")
  check(ok and type(ai) == "table", "nvim-ai-complete plugin module loads")
  if ok then
    eq(ai.visible(), false, "no completion popup at rest")
    eq(ai.busy(), false, "completion client idle at rest")
    for _, fn in ipairs({ "trigger", "accept", "next", "dismiss", "setup", "calibrate" }) do
      check(type(ai[fn]) == "function", "nvim-ai-complete exports " .. fn)
    end
  end
end)

group("sqmeow health", function()
  load_plugins({ "sqmeow.nvim" })
  local install = require("sqmeow.server.install")
  local path, source = install.resolve()
  check(path ~= nil and vim.fn.executable(path) == 1, "sqmeow-core engine installed", tostring(path))
  if path then
    local ver = install.version(path)
    check(type(ver) == "string" and ver ~= "", "sqmeow-core reports version", tostring(ver))
  end
  vim.cmd("checkhealth sqmeow")
  local health_file = "/tmp/nvim-deep-sqmeow-health.txt"
  vim.cmd("silent write! " .. health_file)
  local lines = vim.fn.readfile(health_file)
  local text = table.concat(lines, "\n")
  local errs = {}
  for _, line in ipairs(lines) do
    if line:find("ERROR", 1, true) then
      table.insert(errs, line)
    end
  end
  check(#errs == 0, "sqmeow checkhealth has no errors", table.concat(errs, " | "))
  contains(text, "configuration is valid", "sqmeow configuration is valid")
  contains(text, "sqmeow-core", "sqmeow engine check ran")
  contains(text, "running on channel", "sqmeow engine RPC starts")
  contains(text, "adapters:", "sqmeow engine reports adapters")
end)

print(("== nvim deep summary: %d failure(s) =="):format(#failures))
if #failures > 0 then
  for _, f in ipairs(failures) do
    io.stderr:write("NVIM_DEEP_FAIL: " .. f .. "\n")
  end
  vim.cmd("cquit 1")
end
