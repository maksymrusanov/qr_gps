-- qr_gps.lua - GPS position as a Google Plus Code + QR code for Google Maps
-- EdgeTX telemetry script for 128x64 B&W radios (RadioMaster Pocket, Zorro, TX12, ...)
--
-- Shows the model's last known GPS position as an 11-character Plus Code
-- (Open Location Code) and a scannable QR code linking to Google Maps:
--   https://maps.google.com/?q=8FW4V75V%2B8QX
-- Scan it with a phone to open the spot in Google Maps and find a lost model.
--
-- Self-contained: includes a tiny QR encoder (version 3, 29x29, EC level M,
-- byte mode, automatic mask selection). Written for the restricted
-- Lua of B&W EdgeTX radios: no `table` library, no string methods, and
-- 32-bit numbers on EdgeTX 2.11+, so all math is integer-based.
--
--
-- SPDX-License-Identifier: MIT

-- Plus Code alphabet (no vowels, no look-alike characters)
local map = { [0] = "2", "3", "4", "5", "6", "7", "8", "9", "C", "F", "G", "H", "J", "M", "P", "Q", "R", "V", "W", "X" }

local band, bor, bxor = bit32.band, bit32.bor, bit32.bxor
local rshift, lshift = bit32.rshift, bit32.lshift
local floor = math.floor

local my_gpsId
-- Settings ---------------------------------------------------------------

-- Demo mode: show fixed coordinates instead of GPS (for screenshots/photos).
-- Keep false for real use!
local DEMO = false
local DEMO_LAT, DEMO_LON = 48.858370, 2.294481 -- Eiffel Tower

-- Telemetry sensor name and Google Maps link prefix.
-- The QR uses byte mode, so lowercase and "?" / "=" are fine here.
local SENSOR = "GPS"
local URL = "https://maps.google.com/?q="

-- State --------------------------------------------------------------------

local latitude, longitude = 0.0, 0.0

local hasFix = false
local pluscode = ""
local qr, qrFor = nil, ""

-- Exact integer division of non-negative numbers (Lua 5.2 and 5.3)
local function idiv(a, b)
	return floor((a - a % b) / b)
end

-- Plus Code ----------------------------------------------------------------

-- Degrees -> integer grid units. Whole degrees are split off first so the
-- fractional part keeps its precision even with single-precision floats.
local function toUnits(v, offset, scale)
	local d = floor(v)
	return (d + offset) * scale + floor((v - d) * scale)
end

-- 11-character code: 1/40000 deg latitude x 1/32000 deg longitude (~3x3 m)
local function encode(lat, lon)
	local la = toUnits(lat, 90, 40000)
	if la < 0 then
		la = 0
	elseif la > 7199999 then
		la = 7199999
	end
	local lo = toUnits(lon, 180, 32000) % 11520000
	-- 11th character: 5 rows (latitude) x 4 columns (longitude) grid
	local code = map[(la % 5) * 4 + lo % 4]
	la, lo = idiv(la, 5), idiv(lo, 4)
	-- 5 base-20 digit pairs, least significant first
	for i = 1, 5 do
		code = map[la % 20] .. map[lo % 20] .. code
		la, lo = idiv(la, 20), idiv(lo, 20)
		if i == 1 then
			code = "+" .. code
		end
	end
	return code
end

-- Google Maps link: "+" must be URL-encoded as %2B, otherwise it means a space
local function mapsLink(code)
	return URL .. string.sub(code, 1, 8) .. "%2B" .. string.sub(code, 10)
end

-- QR code ------------------------------------------------------------------

local N, DATA_CW, EC_CW = 29, 44, 26 -- version 3-M: 29x29, 44 data + 26 EC bytes (1 block)
local ALIGN = 22 -- center of the single alignment pattern (version 3)
-- 15-bit format info for EC level M and masks 0..7
local FORMATS = { [0] = 0x5412, 0x5125, 0x5E7C, 0x5B4B, 0x45F9, 0x40CE, 0x4F97, 0x4AA0 }
-- The 8 standard data masks
local MASKS = {
	[0] = function(x, y)
		return (x + y) % 2 == 0
	end,
	function(x, y)
		return y % 2 == 0
	end,
	function(x, y)
		return x % 3 == 0
	end,
	function(x, y)
		return (x + y) % 3 == 0
	end,
	function(x, y)
		return (idiv(x, 3) + idiv(y, 2)) % 2 == 0
	end,
	function(x, y)
		return (x * y) % 2 + (x * y) % 3 == 0
	end,
	function(x, y)
		return ((x * y) % 2 + (x * y) % 3) % 2 == 0
	end,
	function(x, y)
		return ((x + y) % 2 + (x * y) % 3) % 2 == 0
	end,
}

-- GF(256) arithmetic for Reed-Solomon; tables are built once in init
local gfExp, gfLog, gen
local function gfMul(a, b)
	if a == 0 or b == 0 then
		return 0
	end
	return gfExp[(gfLog[a] + gfLog[b]) % 255]
end

local function gfInit()
	gfExp, gfLog = {}, {}
	local x = 1
	for k = 0, 254 do
		gfExp[k] = x
		gfLog[x] = k
		x = x * 2
		if x >= 256 then
			x = bxor(x, 0x11D)
		end
	end
	-- Reed-Solomon generator polynomial
	gen = { 1 }
	for k = 0, EC_CW - 1 do
		local ng = {}
		for j = 1, #gen + 1 do
			local v = gen[j] or 0
			if j > 1 then
				v = bxor(v, gfMul(gen[j - 1], gfExp[k]))
			end
			ng[j] = v
		end
		gen = ng
	end
end

-- Matrix under construction and "function module" flags
local m, fn

local function setF(x, y, dark)
	m[y][x] = dark
	fn[y][x] = true
end

-- Format info (both copies) and the dark module
local function drawFormat(mask)
	local f = FORMATS[mask]
	local function b(k)
		return band(rshift(f, k), 1) == 1
	end
	for k = 0, 5 do
		setF(8, k, b(k))
	end
	setF(8, 7, b(6))
	setF(8, 8, b(7))
	setF(7, 8, b(8))
	for k = 9, 14 do
		setF(14 - k, 8, b(k))
	end
	for k = 0, 7 do
		setF(N - 1 - k, 8, b(k))
	end
	for k = 8, 14 do
		setF(8, N - 15 + k, b(k))
	end
	setF(8, N - 8, true)
end

-- XOR a mask over data modules; applying it twice undoes it
local function applyMask(mask)
	local f = MASKS[mask]
	for y = 0, N - 1 do
		local row, frow = m[y], fn[y]
		for x = 0, N - 1 do
			if not frow[x] and f(x, y) then
				row[x] = not row[x]
			end
		end
	end
end

-- Standard penalty score: lower = easier to scan
local function penalty()
	local p, dark = 0, 0
	for pass = 0, 1 do
		for a = 0, N - 1 do
			local function at(b)
				if b < 0 or b >= N then
					return false
				end
				if pass == 0 then
					return m[a][b]
				else
					return m[b][a]
				end
			end
			-- runs of 5+ same-colored modules
			local run, prev = 0, nil
			for b = 0, N - 1 do
				local c = at(b)
				if pass == 0 and c then
					dark = dark + 1
				end
				if c == prev then
					run = run + 1
					if run == 5 then
						p = p + 3
					elseif run > 5 then
						p = p + 1
					end
				else
					run, prev = 1, c
				end
			end
			-- finder-like pattern 1011101 with 4 light modules on a side
			for s = 0, N - 7 do
				if
					at(s)
					and not at(s + 1)
					and at(s + 2)
					and at(s + 3)
					and at(s + 4)
					and not at(s + 5)
					and at(s + 6)
				then
					if not (at(s - 1) or at(s - 2) or at(s - 3) or at(s - 4)) then
						p = p + 40
					end
					if not (at(s + 7) or at(s + 8) or at(s + 9) or at(s + 10)) then
						p = p + 40
					end
				end
			end
		end
	end
	-- 2x2 blocks of one color
	for y = 0, N - 2 do
		local r1, r2 = m[y], m[y + 1]
		for x = 0, N - 2 do
			local c = r1[x]
			if c == r1[x + 1] and c == r2[x] and c == r2[x + 1] then
				p = p + 3
			end
		end
	end
	-- dark/light balance
	local total = N * N
	local k = idiv(math.abs(dark * 20 - total * 10) + total - 1, total) - 1
	return p + k * 10
end

-- Encode a string in byte mode; returns N rows as N-bit integers or nil
local function makeQR(text)
	local len = #text
	-- 1. bit stream packed straight into bytes
	local buf, nbits = {}, 0
	local function put(v, n)
		for i = n - 1, 0, -1 do
			local idx = rshift(nbits, 3) + 1
			if band(nbits, 7) == 0 then
				buf[idx] = 0
			end
			if band(rshift(v, i), 1) == 1 then
				buf[idx] = bor(buf[idx], lshift(1, 7 - band(nbits, 7)))
			end
			nbits = nbits + 1
		end
	end
	if 12 + len * 8 > DATA_CW * 8 then
		return nil -- text too long for version 3-M (max 42 bytes)
	end
	put(4, 4) -- mode: byte
	put(len, 8) -- character count (8 bits for versions 1-9)
	for i = 1, len do
		put(string.byte(text, i), 8)
	end
	put(0, math.min(4, DATA_CW * 8 - nbits)) -- terminator
	if band(nbits, 7) ~= 0 then
		put(0, 8 - band(nbits, 7))
	end
	local pad = 0xEC -- standard pad bytes
	while #buf < DATA_CW do
		buf[#buf + 1] = pad
		pad = (pad == 0xEC) and 0x11 or 0xEC
	end

	-- 2. Reed-Solomon error correction
	local ec = {}
	for k = 1, EC_CW do
		ec[k] = 0
	end
	for k = 1, DATA_CW do
		local f = bxor(buf[k], ec[1])
		for j = 1, EC_CW - 1 do
			ec[j] = ec[j + 1]
		end
		ec[EC_CW] = 0
		for j = 1, EC_CW do
			ec[j] = bxor(ec[j], gfMul(gen[j + 1], f))
		end
	end
	for k = 1, EC_CW do
		buf[DATA_CW + k] = ec[k]
	end
	ec = nil

	-- 3. function patterns: timing, finders, alignment, format area
	m, fn = {}, {}
	for y = 0, N - 1 do
		m[y] = {}
		fn[y] = {}
	end
	for k = 0, N - 1 do
		setF(6, k, k % 2 == 0)
		setF(k, 6, k % 2 == 0)
	end
	local function finder(cx, cy)
		for dy = -4, 4 do
			for dx = -4, 4 do
				local x, y = cx + dx, cy + dy
				if x >= 0 and x < N and y >= 0 and y < N then
					local d = math.max(math.abs(dx), math.abs(dy))
					setF(x, y, d ~= 2 and d ~= 4)
				end
			end
		end
	end
	finder(3, 3)
	finder(N - 4, 3)
	finder(3, N - 4)
	for dy = -2, 2 do
		for dx = -2, 2 do
			setF(ALIGN + dx, ALIGN + dy, math.max(math.abs(dx), math.abs(dy)) ~= 1)
		end
	end
	drawFormat(0)

	-- 4. data in the standard zigzag order (leftover remainder bits stay light)
	local n, total = 0, #buf * 8
	local right = N - 1
	while right >= 1 do
		if right == 6 then
			right = 5
		end
		local upward = band(right + 1, 2) == 0
		for v = 0, N - 1 do
			for j = 0, 1 do
				local x = right - j
				local y = upward and (N - 1 - v) or v
				if not fn[y][x] then
					local dark = false
					if n < total then
						dark = band(rshift(buf[rshift(n, 3) + 1], 7 - band(n, 7)), 1) == 1
						n = n + 1
					end
					m[y][x] = dark
				end
			end
		end
		right = right - 2
	end
	buf = nil

	-- 5. pick the mask with the lowest penalty
	local best, bestP = 0, nil
	for mask = 0, 7 do
		applyMask(mask)
		drawFormat(mask)
		local p = penalty()
		if not bestP or p < bestP then
			best, bestP = mask, p
		end
		applyMask(mask)
	end
	applyMask(best)
	drawFormat(best)
	-- 6. compact result: one integer per row
	local result = {}
	for y = 0, N - 1 do
		local row, v = m[y], 0
		for x = 0, N - 1 do
			if row[x] then
				v = bor(v, lshift(1, x))
			end
		end
		result[y] = v
	end
	m, fn = nil, nil
	return result
end

-- EdgeTX -------------------------------------------------------------------

local function init_func()
	local f = getFieldInfo(SENSOR)
	my_gpsId = f and f.id or nil
	gfInit()
end

local function bg_func()
	if DEMO then
		latitude, longitude, hasFix = DEMO_LAT, DEMO_LON, true
		return
	end
	if not my_gpsId then
		return
	end
	local gps = getValue(my_gpsId)
	if type(gps) == "table" then
		latitude, longitude = gps.lat, gps.lon
		hasFix = true
	end
end

local function run_func(event)
	lcd.clear()
	if not my_gpsId and not DEMO then
		lcd.drawText(2, 2, "No GPS sensor", SMLSIZE)
		lcd.drawText(2, 12, "Discover sensors first", SMLSIZE)
		return 0
	end
	if not hasFix then
		lcd.drawText(2, 2, "Waiting for GPS fix...", SMLSIZE)
		return 0
	end

	pluscode = encode(latitude, longitude)
	-- rebuild the QR only when the code changes
	if pluscode ~= qrFor then
		qr = nil
		collectgarbage()
		qr = makeQR(mapsLink(pluscode))
		qrFor = pluscode
		collectgarbage()
	end

	local tx = 2
	if qr then
		-- 29 modules: 2 px each on a 64 px screen (58 px), small quiet zone
		local s = math.max(1, idiv(LCD_H, N + 2))
		local x0 = s
		local y0 = idiv(LCD_H - N * s, 2)
		for y = 0, N - 1 do
			local row = qr[y]
			for x = 0, N - 1 do
				if band(rshift(row, x), 1) == 1 then
					lcd.drawFilledRectangle(x0 + x * s, y0 + y * s, s, s)
				end
			end
		end
		tx = x0 + N * s + s + 1
	end

	lcd.drawText(tx, 2, DEMO and "DEMO code" or "Google Maps", SMLSIZE)
	lcd.drawText(tx, 12, pluscode, SMLSIZE)
	lcd.drawText(tx, 30, string.format("%.6f", latitude), SMLSIZE)
	lcd.drawText(tx, 40, string.format("%.6f", longitude), SMLSIZE)
	return 0
end

return { run = run_func, init = init_func, background = bg_func }
