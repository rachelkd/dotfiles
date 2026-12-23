-- Counts the panes whose Claude Code or Codex agent is working, blocked, or done and
-- unread, and sends the counts to SketchyBar's agents items when they change.
-- Rex's own read receipts decide what is unread, so the green dots match its tabs. A done
-- pane also stops counting an hour after it finished.
-- Run by the launchd job dev.rachel.rex-agents with `rex do agents.lua --all`, which
-- SketchyBar restarts when it loads.

local apps = { ["claude-code"] = true, codex = true }
local rank = { done = 1, working = 2, blocked = 3 }
local done_for = 3600
local home = os.getenv("HOME")

local panes = {} -- block_id -> { session = session_id, records = the agents' status records }
local changed = {} -- block_id -> session_id, for panes to read again
local last, pending, watcher
local expiry -- timer for the first green dot to pass the hour, nil without one

-- Seconds since 1970 UTC. os.time would read the fields in this process's timezone.
local function epoch(stamp)
  local y, mo, d, h, mi, s, zone = stamp:match("^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)%.?%d*%s?(.+)$")
  y, mo = tonumber(y), tonumber(mo)
  if mo <= 2 then y, mo = y - 1, mo + 12 end
  local days = 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
    + math.floor((153 * mo - 457) / 5) + d - 719469
  local sign, zh, zm = zone:match("^([+-])(%d%d):?(%d%d)$")
  local offset = sign and tonumber(sign .. 1) * (zh * 3600 + zm * 60) or 0
  return days * 86400 + h * 3600 + mi * 60 + s - offset
end

local function key(block_id, record_id, at) return block_id .. "|" .. record_id .. "|" .. at end

-- Rex.app saves a receipt, with the record's time to the second, once you have seen it
local function receipts()
  local r = rex.exec{ "defaults", "read", "com.superlogical.rex", "Workspace.programActivitySeen" }
  local list = r and r.stdout:match(".*\n%s*receipts =%s*(%b())")
  local read = {}
  for block, date, record in (list or ""):gmatch('block = "([^"]*)";%s*date = "([^"]*)";%s*record = "?([^";]*)"?;') do
    read[key(block, record, epoch(date))] = true
  end
  return read
end

local function read_pane(session_id, block_id)
  local status = rex.call("com.superlogical.terminal.program_status",
    { session_id = session_id, block_id = block_id, args = {} })
  local records = {}
  for _, r in ipairs(status and status.records or {}) do
    if apps[r.effective_app] and rank[r.state] then
      records[#records + 1] = { id = r.id or "", state = r.state, at = epoch(r.updated_at) }
    end
  end
  panes[block_id] = records[1] and { session = session_id, records = records } or nil
end

-- Returns the counts, and when the first unread record passes the hour
local function count()
  local n, now = { working = 0, blocked = 0, done = 0 }, os.time()
  local read, expires
  for block_id, pane in pairs(panes) do
    local state
    for _, r in ipairs(pane.records) do
      local counts = r.state ~= "done"
      if not counts and now - r.at < done_for then
        read = read or receipts()
        counts = not read[key(block_id, r.id, r.at)]
        if counts then expires = math.min(expires or math.huge, r.at + done_for) end
      end
      if counts and rank[r.state] > (rank[state] or 0) then state = r.state end
    end
    if state then n[state] = n[state] + 1 end
  end
  return n, expires
end

local function update()
  -- launchd starts the script again, with a new watcher
  if not watcher:running() then return rex.stop(1) end
  pending = nil
  for block_id, session_id in pairs(changed) do read_pane(session_id, block_id) end
  changed = {}
  local n, expires = count()

  if expiry then expiry:cancel() end
  expiry = expires and rex.after(math.max(expires - os.time(), 0), update)

  local counts = { "WORKING=" .. n.working, "BLOCKED=" .. n.blocked, "DONE=" .. n.done }
  local sent = table.concat(counts, " ")
  if sent == last then return end
  last = sent
  rex.exec{ "sketchybar", "--trigger", "rex_agents_changed", unpack(counts) }
end

-- Agents change state in bursts, so handle each burst once
local function schedule() pending = pending or rex.after(0.3, update) end

local function pane_changed(ctx)
  changed[ctx.block_id] = ctx.session_id
  schedule()
end
rex.on("terminal.program_status_changed", function(ctx, ev)
  -- A working agent reports every few moments, which changes no count
  local pane = panes[ctx.block_id]
  for _, r in ipairs(pane and pane.records or {}) do
    if r.id == ev.id and r.state == ev.record.state and r.state ~= "done" then return end
  end
  pane_changed(ctx)
end)
rex.on("terminal.program_status_removed", pane_changed)

rex.on("block_closed", function(_, ev)
  panes[ev.block_id], changed[ev.block_id] = nil, nil
  schedule()
end)

rex.on("session_destroyed", function(_, ev)
  for block_id, pane in pairs(panes) do
    if pane.session == ev.session_id then panes[block_id] = nil end
  end
  schedule()
end)

-- Rex sends no event when you read a pane. Switching to its tab usually means you did,
-- and the preferences file changes in every case, but macOS can take 10 seconds to save it.
local function maybe_read()
  if expiry then schedule() end
end
rex.on("active_window_changed", maybe_read)
watcher = assert(rex.exec.start({
  home .. "/.config/sketchybar/scripts/watch_file/watch_file",
  home .. "/Library/Preferences/com.superlogical.rex.plist",
}, { stdout = maybe_read }))

rex.after(0, function()
  for _, s in ipairs(rex.call("session.list").sessions) do
    local blocks = rex.call("session.list_blocks", { session_id = s.session_id })
    for _, b in ipairs(blocks and blocks.blocks or {}) do changed[b.block_id] = s.session_id end
  end
  update()
end)
