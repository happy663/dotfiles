package.path = vim.fn.getcwd()
  .. "/conf/.config/nvim/lua/?.lua;"
  .. vim.fn.getcwd()
  .. "/conf/.config/nvim/lua/?/init.lua;"
  .. package.path

local tmux_launch = require("agent_term.tmux_launch")

local function assert_contains(actual, expected, message)
  if not actual:find(expected, 1, true) then
    error(string.format("%s: expected %q to contain %q", message, actual, expected))
  end
end

local function assert_has_error(fn, message)
  local ok = pcall(fn)
  if ok then
    error(message .. ": expected error but got none")
  end
end

-- 新規ウィンドウ: tmux の bind t と同じく -a / -c を伴う
local pi_window = tmux_launch.build_command("window", "pi", "/tmp/project")
assert_contains(pi_window, "tmux new-window -a", "window layout")
assert_contains(pi_window, "-c '/tmp/project'", "window cwd")
assert_contains(pi_window, "nvim -c AgentPi", "window agent pi")

-- 横分割: tmux の bind v と同じく split-window -h
local claude_split = tmux_launch.build_command("split", "claude", "/tmp/project")
assert_contains(claude_split, "tmux split-window -h", "split layout")
assert_contains(claude_split, "-c '/tmp/project'", "split cwd")
assert_contains(claude_split, "nvim -c AgentClaude", "split agent claude")

-- codex と空白を含むパス
local codex_split = tmux_launch.build_command("split", "codex", "/tmp/project dir")
assert_contains(codex_split, "nvim -c AgentCodex", "split agent codex")
assert_contains(codex_split, "-c '/tmp/project dir'", "cwd is shell-escaped")

-- 不正な layout / agent は拒否する
assert_has_error(function()
  tmux_launch.build_command("window", "unknown", "/tmp")
end, "unknown agent")
assert_has_error(function()
  tmux_launch.build_command("unknown", "pi", "/tmp")
end, "unknown layout")

-- tmux 外では実行せず false を返す
local prev_tmux = vim.env.TMUX
vim.env.TMUX = nil
local system_called = false
local prev_system = vim.fn.system
vim.fn.system = function()
  system_called = true
  return ""
end
local ok = tmux_launch.open("window", "pi")
vim.fn.system = prev_system
vim.env.TMUX = prev_tmux
if ok ~= false then
  error("open outside tmux should return false")
end
if system_called then
  error("open outside tmux should not call vim.fn.system")
end

print("agent_term tmux_launch tests passed")
