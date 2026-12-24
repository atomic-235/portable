-- Mimic a startup plugin window (e.g. lazy.nvim's install/progress UI) that
-- briefly takes focus while neo-tree is hijacking a directory buffer and then
-- closes before the directory scan finishes.

local marker = "/tmp/nvim-transient-window.marker"

vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    local buf = vim.api.nvim_create_buf(false, true)
    local win = vim.api.nvim_open_win(buf, true, {
      relative = "editor",
      width = 10,
      height = 1,
      row = 1,
      col = 1,
    })
    vim.fn.writefile({ "opened" }, marker)
    vim.defer_fn(function()
      pcall(vim.api.nvim_win_close, win, true)
      vim.fn.writefile({ "closed" }, marker)
    end, 15)
  end,
})
