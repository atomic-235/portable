-- Interactive Neovim state probe, executed from a tmux pane with :luafile.
-- Writes a JSON snapshot to $NVIM_TEST_STATE for the test script to inspect.

local out = vim.env.NVIM_TEST_STATE
assert(out and out ~= "", "NVIM_TEST_STATE must be set")

local notifications = {}
local ok, notifier = pcall(require, "snacks.notifier")
if ok and type(notifier) == "table" and type(notifier.get_history) == "function" then
  for _, n in ipairs(notifier.get_history({ filter = vim.log.levels.WARN })) do
    table.insert(notifications, {
      level = n.level,
      title = n.title or "",
      msg = n.msg or "",
    })
  end
end

local loaded = {}
for _, p in ipairs(require("lazy").plugins()) do
  if p._ and p._.loaded then
    table.insert(loaded, p.name)
  end
end
table.sort(loaded)

local wins = {}
local neo_tree = false
for _, w in ipairs(vim.api.nvim_list_wins()) do
  local b = vim.api.nvim_win_get_buf(w)
  local ft = vim.bo[b].filetype
  if ft == "neo-tree" then
    neo_tree = true
  end
  table.insert(wins, {
    filetype = ft,
    path = vim.api.nvim_buf_get_name(b),
  })
end

local buf = vim.api.nvim_get_current_buf()
local state = {
  cwd = vim.fn.getcwd(),
  path = vim.api.nvim_buf_get_name(buf),
  filetype = vim.bo[buf].filetype,
  lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false),
  messages = vim.fn.execute("messages"),
  notifications = notifications,
  loaded = loaded,
  wins = wins,
  neo_tree = neo_tree,
  obsidian_command = vim.fn.exists(":Obsidian"),
  mode = vim.fn.mode(),
}

local f = assert(io.open(out, "w"))
f:write(vim.json.encode(state))
f:close()
