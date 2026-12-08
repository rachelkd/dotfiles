-- Records closed tabs for init.lua's tab_reopen: each pane's directory, and the command it ran, from
-- Rex's Program Resume record or else the command line shell.zsh saved for the pane. (shell.zsh
-- itself reruns a command a server restart cut off.)
-- Run by the launchd job dev.rachel.rex-restore with `rex do restore.lua --all`. The script exits
-- when the server goes away, and launchd starts it again.

local terminal = "com.superlogical.terminal"
local tmp = os.getenv("TMPDIR") or "/tmp/"
local closed_file = tmp .. "rex_closed_tabs.json"
local cwds = {} -- block_id -> the directory its shell last reported
local resumes = {} -- block_id -> the command Rex would resume its program with
local tabs = {} -- window_id -> { label, layout }, as session.view last showed it

local function read(path)
	local f = io.open(path)
	if not f then
		return nil
	end
	local text = f:read("*a")
	f:close()
	return text
end

local function command_file(block_id)
	return tmp .. "rex_commands/" .. block_id
end

local function quote(arg)
	return arg:match("^[%w%-_./:=@,+]+$") and arg or "'" .. arg:gsub("'", [['\'']]) .. "'"
end

local function cache_resume(session_id, block_id)
	local res = rex.block.call(terminal, "program_resume_records", { session_id = session_id, block_id = block_id })
	resumes[block_id] = nil
	for _, r in ipairs(res and res.records or {}) do
		if r.chosen then
			local args = {}
			for i, arg in ipairs(r.command) do
				args[i] = quote(arg)
			end
			resumes[block_id] = table.concat(args, " ")
		end
	end
end

-- Shells report their directory (OSC 7) as file://host/path
local function set_cwd(block_id, url)
	cwds[block_id] = url and url:gsub("^file://[^/]*", "")
end

-- A window's layout is gone by the time its window_closed event arrives, so keep a copy
local function cache_tabs(session_id)
	local view = rex.session.view({ session_id = session_id })
	for _, w in ipairs(view and view.windows or {}) do
		-- An unnamed tab shows a made-up "Window <id>" label, which a reopened tab shouldn't keep
		local label = w.label ~= "Window " .. w.window_id:sub(-8) and w.label or nil
		for _, layer in ipairs(w.layers) do
			if layer.kind == "tiled" then
				tabs[w.window_id] = { label = label, layout = layer.layout }
			end
		end
	end
end

-- A closed tab's layout, with each pane's directory and command in place of its block
local function describe(node)
	if node.split then
		local s = node.split
		return { direction = s.direction, ratio = s.ratio, before = describe(s.before), after = describe(s.after) }
	end
	return { cwd = cwds[node.block_id], command = resumes[node.block_id] or read(command_file(node.block_id)) }
end

rex.on("terminal.pwd_changed", function(ctx, ev)
	set_cwd(ctx.block_id, ev.pwd)
end)
rex.on("terminal.program_resume_changed", function(ctx)
	cache_resume(ctx.session_id, ctx.block_id)
end)
rex.on("session_view_changed", function(ctx)
	cache_tabs(ctx.session_id)
end)
-- Arrives before its panes' block_closed events, so their commands and directories are still known
rex.on("window_closed", function(ctx, ev)
	local tab = tabs[ev.window_id]
	tabs[ev.window_id] = nil
	if not tab then
		return
	end
	-- tab_reopen also writes this file, so read it fresh
	local closed = rex.json.decode(read(closed_file) or "{}") or {}
	local list = closed[ctx.session_id] or {}
	table.insert(list, { label = tab.label, layout = describe(tab.layout) })
	if #list > 20 then
		table.remove(list, 1)
	end
	closed[ctx.session_id] = list
	local f = assert(io.open(closed_file, "w"))
	f:write(rex.json.encode(closed))
	f:close()
end)
rex.on("block_closed", function(_, ev)
	cwds[ev.block_id], resumes[ev.block_id] = nil, nil
	-- "session" includes a server stop, and the pane's next shell still needs its command line
	if ev.reason ~= "session" then
		os.remove(command_file(ev.block_id))
	end
end)
rex.after(0, function()
	for _, s in ipairs(rex.call("session.list").sessions) do
		cache_tabs(s.session_id)
		local list = rex.call("session.list_blocks", { session_id = s.session_id })
		for _, b in ipairs(list and list.blocks or {}) do
			cache_resume(s.session_id, b.block_id)
			local pwd = rex.block.call(terminal, "pwd", { session_id = s.session_id, block_id = b.block_id })
			set_cwd(b.block_id, pwd and pwd.pwd)
		end
	end
end)
