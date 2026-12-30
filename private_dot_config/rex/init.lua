rex.bind("alt+backspace", "pane.send_key", { key = "ctrl+w" })
rex.bind("alt+cmd+-", "pane.split", { direction = "down" })
rex.bind("alt+cmd+,", "pane.split", { direction = "right" })

local function shell_quote(word)
  return "'" .. word:gsub("'", "'\\''") .. "'"
end

local function restart_claude(ctx, args, extra_flags)
  local function terminal(method, params)
    params = params or {}
    params.block_id = ctx.block_id
    return rex.block.call("com.superlogical.terminal", method, params)
  end

  local resume
  for _, record in ipairs(assert(terminal("program_resume_records")).records) do
    if record.chosen and record.trusted and record.program == "claude" then
      resume = record
    end
  end
  if not resume then
    error("No resumable Claude session in this pane", 0)
  end

  for _, record in ipairs(assert(terminal("program_status")).records) do
    if record.app == "claude-code" and record.state == "working" and not args.force then
      error("Claude is working; pass force=true to interrupt it", 0)
    end
  end

  local shells = { fish = true, zsh = true, bash = true }
  local process = assert(terminal("process"))
  local has_shell = false
  for _, ancestor in ipairs(process.ancestors or {}) do
    has_shell = has_shell or shells[ancestor.name] == true
  end
  if not has_shell or process.foreground.pid ~= resume.owner.pid then
    error("Claude must be in the foreground of a shell in this pane", 0)
  end

  assert(rex.exec({ "/bin/kill", "-TERM", tostring(resume.owner.pid) }))

  local back = false
  for _ = 1, 100 do
    rex.exec({ "/bin/sleep", "0.1" })
    local foreground = assert(terminal("process")).foreground
    back = foreground ~= nil and shells[foreground.name] == true
    if back then break end
  end
  if not back then
    error("Claude did not exit within 10 seconds", 0)
  end

  local words = {}
  local skip = false
  for i, word in ipairs(resume.command) do
    -- drop an earlier copy of extra_flags so repeated restarts don't stack them
    local duplicate = extra_flags[1] and word == extra_flags[1] and resume.command[i + 1] == extra_flags[2]
    if not (skip or duplicate) then
      words[#words + 1] = shell_quote(word)
    end
    skip = duplicate
  end
  for _, word in ipairs(extra_flags) do
    words[#words + 1] = shell_quote(word)
  end
  -- \21 is ctrl+u, clearing anything already typed at the prompt
  assert(terminal("write", { data = "\21" .. table.concat(words, " ") .. "\r" }))
end

rex.action({
  name = "restart_claude",
  title = "Restart Claude Session",
  description = "Quit Claude Code in this pane and resume the same conversation",
  keywords = "resume reload",
  args = { force = "boolean?" },
  run = function(ctx, args)
    restart_claude(ctx, args, {})
  end,
})

rex.action({
  name = "restart_claude_mcp",
  title = "Restart Claude Session with MCPs",
  description = "Restart Claude Code in this pane with the claude.ai MCP servers enabled",
  keywords = "resume reload connectors",
  args = { force = "boolean?" },
  run = function(ctx, args)
    restart_claude(ctx, args, { "--settings", '{ "env": { "ENABLE_CLAUDEAI_MCP_SERVERS": "true" }}' })
  end,
})
