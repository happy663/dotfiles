-- 現在の Neovim から tmux の新規ウィンドウ／横分割ペインで別の Neovim を起動し、
-- エージェントのターミナルを開く。レイアウト引数は tmux.conf の bind t / bind v と揃える。
local M = {}

local LAYOUT_ARGS = {
  window = "new-window -a",
  split = "split-window -h",
}

local AGENT_COMMANDS = {
  pi = "AgentPi",
  claude = "AgentClaude",
  codex = "AgentCodex",
}

function M.build_command(layout, agent, cwd)
  local layout_args = LAYOUT_ARGS[layout]
  if not layout_args then
    error("Unsupported layout: " .. tostring(layout))
  end
  local agent_command = AGENT_COMMANDS[agent]
  if not agent_command then
    error("Unsupported agent: " .. tostring(agent))
  end

  return string.format('tmux %s -c %s "nvim -c %s"', layout_args, vim.fn.shellescape(cwd), agent_command)
end

function M.open(layout, agent)
  if not vim.env.TMUX then
    vim.notify("Not inside tmux", vim.log.levels.WARN)
    return false
  end

  local command = M.build_command(layout, agent, vim.fn.getcwd())
  vim.fn.system(command)
  if vim.v.shell_error ~= 0 then
    vim.notify("Failed to open tmux " .. layout .. " for " .. agent, vim.log.levels.ERROR)
    return false
  end
  return true
end

return M
