local Players, RS, CoreGui, RunService = game:GetService("Players"), game:GetService("ReplicatedStorage"), game:GetService("CoreGui"), game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local isEnabled, isMinimized, skillAnyWave = false, false, true
local preBlastMode = false -- false = PAS LEDAKAN (0.02s), true = SEBELUM LEDAKAN (0.28s)
local place1AfterImmuneMode = false -- false = HP < 70%, true = darah tidak full setelah immune Place(3)
local currentWave, lastHP, lastMaxHP, lastDiamond, connections = 0, nil, nil, nil, {}
local triggerCount3, triggerCount1 = 0, 0

local PLACE3_COOLDOWN = 6.2 -- batas aman agar tidak memicu info masih CD dari server
local IMMUNE_DURATION = 4.0
local PLACE1_MIN_INTERVAL = 0
local LEAD_PAS_LEDAKAN = 0.02
local LEAD_SEBELUM_LEDAKAN = 0.28
local HP_PLACE1_THRESHOLD = 70 -- aktif saat darah di bawah 70% (Mode 1)

local lastPlace3FireClock = -math.huge
local lastPlace1FireClock = -math.huge
local sessionId, activeSessionId, sessionZoneCount = 0, 0, 0
local sessionStartClock, sessionFirstDelay, sessionMaxDelay = 0, 1.1, 1.1
local sessionFirstBlastClock = 0
local sessionFiredPlace3, sessionEndClock = false, 0
local place3Dispatching = false

local immuneCurrentlyActive = false
local immuneEndedClock = nil
local immuneStatusTag = "WAIT"

local function getCurrentPreBlastLead()
	return preBlastMode and LEAD_SEBELUM_LEDAKAN or LEAD_PAS_LEDAKAN
end

local function getSafeGuiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then return hui end
	end
	local okCore = pcall(function()
		local f = Instance.new("Folder")
		f.Name = "_probe"
		f.Parent = CoreGui
		f:Destroy()
	end)
	return okCore and CoreGui or PlayerGui
end

local guiParent = getSafeGuiParent()
for _, p in ipairs({ CoreGui, PlayerGui, guiParent }) do
	local old = p and p:FindFirstChild("CombinedWaveAutoPlaceUI")
	if old then pcall(function() old:Destroy() end) end
end

local function makeCorner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
	return inst
end

local function makeLabel(parent, size, pos, bg, color, text, ts, font, align)
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = bg and 0 or 1
	if bg then lbl.BackgroundColor3 = bg end
	lbl.TextColor3 = color
	lbl.Text = tostring(text)
	lbl.TextSize = ts
	lbl.Font = font or Enum.Font.Gotham
	lbl.TextXAlignment = align or Enum.TextXAlignment.Center
	lbl.ZIndex = 5
	lbl.Parent = parent
	return bg and makeCorner(lbl, 5) or lbl
end

local function makeBtn(parent, size, pos, bg, text, ts)
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bg
	btn.Text = tostring(text)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextSize = ts
	btn.Font = Enum.Font.GothamBold
	btn.ZIndex = 6
	btn.Parent = parent
	return makeCorner(btn, 6)
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CombinedWaveAutoPlaceUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 1005
ScreenGui.Parent = guiParent

local fullSize, miniSize = UDim2.new(0, 295, 0, 304), UDim2.new(0, 295, 0, 30)
local MainFrame = Instance.new("Frame")
MainFrame.Size = fullSize
MainFrame.Position = UDim2.new(0.5, -147, 0.5, -152)
MainFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.ZIndex = 2
MainFrame.Parent = ScreenGui
makeCorner(MainFrame, 8)

makeLabel(MainFrame, UDim2.new(1, -60, 0, 28), UDim2.new(0, 10, 0, 0), nil, Color3.fromRGB(255, 255, 255), "Wave & Auto Place Controller", 13, Enum.Font.GothamBold, Enum.TextXAlignment.Left)
local MiniBtn = makeBtn(MainFrame, UDim2.new(0, 22, 0, 22), UDim2.new(1, -50, 0, 3), Color3.fromRGB(65, 75, 95), "-", 13)
local CloseBtn = makeBtn(MainFrame, UDim2.new(0, 22, 0, 22), UDim2.new(1, -26, 0, 3), Color3.fromRGB(185, 55, 55), "X", 11)

local BodyFrame = Instance.new("Frame")
BodyFrame.Size = UDim2.new(1, 0, 1, -28)
BodyFrame.Position = UDim2.new(0, 0, 0, 28)
BodyFrame.BackgroundTransparency = 1
BodyFrame.ZIndex = 3
BodyFrame.Parent = MainFrame

local WaveLabel = makeLabel(BodyFrame, UDim2.new(0.92, 0, 0, 19), UDim2.new(0.04, 0, 0.012, 0), Color3.fromRGB(20, 20, 25), Color3.fromRGB(255, 215, 80), "WAVE: -", 11, Enum.Font.GothamBold)
local DiamondLabel = makeLabel(BodyFrame, UDim2.new(0.92, 0, 0, 19), UDim2.new(0.04, 0, 0.092, 0), Color3.fromRGB(16, 32, 38), Color3.fromRGB(115, 240, 220), "Diamond: - (+0)", 11, Enum.Font.GothamBold)
local ZombieTimeLabel = makeLabel(BodyFrame, UDim2.new(0.92, 0, 0, 16), UDim2.new(0.04, 0, 0.172, 0), nil, Color3.fromRGB(160, 215, 255), "Zombie: - | Waktu: -", 11)
local HpInfoLabel = makeLabel(BodyFrame, UDim2.new(0.92, 0, 0, 16), UDim2.new(0.04, 0, 0.242, 0), nil, Color3.fromRGB(150, 235, 165), "HP: Mencari HpBar...", 11, Enum.Font.GothamSemibold)
local CountLabel = makeLabel(BodyFrame, UDim2.new(0.92, 0, 0, 16), UDim2.new(0.04, 0, 0.312, 0), nil, Color3.fromRGB(210, 210, 220), "P3:0x P1:0x | <70% | Imm:WAIT", 11)
local P1ModeBtn = makeBtn(BodyFrame, UDim2.new(0.92, 0, 0, 23), UDim2.new(0.04, 0, 0.39, 0), Color3.fromRGB(50, 125, 110), "Place(1) Mode: HP <70%", 11)
local P3TimingBtn = makeBtn(BodyFrame, UDim2.new(0.92, 0, 0, 23), UDim2.new(0.04, 0, 0.49, 0), Color3.fromRGB(65, 115, 145), "Place(3) Timing: PAS LEDAKAN", 11)
local SkillModeBtn = makeBtn(BodyFrame, UDim2.new(0.92, 0, 0, 23), UDim2.new(0.04, 0, 0.59, 0), Color3.fromRGB(55, 95, 155), "Frost Zone -> Place(3): ALL WAVE", 11)
local ToggleButton = makeBtn(BodyFrame, UDim2.new(0.92, 0, 0, 32), UDim2.new(0.04, 0, 0.71, 0), Color3.fromRGB(190, 55, 55), "Auto Place: OFF", 13)

MiniBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	BodyFrame.Visible = not isMinimized
	MainFrame.Size = isMinimized and miniSize or fullSize
	MiniBtn.Text = isMinimized and "+" or "-"
end)

local function parseCompactNumber(raw)
	if typeof(raw) ~= "string" then return nil end
	local cleaned = string.gsub(string.gsub(raw, ",", ""), "%s+", "")
	local numPart, suffix = string.match(cleaned, "^([%+%-]?%d+%.?%d*)([kKmMbB]?)$")
	local n = tonumber(numPart)
	if not n then return nil end
	local s = string.lower(suffix or "")
	if s == "k" then return n * 1000 end
	if s == "m" then return n * 1000000 end
	if s == "b" then return n * 1000000000 end
	return n
end

local function parseNumber(str)
	if typeof(str) ~= "string" then return nil end
	local cleaned = string.gsub(str, "[,%s]", "")
	return tonumber(cleaned) or tonumber(string.match(cleaned, "^[%+%-]?%d+%.?%d*$"))
end

local function updateDiamondDisplay(rawText)
	local val = parseNumber(tostring(rawText or ""))
	if val == nil then
		DiamondLabel.Text = "Diamond: -"
		return
	end
	if typeof(lastDiamond) == "number" and val ~= lastDiamond then
		local diff = val - lastDiamond
		DiamondLabel.Text = string.format("Diamond: %s (%+d)", tostring(val), diff)
		DiamondLabel.TextColor3 = diff >= 0 and Color3.fromRGB(115, 240, 220) or Color3.fromRGB(245, 130, 130)
	else
		DiamondLabel.Text = string.format("Diamond: %s", tostring(val))
		DiamondLabel.TextColor3 = Color3.fromRGB(115, 240, 220)
	end
	lastDiamond = val
end

local function updateCountDisplay()
	local p1Tag = place1AfterImmuneMode and "POST-IMM" or string.format("<%d%%", HP_PLACE1_THRESHOLD)
	CountLabel.Text = string.format("P3:%dx P1:%dx | %s | Imm:%s", triggerCount3, triggerCount1, p1Tag, immuneStatusTag)
end

local function refreshPlace1ModeButtonUI()
	if place1AfterImmuneMode then
		P1ModeBtn.BackgroundColor3 = Color3.fromRGB(145, 95, 45)
		P1ModeBtn.Text = "Place(1) Mode: <FULL AFTER IMMUNE"
	else
		P1ModeBtn.BackgroundColor3 = Color3.fromRGB(50, 125, 110)
		P1ModeBtn.Text = string.format("Place(1) Mode: HP <%d%%", HP_PLACE1_THRESHOLD)
	end
	updateCountDisplay()
end

local function refreshTimingButtonUI()
	if preBlastMode then
		P3TimingBtn.BackgroundColor3 = Color3.fromRGB(120, 80, 150)
		P3TimingBtn.Text = "Place(3) Timing: SEBELUM LEDAKAN"
	else
		P3TimingBtn.BackgroundColor3 = Color3.fromRGB(65, 115, 145)
		P3TimingBtn.Text = "Place(3) Timing: PAS LEDAKAN"
	end
	updateCountDisplay()
end

P1ModeBtn.MouseButton1Click:Connect(function()
	place1AfterImmuneMode = not place1AfterImmuneMode
	refreshPlace1ModeButtonUI()
end)

P3TimingBtn.MouseButton1Click:Connect(function()
	preBlastMode = not preBlastMode
	refreshTimingButtonUI()
end)

SkillModeBtn.MouseButton1Click:Connect(function()
	skillAnyWave = not skillAnyWave
	SkillModeBtn.BackgroundColor3 = skillAnyWave and Color3.fromRGB(55, 95, 155) or Color3.fromRGB(125, 85, 35)
	SkillModeBtn.Text = skillAnyWave and "Frost Zone -> Place(3): ALL WAVE" or "Frost Zone -> Place(3): WAVE 100+"
end)

ToggleButton.MouseButton1Click:Connect(function()
	isEnabled = not isEnabled
	ToggleButton.BackgroundColor3 = isEnabled and Color3.fromRGB(50, 175, 85) or Color3.fromRGB(190, 55, 55)
	ToggleButton.Text = isEnabled and "Auto Place: ON" or "Auto Place: OFF"
end)

local function isImmuneKeyword(nameStr)
	if typeof(nameStr) ~= "string" or nameStr == "" then return false end
	local low = string.lower(nameStr)
	return string.find(low, "immun", 1, true) ~= nil
		or string.find(low, "invuln", 1, true) ~= nil
		or string.find(low, "frostshield", 1, true) ~= nil
		or string.find(low, "place3", 1, true) ~= nil
end

local function scanInstanceForImmune(root)
	if not root then return false end
	for attrName, attrVal in pairs(root:GetAttributes()) do
		if isImmuneKeyword(attrName) then
			if typeof(attrVal) == "boolean" and attrVal then return true end
			if typeof(attrVal) == "number" and attrVal > 0 then return true end
			if typeof(attrVal) == "string" and attrVal ~= "" and string.lower(attrVal) ~= "false" and string.lower(attrVal) ~= "none" then
				return true
			end
		end
	end
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("ForceField") then
			return true
		end
		if isImmuneKeyword(desc.Name) then
			if desc:IsA("BoolValue") and desc.Value then return true end
			if desc:IsA("NumberValue") or desc:IsA("IntValue") then
				if desc.Value > 0 then return true end
			elseif desc:IsA("StringValue") then
				if desc.Value ~= "" and string.lower(desc.Value) ~= "false" and string.lower(desc.Value) ~= "none" then
					return true
				end
			elseif desc:IsA("GuiObject") then
				if desc.Visible then return true end
			else
				return true
			end
		end
	end
	return false
end

local function updateImmuneDetector(nowClock)
	if lastPlace3FireClock == -math.huge then
		immuneCurrentlyActive = false
		immuneStatusTag = "WAIT"
		return
	end

	local detectedNow = scanInstanceForImmune(LocalPlayer.Character) or scanInstanceForImmune(PlayerGui)

	if detectedNow then
		immuneEndedClock = nil
		immuneCurrentlyActive = true
		immuneStatusTag = "ACT"
		return
	end

	if immuneCurrentlyActive then
		immuneCurrentlyActive = false
		immuneEndedClock = nowClock
		immuneStatusTag = "DONE"
		updateCountDisplay()
		return
	end

	if immuneEndedClock ~= nil then
		immuneStatusTag = "DONE"
		return
	end

	if (nowClock - lastPlace3FireClock) >= IMMUNE_DURATION then
		immuneStatusTag = "DONE"
	else
		immuneStatusTag = "PROG"
	end
end

local function isAfterPlace3ImmuneExpired(nowClock)
	if lastPlace3FireClock == -math.huge then
		return false
	end
	updateImmuneDetector(nowClock)
	if immuneCurrentlyActive then
		return false
	end
	if immuneEndedClock ~= nil then
		return nowClock >= immuneEndedClock
	end
	return (nowClock - lastPlace3FireClock) >= IMMUNE_DURATION
end

local function meetsHpConditionForPlace1(currentHP, maxHP, nowClock)
	if typeof(currentHP) ~= "number" or typeof(maxHP) ~= "number" then return false end
	if currentHP <= 0 or maxHP <= 0 then return false end

	if place1AfterImmuneMode then
		if not isAfterPlace3ImmuneExpired(nowClock) then return false end
		return currentHP < maxHP
	end

	return ((currentHP / maxHP) * 100) < HP_PLACE1_THRESHOLD
end

local function shouldTriggerPlace1(currentHP, maxHP, nowClock)
	if not isEnabled then return false end
	if not meetsHpConditionForPlace1(currentHP, maxHP, nowClock) then return false end
	if PLACE1_MIN_INTERVAL > 0 and (nowClock - lastPlace1FireClock) < PLACE1_MIN_INTERVAL then return false end
	return true
end

local function isPlace3Ready(nowClock)
	return (nowClock - lastPlace3FireClock) >= PLACE3_COOLDOWN
end

local function canTriggerFrostZone()
	return isEnabled and (skillAnyWave or currentWave >= 100)
end

local function firePlaceEvent(slotNumber)
	local remotes = RS:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild("Request")
	if not event then return false end
	event:FireServer("Place", slotNumber)
	if slotNumber == 3 then
		triggerCount3 += 1
		immuneCurrentlyActive = false
		immuneEndedClock = nil
		immuneStatusTag = "PROG"
	elseif slotNumber == 1 then
		triggerCount1 += 1
		lastPlace1FireClock = os.clock()
	end
	updateCountDisplay()
	return true
end

local function triggerPlace3Once()
	local now = os.clock()
	if place3Dispatching or not canTriggerFrostZone() or sessionFiredPlace3 or not isPlace3Ready(now) then
		return false
	end
	place3Dispatching = true
	sessionFiredPlace3 = true
	lastPlace3FireClock = now
	if not firePlaceEvent(3) then
		sessionFiredPlace3 = false
		place3Dispatching = false
		return false
	end
	-- Tahan jendela sesi minimal selama masa immune/cooldown awal agar gelombang yang sama tidak memicu ulang
	sessionEndClock = math.max(sessionEndClock, now + IMMUNE_DURATION)
	place3Dispatching = false
	return true
end

local function isFrostZoneColor(c)
	if typeof(c) ~= "Color3" then return true end
	return math.abs(math.floor(c.R * 255 + 0.5) - 150) <= 25
		and math.abs(math.floor(c.G * 255 + 0.5) - 210) <= 25
		and math.abs(math.floor(c.B * 255 + 0.5) - 255) <= 25
end

local function schedulePreBlastPlace3(mySessionId, targetBlastClock)
	sessionFirstBlastClock = targetBlastClock
	local lead = getCurrentPreBlastLead()
	local minFireClock = sessionStartClock + 0.015
	local fireAt = math.max(minFireClock, targetBlastClock - lead)
	local waitSec = math.max(0, fireAt - os.clock())
	task.delay(waitSec, function()
		if mySessionId ~= activeSessionId or sessionFiredPlace3 or place3Dispatching or not canTriggerFrostZone() then
			return
		end
		local execNow = os.clock()
		if execNow <= (sessionFirstBlastClock + 0.18) and isPlace3Ready(execNow) then
			triggerPlace3Once()
		end
	end)
end

local function startSession(now, zoneDelay)
	sessionId += 1
	activeSessionId, sessionStartClock = sessionId, now
	sessionZoneCount, sessionFirstDelay, sessionMaxDelay = 1, zoneDelay, zoneDelay
	sessionFirstBlastClock = now + zoneDelay
	sessionFiredPlace3 = false
	sessionEndClock = now + zoneDelay + 0.6
	schedulePreBlastPlace3(activeSessionId, now + zoneDelay)
end

local function onFrostZoneCast(payload)
	if not canTriggerFrostZone() then return end
	local now = os.clock()
	local zoneDelay = tonumber(payload.delay) or 1.1
	if zoneDelay <= 0.12 then zoneDelay = 0.25 end
	local blastClock = now + zoneDelay

	-- Jika Place(3) sudah menembak dalam sesi ini atau masih belum lepas cooldown, jangan mulai pemicu baru
	if sessionFiredPlace3 and now <= sessionEndClock then
		return
	end
	if not isPlace3Ready(now) then
		return
	end

	if activeSessionId ~= 0 and now <= (sessionEndClock + 0.5) then
		sessionZoneCount += 1
		if zoneDelay > sessionMaxDelay then sessionMaxDelay = zoneDelay end
		if (blastClock + 0.6) > sessionEndClock then sessionEndClock = blastClock + 0.6 end
		if not sessionFiredPlace3 and blastClock < sessionFirstBlastClock then
			sessionFirstDelay = zoneDelay
			schedulePreBlastPlace3(activeSessionId, blastClock)
		end
		return
	end

	startSession(now, zoneDelay)
end

local function parseHPValues(text)
	if typeof(text) ~= "string" then return nil, nil, nil end
	local curRaw, maxRaw = string.match(text, "^%s*([^/%s]+)%s*/%s*([^/%s]+)%s*$")
	if not curRaw or not maxRaw then
		curRaw, maxRaw = string.match(text, "([%d%.,]+[kKmMbB]?)%s*/%s*([%d%.,]+[kKmMbB]?)")
	end
	local cur, max = parseCompactNumber(curRaw), parseCompactNumber(maxRaw)
	if cur and max and max > 0 then
		return cur, max, (cur / max) * 100
	end
	local pctOnly = string.match(text, "(%d+%.?%d*)%s*%%")
	local p = tonumber(pctOnly)
	if p then
		return p, 100, p
	end
	return nil, nil, nil
end

local function updateWaveDisplay()
	WaveLabel.Text = string.format("WAVE: %d", currentWave)
	updateCountDisplay()
end

local function parseWaveCardText(text)
	if not text or text == "" then return end
	local waveNum = tonumber(string.match(string.upper(text), "WAVE%s*(%d+)"))
	if waveNum then
		if waveNum ~= currentWave then
			currentWave = waveNum
			updateWaveDisplay()
		end
		return
	end
	local zombieCount = string.match(string.lower(text), "(%d+)%s*zombie")
	local timerStr = string.match(text, "(%d%d:%d%d)")
	ZombieTimeLabel.Text = (zombieCount or timerStr)
		and string.format("Zombie: %s | Waktu: %s", zombieCount or "-", timerStr or "-")
		or ("Status: " .. text)
end

local function connectTextProp(inst, fn)
	if inst and inst:IsA("TextLabel") then
		fn(inst.Text)
		table.insert(connections, inst:GetPropertyChangedSignal("Text"):Connect(function() fn(inst.Text) end))
	end
end

local function disconnectAll()
	for _, conn in ipairs(connections) do
		if typeof(conn) == "RBXScriptConnection" then
			pcall(function() conn:Disconnect() end)
		end
	end
	table.clear(connections)
end

local function connectAllHudAndEvents()
	disconnectAll()

	table.insert(connections, RunService.Heartbeat:Connect(function()
		if not ScreenGui.Parent then return end
		local nowClock = os.clock()
		if isEnabled and shouldTriggerPlace1(lastHP, lastMaxHP, nowClock) then
			firePlaceEvent(1)
		elseif lastPlace3FireClock ~= -math.huge then
			local prevTag = immuneStatusTag
			updateImmuneDetector(nowClock)
			if prevTag ~= immuneStatusTag then
				updateCountDisplay()
			end
		end
	end))

	local hud = PlayerGui:FindFirstChild("Hud")
	local hudRoot = hud and hud:FindFirstChild("HudRoot")
	if hudRoot then
		local wallet = hudRoot:FindFirstChild("Wallet")
		connectTextProp(wallet and wallet:FindFirstChild("TextLabel", true), updateDiamondDisplay)
		local waveCard = hudRoot:FindFirstChild("WaveCard")
		connectTextProp(waveCard and waveCard:FindFirstChild("TextLabel"), parseWaveCardText)
		local frame = hudRoot:FindFirstChild("Frame")
		connectTextProp(frame and frame:FindFirstChild("TextLabel"), parseWaveCardText)

		local hpBar = hudRoot:FindFirstChild("HpBar")
		local hpTextLabel = hpBar and hpBar:FindFirstChild("TextLabel", true)
		if hpTextLabel and hpTextLabel:IsA("TextLabel") then
			local cur, max, pct = parseHPValues(hpTextLabel.Text)
			lastHP, lastMaxHP = cur, max
			if cur and max and pct then
				HpInfoLabel.Text = string.format("HP: %.0f/%.0f (%.1f%%)", cur, max, pct)
			else
				HpInfoLabel.Text = "HP: " .. tostring(hpTextLabel.Text)
			end
			table.insert(connections, hpTextLabel:GetPropertyChangedSignal("Text"):Connect(function()
				local currentHP, maxHP, percent = parseHPValues(hpTextLabel.Text)
				lastHP, lastMaxHP = currentHP, maxHP
				if currentHP and maxHP and percent then
					HpInfoLabel.Text = string.format("HP: %.0f/%.0f (%.1f%%)", currentHP, maxHP, percent)
					local nowClock = os.clock()
					if shouldTriggerPlace1(currentHP, maxHP, nowClock) then
						firePlaceEvent(1)
					end
				else
					HpInfoLabel.Text = "HP: " .. tostring(hpTextLabel.Text)
				end
			end))
		end
	end

	local connectedMatchEvents = {}
	for _, obj in ipairs(RS:GetDescendants()) do
		if obj:IsA("RemoteEvent") and obj.Name == "MatchEvents" and not connectedMatchEvents[obj] then
			connectedMatchEvents[obj] = true
			table.insert(connections, obj.OnClientEvent:Connect(function(eventList)
				if typeof(eventList) == "table" then
					for _, ev in ipairs(eventList) do
						if typeof(ev) == "table" and ev[1] == "Zone" and typeof(ev[2]) == "table" and ev[2].enemy == true and isFrostZoneColor(ev[2].color) then
							onFrostZoneCast(ev[2])
						end
					end
				end
			end))
		end
	end
end

connectAllHudAndEvents()
PlayerGui.DescendantAdded:Connect(function(desc)
	if desc.Name == "HudRoot" or desc.Name == "HpBar" or desc.Name == "WaveCard" or desc.Name == "Wallet" then
		task.wait(0.1)
		if ScreenGui.Parent then
			connectAllHudAndEvents()
		end
	end
end)

CloseBtn.MouseButton1Click:Connect(function()
	disconnectAll()
	ScreenGui:Destroy()
end)
