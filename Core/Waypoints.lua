local ns = WorthPreparing

-- One waypoint at a time, through whichever navigation addon is around.
-- spot: { mapID, x, y (0-1), label }
local W = {}
ns.Waypoints = W

local OWNER = "WorthPreparing"

local current -- { backend, spot, uid }

local function spfAPI()
	local spf = _G.ShortestPathForever
	return type(spf) == "table" and type(spf.API) == "table" and type(spf.API.Navigate) == "function" and spf.API or nil
end

local function hasTomTom()
	return type(_G.TomTom) == "table" and type(_G.TomTom.AddWaypoint) == "function"
end

W.BACKENDS = {
	{ value = "auto", text = "Automatic" },
	{ value = "spf", text = "Shortest Path Forever" },
	{ value = "tomtom", text = "TomTom" },
	{ value = "blizzard", text = "Game waypoint" },
	{ value = "off", text = "Off" },
}

function W.Available(backend)
	if backend == "spf" then
		return spfAPI() ~= nil
	elseif backend == "tomtom" then
		return hasTomTom()
	elseif backend == "blizzard" then
		return C_Map ~= nil and C_Map.SetUserWaypoint ~= nil
	end
	return backend == "auto" or backend == "off"
end

local function order()
	local pick = ns.GetSettings().waypoints
	if pick == "off" then
		return {}
	elseif pick == "auto" or not W.Available(pick) then
		return { "spf", "tomtom", "blizzard" }
	end
	return { pick, "blizzard" }
end

local setters, clearers = {}, {}

function setters.spf(spot, title)
	local api = spfAPI()
	if not api then
		return false
	end
	local ok, started = pcall(api.Navigate, OWNER, spot.mapID, spot.x, spot.y, title)
	return ok and started == true
end

function clearers.spf()
	local api = spfAPI()
	if api and api.Cancel then
		pcall(api.Cancel, OWNER)
	end
end

function setters.tomtom(spot, title)
	if not hasTomTom() then
		return false
	end
	local ok, uid = pcall(TomTom.AddWaypoint, TomTom, spot.mapID, spot.x, spot.y, {
		title = title, from = "Worth Preparing", persistent = false, minimap = true, world = true, crazy = true,
	})
	return ok and uid ~= nil, uid
end

function clearers.tomtom(entry)
	if entry.uid and hasTomTom() then
		pcall(TomTom.RemoveWaypoint, TomTom, entry.uid)
	end
end

function setters.blizzard(spot)
	if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then
		return false
	end
	if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(spot.mapID) then
		return false
	end
	local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(spot.mapID, spot.x, spot.y))
	if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	end
	return ok
end

-- only our own pin: the player may have set another since
function clearers.blizzard(entry)
	if not (C_Map and C_Map.GetUserWaypoint and C_Map.ClearUserWaypoint) then
		return
	end
	local point = C_Map.GetUserWaypoint()
	if point and point.uiMapID == entry.spot.mapID and point.position
		and math.abs(point.position.x - entry.spot.x) < 0.0005 and math.abs(point.position.y - entry.spot.y) < 0.0005 then
		C_Map.ClearUserWaypoint()
	end
end

function W.Clear()
	if current then
		local clear = clearers[current.backend]
		if clear then
			clear(current)
		end
		current = nil
	end
end

local function sameSpot(a, b)
	return a and b and a.mapID == b.mapID and math.abs(a.x - b.x) < 0.0005 and math.abs(a.y - b.y) < 0.0005
end

-- returns the backend used, or nil
function W.Set(spot, title)
	if not spot then
		W.Clear()
		return nil
	end
	if current and sameSpot(current.spot, spot) then
		return current.backend
	end
	W.Clear()
	for _, backend in ipairs(order()) do
		local ok, uid = setters[backend](spot, title)
		if ok then
			current = { backend = backend, spot = spot, uid = uid }
			return backend
		end
	end
	return nil
end

local SPF_KINDS = { pickup = "pickup", turnin = "turnin", objective = "objective", entrance = "dungeon" }

-- the whole trip: SPF takes every stop (its tracker shows "Stop 2 of 6"); the others get the first
-- stops: { { spot, title, questID?, arrive? } }; arrive lets SPF move on by itself on arrival
function W.SetRoute(stops)
	if not stops or not stops[1] then
		W.Clear()
		return nil
	end
	local parts = {}
	for i, stop in ipairs(stops) do
		parts[i] = string.format("%d:%.4f:%.4f:%s", stop.spot.mapID, stop.spot.x, stop.spot.y, stop.title or "")
	end
	local signature = table.concat(parts, "|")
	if current and current.signature == signature then
		return current.backend
	end
	for _, backend in ipairs(order()) do
		if backend == "spf" then
			local api = spfAPI()
			if api and api.NavigateRoute then
				local list = {}
				for i = 1, math.min(#stops, 64) do
					local stop = stops[i]
					list[i] = {
						map = stop.spot.mapID, x = stop.spot.x, y = stop.spot.y, title = stop.title,
						kind = SPF_KINDS[stop.spot.kind], questID = stop.questID, hold = not stop.arrive,
					}
				end
				if current and current.backend ~= "spf" then
					W.Clear()
				end
				local ok, started = pcall(api.NavigateRoute, OWNER, list)
				if ok and started == true then
					current = { backend = "spf", spot = stops[1].spot, signature = signature }
					return "spf"
				end
			end
		elseif current and current.backend == backend and sameSpot(current.spot, stops[1].spot) then
			current.signature = signature
			return backend
		else
			if current then
				W.Clear()
			end
			local ok, uid = setters[backend](stops[1].spot, stops[1].title)
			if ok then
				current = { backend = backend, spot = stops[1].spot, uid = uid, signature = signature }
				return backend
			end
		end
	end
	return nil
end

function W.Current()
	return current and current.spot, current and current.backend
end

function W.BackendLabel(backend)
	for _, option in ipairs(W.BACKENDS) do
		if option.value == backend then
			return option.text
		end
	end
	return tostring(backend)
end

-- yards between the player and a spot, nil across continents or when unknown
function W.Distance(spot)
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos) then
		return nil
	end
	local map = C_Map.GetBestMapForUnit("player")
	local pos = map and C_Map.GetPlayerMapPosition(map, "player")
	if not pos then
		return nil
	end
	local okA, contA, worldA = pcall(C_Map.GetWorldPosFromMapPos, map, pos)
	local okB, contB, worldB = pcall(C_Map.GetWorldPosFromMapPos, spot.mapID, CreateVector2D(spot.x, spot.y))
	if not (okA and okB and worldA and worldB) or contA ~= contB then
		return nil
	end
	local dx, dy = worldA.x - worldB.x, worldA.y - worldB.y
	return math.sqrt(dx * dx + dy * dy)
end

function W.ZoneName(spot)
	local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(spot.mapID)
	return info and info.name
end

-- a pulsing ring on the world map at one spot; stays the same size as the map zooms
local marker

-- OpenMap (one stitched map of every zone) moves its own view; its public API, when it's showing
local function openMap()
	local api = _G.OpenMapAPI
	if type(api) == "table" and api.IsStitched and api.WorldFromMap and api.MapFromWorld and api.IsStitched() then
		return api
	end
end

local function showMarker(spot)
	local map = WorldMapFrame
	local canvas = map and map.GetCanvas and map:GetCanvas()
	if not canvas then
		return
	end
	if not marker then
		-- a one-off look: gone when the map closes (its own OnUpdate stops running once the map hides)
		map:HookScript("OnHide", function()
			if marker then
				marker:Hide()
			end
		end)
		marker = CreateFrame("Frame", nil, canvas)
		marker:SetSize(32, 32)
		marker:SetFrameStrata("HIGH")
		local ring = marker:CreateTexture(nil, "OVERLAY")
		ring:SetAllPoints()
		ring:SetTexture("Interface\\AddOns\\" .. ns.name .. "\\Media\\Circle.png")
		ring:SetVertexColor(1, 0.82, 0.2, 0.55)
		local dot = marker:CreateTexture(nil, "OVERLAY", nil, 1)
		dot:SetSize(10, 10)
		dot:SetPoint("CENTER")
		dot:SetTexture("Interface\\AddOns\\" .. ns.name .. "\\Media\\Circle.png")
		dot:SetVertexColor(1, 0.9, 0.3, 1)
		marker.ring = ring
		local t = 0
		marker:SetScript("OnUpdate", function(self, elapsed)
			-- gone once the map closes or shows somewhere else
			if not map:IsShown() then
				self:Hide()
				return
			end
			-- where it sits on the canvas: on OpenMap, measured from whichever map is underneath now
			local cx, cy = self.x, self.y
			local stitched = openMap()
			if stitched and self.u then
				local host = map.GetMapID and map:GetMapID()
				cx, cy = nil, nil
				if host then
					cx, cy = stitched.MapFromWorld(host, self.u, self.v)
				end
				if not cx then
					self:SetAlpha(0)
					return
				end
				self:SetAlpha(1)
			elseif map.GetMapID and map:GetMapID() ~= self.mapID then
				self:Hide()
				return
			end
			t = t + elapsed
			local pulse = 0.5 + 0.5 * math.sin(t * 4)
			self.ring:SetAlpha(0.35 + 0.5 * pulse)
			local scale = map.GetCanvasScale and map:GetCanvasScale() or 1
			if scale and scale > 0 then
				self:SetScale(1 / scale)
			end
			local w, h = canvas:GetSize()
			local s = self:GetScale()
			self:ClearAllPoints()
			self:SetPoint("CENTER", canvas, "TOPLEFT", cx * w / s, -cy * h / s)
		end)
	end
	marker:SetParent(canvas)
	marker.mapID, marker.x, marker.y = spot.mapID, spot.x, spot.y
	local stitched = openMap()
	marker.u, marker.v = nil, nil
	if stitched then
		marker.u, marker.v = stitched.WorldFromMap(spot.mapID, spot.x, spot.y)
	end
	marker:SetAlpha(1)
	marker:Show()
end

-- the world map, zoomed in on a spot and marked
function W.OpenMap(spot)
	if OpenWorldMap then
		OpenWorldMap(spot.mapID)
	elseif WorldMapFrame then
		ShowUIPanel(WorldMapFrame)
		WorldMapFrame:SetMapID(spot.mapID)
	end
	if ns.KeepBehindMap then
		ns.KeepBehindMap()
	end
	if not (spot.x and spot.y) then
		return
	end
	-- a moment later: the map needs its size, and OpenMap settles on the zone first
	C_Timer.After(0.1, function()
		local map = WorldMapFrame
		if not (map and map:IsShown()) then
			return
		end
		local stitched = openMap()
		local u, v
		if stitched then
			u, v = stitched.WorldFromMap(spot.mapID, spot.x, spot.y)
		end
		if u and stitched.ShowWorld then
			-- closer than you were, about twice the zoom
			local _, _, now = stitched.GetView()
			pcall(stitched.ShowWorld, u, v, math.min(48, math.max(16, (now or 8) * 2)))
		elseif map.PanAndZoomTo then
			pcall(map.PanAndZoomTo, map, spot.x, spot.y)
		end
		pcall(showMarker, spot)
	end)
end
