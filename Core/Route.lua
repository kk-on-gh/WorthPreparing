local ns = WorthPreparing

-- Orders a set of stops to visit. Costs are seconds: Shortest Path Forever's travel estimates
-- when it's installed, else straight-line distance at running speed.
local P = {}
ns.Route = P

local RUN_SPEED = 7 -- yards per second
local OTHER_CONTINENT = 900
local EXACT_LIMIT = 10 -- stops ordered by trying every order; nearest-next above it

local function spfAPI()
	local spf = _G.ShortestPathForever
	return type(spf) == "table" and type(spf.API) == "table" and type(spf.API.Estimate) == "function" and spf.API or nil
end

function P.HasTravelTimes()
	return spfAPI() ~= nil
end

local function spotKey(s)
	return string.format("%d:%.3f:%.3f", s.mapID, s.x, s.y)
end

local worldCache = {}

local function world(s)
	local key = spotKey(s)
	local hit = worldCache[key]
	if hit == nil then
		hit = false
		if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
			local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, s.mapID, CreateVector2D(s.x, s.y))
			if ok and continent and pos then
				hit = { continent, pos.x, pos.y }
			end
		end
		worldCache[key] = hit
	end
	return hit or nil
end

function P.StraightCost(a, b)
	local wa, wb = world(a), world(b)
	if not wa or not wb or wa[1] ~= wb[1] then
		return OTHER_CONTINENT
	end
	local dx, dy = wa[2] - wb[2], wa[3] - wb[3]
	return math.sqrt(dx * dx + dy * dy) / RUN_SPEED
end

-- travel times from SPF, for the whole session; nil until asked
local travel = {}

local function pairKey(a, b)
	return spotKey(a) .. ">" .. spotKey(b)
end

function P.Cost(a, b)
	local known = travel[pairKey(a, b)]
	if known then
		return known
	end
	return P.StraightCost(a, b)
end

function P.PlayerSpot()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
		return nil
	end
	local map = C_Map.GetBestMapForUnit("player")
	local pos = map and C_Map.GetPlayerMapPosition(map, "player")
	if not pos or not pos.x then
		return nil
	end
	return { mapID = map, x = pos.x, y = pos.y }
end

local POW = {}
for i = 1, EXACT_LIMIT + 1 do
	POW[i] = 2 ^ (i - 1)
end

local function has(mask, i)
	return mask % (2 * POW[i]) >= POW[i]
end

-- stops[i].after = index of a stop that must come first; finish = a spot that always comes last
-- returns the order (indices) and its total seconds
local function solve(start, stops, finish, cost)
	local n = #stops
	if n == 0 then
		return {}, 0
	end
	local function from(i)
		return start and cost(start, stops[i].spot) or 0
	end
	local function to(i)
		return finish and cost(stops[i].spot, finish) or 0
	end
	local function free(i, mask)
		local after = stops[i].after
		return not after or has(mask, after)
	end
	local matrix = {}
	for i = 1, n do
		matrix[i] = {}
		for j = 1, n do
			matrix[i][j] = i == j and 0 or cost(stops[i].spot, stops[j].spot)
		end
	end

	if n <= EXACT_LIMIT then
		local best, parent = {}, {}
		for i = 1, n do
			if not stops[i].after then
				local key = POW[i] * 16 + i
				best[key] = from(i)
			end
		end
		local full = 2 ^ n - 1
		for mask = 1, full do
			for last = 1, n do
				local here = best[mask * 16 + last]
				if here then
					for j = 1, n do
						if not has(mask, j) and free(j, mask) then
							local nextMask = mask + POW[j]
							local key = nextMask * 16 + j
							local value = here + matrix[last][j]
							if not best[key] or value < best[key] then
								best[key], parent[key] = value, last
							end
						end
					end
				end
			end
		end
		local total, last
		for i = 1, n do
			local here = best[full * 16 + i]
			if here then
				here = here + to(i)
				if not total or here < total then
					total, last = here, i
				end
			end
		end
		if last then
			local order, mask = {}, full
			while last do
				table.insert(order, 1, last)
				local previous = parent[mask * 16 + last]
				mask = mask - POW[last]
				last = previous
			end
			return order, total
		end
	end

	-- nearest-next, keeping chain order
	local order, done, total = {}, {}, 0
	local current
	for _ = 1, n do
		local pick, pickCost
		for j = 1, n do
			if not done[j] and (not stops[j].after or done[stops[j].after]) then
				local c = current and matrix[current][j] or from(j)
				if not pick or c < pickCost then
					pick, pickCost = j, c
				end
			end
		end
		if not pick then
			break
		end
		done[pick], current = true, pick
		order[#order + 1] = pick
		total = total + pickCost
	end
	return order, total + (current and to(current) or 0)
end

-- order now from what's known (straight lines, plus any travel times already fetched)
function P.Order(start, stops, finish)
	return solve(start, stops, finish, P.Cost)
end

-- fetch SPF travel times for every leg, one uncached estimate per frame as SPF asks; then onDone()
local job

function P.FetchTravelTimes(start, stops, finish, onDone)
	local api = spfAPI()
	if job then
		job.cancelled = true
		job = nil
	end
	if not api then
		return false
	end
	local spots = {}
	for _, stop in ipairs(stops) do
		spots[#spots + 1] = stop.spot
	end
	local queue = {}
	local function want(a, b)
		if a and b and not travel[pairKey(a, b)] then
			queue[#queue + 1] = { a, b }
		end
	end
	for _, s in ipairs(spots) do
		want(start, s)
		want(s, finish)
		for _, t in ipairs(spots) do
			if s ~= t then
				want(s, t)
			end
		end
	end
	if #queue == 0 then
		onDone()
		return true
	end
	local this = { cancelled = false }
	job = this
	local index = 1
	local function step()
		if this.cancelled then
			return
		end
		local item = queue[index]
		if not item then
			job = nil
			onDone()
			return
		end
		index = index + 1
		local a, b = item[1], item[2]
		if not travel[pairKey(a, b)] then
			local ok, seconds = pcall(api.Estimate, a.mapID, a.x, a.y, b.mapID, b.x, b.y)
			if ok and type(seconds) == "number" then
				travel[pairKey(a, b)] = seconds
			end
		end
		C_Timer.After(0, step)
	end
	step()
	return true
end

function P.CancelFetch()
	if job then
		job.cancelled = true
		job = nil
	end
end

function P.Fetching()
	return job ~= nil
end
