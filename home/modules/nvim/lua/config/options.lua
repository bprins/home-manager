-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- docker_compose_language_service only attaches to this filetype, which nothing sets by default
vim.filetype.add({
  pattern = {
    ["docker%-compose[%w.-]*%.ya?ml"] = "yaml.docker-compose",
    ["compose[%w.-]*%.ya?ml"] = "yaml.docker-compose",
  },
})
vim.treesitter.language.register("yaml", "yaml.docker-compose")

if vim.fn.has("linux") == 1 and not (vim.env.WAYLAND_DISPLAY or vim.env.DISPLAY or vim.env.TMUX) then
  local osc52 = require("vim.ui.clipboard.osc52")
  local last = { {}, "v" }
  local function copy(reg)
    local send = osc52.copy(reg)
    return function(lines, regtype)
      last = { lines, regtype }
      send(lines)
    end
  end
  -- Pastes from nvim's own last copy because OSC 52 reads can block on the terminal
  local function paste()
    return last
  end
  vim.g.clipboard = {
    name = "OSC 52 (copy only)",
    copy = { ["+"] = copy("+"), ["*"] = copy("*") },
    paste = { ["+"] = paste, ["*"] = paste },
  }
end
