-- Counts the panes in every session whose Claude Code or Codex agent is working,
-- blocked or done and unread, writes "working blocked done" for SketchyBar's agents
-- items and triggers them. Agents keep done until their next turn, so a done pane counts
-- until you see it in the Rex app, or for an hour after it finished.
-- Run by the launchd job dev.rachel.rex-agents with `rex do agents.lua --all`.

local apps = { ["claude-code"] = true, codex = true }
local rank = { done = 1, working = 2, blocked = 3 }
local done_for = 3600
local state_file = (os.getenv("TMPDIR") or "/tmp/") .. "sketchybar_rex_agents"
local last
-- The done record of each pane you saw finish, on screen with Rex in front
local seen = {}

-- The server is local and writes times in local time, so os.time reads them as is
local function time(stamp)
  local y, mo, d, h, mi, s = stamp:match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  return os.time{ year = y, month = mo, day = d, hour = h, min = mi, sec = s }
end

local function rex_in_front()
  local r = rex.exec{ "lsappinfo", "visibleProcessList" }
  return r ~= nil and r.stdout:match('^ASN:[^"]*"Rex"') ~= nil
end

-- Each pane's window, status records, and when the Rex app last showed it. The app
-- sends a pane its size each time it shows it, after a tab or session switch.
local function panes()
  local app = {}
  for _, c in ipairs(rex.call("client.list", { kinds = { "app" } }).clients) do app[c.client_id] = true end
  local list = {}
  for _, s in ipairs(rex.call("session.list").sessions) do
    local blocks = rex.call("session.list_blocks", { session_id = s.session_id })
    for _, b in ipairs(blocks and blocks.blocks or {}) do
      local function call(method)
        return rex.call("com.superlogical.terminal." .. method,
          { session_id = s.session_id, block_id = b.block_id, args = {} }) or {}
      end
      local pane = { id = b.block_id, window = b.window_id, shown = 0, records = call("program_status").records or {} }
      for _, d in ipairs(call("size").desired or {}) do
        if app[d.client_id] then pane.shown = math.max(pane.shown, time(d.updated_at)) end
      end
      list[#list + 1] = pane
    end
  end
  return list
end

-- front is the pane the app showed last, so its window is the one on screen
local function unread(pane, record, front)
  if seen[pane.id] == record.updated_at then return false end
  local at = time(record.updated_at)
  if pane.shown >= at or os.time() - at >= done_for then return false end
  if pane.window == front.window and rex_in_front() then
    seen[pane.id] = record.updated_at
    return false
  end
  return true
end

local function count()
  local list, front = panes(), nil
  for _, pane in ipairs(list) do
    if not front or pane.shown > front.shown then front = pane end
  end
  local n = { working = 0, blocked = 0, done = 0 }
  for _, pane in ipairs(list) do
    local state
    for _, r in ipairs(pane.records) do
      if apps[r.effective_app] and (rank[r.state] or 0) > (rank[state] or 0)
          and (r.state ~= "done" or unread(pane, r, front)) then state = r.state end
    end
    if state then n[state] = n[state] + 1 end
  end
  return n.working .. " " .. n.blocked .. " " .. n.done
end

local function update()
  local counts = count()
  if counts == last then return end
  last = counts
  local f = assert(io.open(state_file, "w"))
  f:write(counts, "\n")
  f:close()
  rex.exec{ "sketchybar", "--trigger", "rex_agents_changed" }
end

-- Agents change state in bursts, so recount once things settle
local pending
local function schedule()
  if pending then pending:cancel() end
  pending = rex.after(0.3, update)
end

for _, event in ipairs{
  "terminal.program_status_changed",
  "terminal.program_status_removed",
  "terminal.size_changed",
  "block_closed",
  "session_destroyed",
} do
  rex.on(event, schedule)
end
rex.after(0, update)
-- Coming back to Rex and a done pane passing the hour send no event, so recount often
rex.every(10, update)
