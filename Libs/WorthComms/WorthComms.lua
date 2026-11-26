-- WorthComms: one addon-message prefix shared by the Worth addons, over the group (party, raid,
-- instance) and whispers only: no chat channel. Each addon ships this file; the newest copy wins.
--
--   WorthComms.Register(module, handler)   handler(payload, kind, sender, distribution, session)
--   WorthComms.Send(module, kind, payload, distribution?, target?)
--      distribution: "GROUP" (the default: instance, raid or party, whichever you're in) or "WHISPER"
--   WorthComms.InGroup()
--   WorthComms.History()   the last messages sent and received, newest last, for debug reports
--
-- Payloads may be any length (split and rebuilt here) but must not contain a tab.
-- Sends are queued: Blizzard's per-prefix allowance, and held during messaging lockdown (boss fights).

local VERSION = 2
local existing = _G.WorthComms
if type(existing) == "table" and (existing.version or 0) >= VERSION then
	return
end
local lib = type(existing) == "table" and existing or {}
lib.version = VERSION
_G.WorthComms = lib

local PREFIX = "WorthComms"
local PROTOCOL = "1"
local SEP = "\t"
local MAX_MESSAGE = 255
local CHUNK = 200
local BURST, REFILL = 8, 1 -- messages, per second
local REASSEMBLY_SECONDS = 60

lib.modules = lib.modules or {}
lib.queue = lib.queue or {}
lib.buffers = lib.buffers or {}
lib.nextID = lib.nextID or 0
lib.tokens = lib.tokens or BURST
lib.history = lib.history or {}

local HISTORY = 40

-- { at, dir ("out", "in", or a send problem), module, kind, bytes, parts, channel, who }
local function record(entry)
	entry.at = GetTime and GetTime() or 0
	local h = lib.history
	h[#h + 1] = entry
	if #h > HISTORY then
		table.remove(h, 1)
	end
end

function lib.History()
	return lib.history
end

if not lib.session then
	local chars = "0123456789abcdefghijklmnopqrstuvwxyz"
	local parts = {}
	for i = 1, 6 do
		local n = math.random(1, #chars)
		parts[i] = chars:sub(n, n)
	end
	lib.session = table.concat(parts)
end

local RESULT = Enum and Enum.SendAddonMessageResult or {}
local THROTTLED = { [RESULT.AddonMessageThrottle or 3] = true, [RESULT.ChannelThrottle or 8] = true }
local LOCKED = RESULT.AddOnMessageLockdown or 11
local SUCCESS = RESULT.Success or 0

local function inLockdown()
	return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() == true
end

local function secret(v)
	return issecretvalue ~= nil and issecretvalue(v)
end

function lib.InGroup()
	return IsInGroup and IsInGroup() or false
end

-- "GROUP" picks the group you're in now: an instance group (Dungeon Finder) first, then raid, then party
local function groupChannel()
	local instance = LE_PARTY_CATEGORY_INSTANCE or 2
	if IsInGroup and IsInGroup(instance) then
		return "INSTANCE_CHAT"
	elseif IsInRaid and IsInRaid() then
		return "RAID"
	elseif IsInGroup and IsInGroup() then
		return "PARTY"
	end
end

function lib.Register(module, handler)
	lib.modules[module] = handler
end

function lib.Send(module, kind, payload, distribution, target)
	payload = tostring(payload or "")
	distribution = distribution or "GROUP"
	lib.nextID = (lib.nextID + 1) % 46656
	local id = string.format("%x", lib.nextID)
	local count = math.max(1, math.ceil(#payload / CHUNK))
	record({ dir = "out", module = module, kind = kind, bytes = #payload, parts = count, channel = distribution, who = target })
	for i = 1, count do
		local chunk = payload:sub((i - 1) * CHUNK + 1, i * CHUNK)
		local text = table.concat({ PROTOCOL, module, kind, lib.session, id, i, count, chunk }, SEP)
		if #text <= MAX_MESSAGE then
			lib.queue[#lib.queue + 1] = { text = text, distribution = distribution, target = target }
		end
	end
	lib.Pump()
end

local wait = 0

-- sends what the allowance lets through; the ticker comes back for the rest
function lib.Pump()
	if wait > 0 or inLockdown() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
		return
	end
	while lib.queue[1] and lib.tokens >= 1 do
		local item = lib.queue[1]
		local channel = item.distribution == "GROUP" and groupChannel() or item.distribution
		if not channel then
			table.remove(lib.queue, 1)
		else
			local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.text, channel, item.target)
			if ok and (result == SUCCESS or result == true or result == nil) then
				table.remove(lib.queue, 1)
				lib.tokens = lib.tokens - 1
			elseif ok and THROTTLED[result] then
				lib.tokens, wait = 0, 1
				record({ dir = "throttled", channel = channel, who = item.target })
				return
			elseif ok and result == LOCKED then
				wait = 1
				record({ dir = "lockdown", channel = channel, who = item.target })
				return
			else
				table.remove(lib.queue, 1)
				record({ dir = "dropped (" .. tostring(ok and result or "error") .. ")", channel = channel, who = item.target })
			end
		end
	end
end

local function receive(text, distribution, sender)
	if secret(text) or secret(sender) or type(text) ~= "string" then
		return
	end
	local protocol, module, kind, session, id, index, count, chunk = strsplit(SEP, text, 8)
	index, count = tonumber(index), tonumber(count)
	if protocol ~= PROTOCOL or not (module and kind and session and id and index and count) or session == lib.session then
		return
	end
	local handler = lib.modules[module]
	if not handler then
		return
	end
	local payload = chunk or ""
	if count > 1 then
		local key = session .. ":" .. id
		local buffer = lib.buffers[key]
		if not buffer then
			buffer = { parts = {}, got = 0, at = GetTime() }
			lib.buffers[key] = buffer
		end
		if not buffer.parts[index] then
			buffer.parts[index] = chunk or ""
			buffer.got = buffer.got + 1
		end
		if buffer.got < count then
			return
		end
		lib.buffers[key] = nil
		payload = table.concat(buffer.parts, "", 1, count)
	end
	record({ dir = "in", module = module, kind = kind, bytes = #payload, parts = count, channel = distribution, who = sender })
	local ok, err = pcall(handler, payload, kind, sender, distribution, session)
	if not ok and geterrorhandler then
		geterrorhandler()(err)
	end
end

if not lib.frame then
	lib.frame = CreateFrame("Frame")
	lib.frame:RegisterEvent("CHAT_MSG_ADDON")
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	end
end

lib.frame:SetScript("OnEvent", function(_, _, prefix, text, distribution, sender)
	if prefix == PREFIX then
		receive(text, distribution, sender)
	end
end)

local sinceRefill, sinceSweep = 0, 0
lib.frame:SetScript("OnUpdate", function(_, elapsed)
	sinceRefill = sinceRefill + elapsed
	if sinceRefill >= 1 / REFILL then
		sinceRefill = 0
		lib.tokens = math.min(BURST, lib.tokens + 1)
	end
	if wait > 0 then
		wait = math.max(0, wait - elapsed)
	end
	if lib.queue[1] then
		lib.Pump()
	end
	sinceSweep = sinceSweep + elapsed
	if sinceSweep > 10 then
		sinceSweep = 0
		local now = GetTime()
		for key, buffer in pairs(lib.buffers) do
			if now - buffer.at > REASSEMBLY_SECONDS then
				lib.buffers[key] = nil
			end
		end
	end
end)
