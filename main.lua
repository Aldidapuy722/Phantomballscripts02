-- LocalScript: Phantom Ball (Rayfield UI - Final Patched)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")

local lp = Players.LocalPlayer
local WS = Workspace
local playerGui = lp:WaitForChild("PlayerGui")

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Window = Rayfield:CreateWindow({
	Name = "Phantom Ball Menu",
	LoadingTitle = "Phantom Ball Automation",
	LoadingSubtitle = "Thanks Using My Script",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "PhantomBallConfigs",
		FileName = "PhantomConfig"
	},
	KeySystem = false
})

local MainTab = Window:CreateTab("Main", 4483362458)
local ClashLookTab = Window:CreateTab("Enemy Lock When Clashing", 4483362458)
local SettingsTab = Window:CreateTab("Settings", 4483362458)

-- ==========================================
-- AUTO PARRY (STRICT ANTI-DOUBLE, STATIC RADIUS)
-- ==========================================
local isEnabled = true
local lastParryTime = 0
local lastParryFireTime = 0
local hasParriedThisTurn = false
local lastParriedBall = nil
local parriedAtTick = 0
local parryCooldown = 0.25
local parryMinLockDuration = 0.48
local PARRY_MIN_GAP = 0.40       -- Kunci jeda mutlak (diperketat)
local baseLeadTime = 0.20
local extraHitRange = 20
local analogDeadzoneRadius = 190
local SESSION_CLEANUP_INTERVAL = 30.0
local DEBUG_PARRY = false

-- ==========================================
-- AUTO CLASH — MAX (3-SENT)
-- ==========================================
local isClashEnabled = true
local clashEnemyDistance = 24
local clashBallDistance = 10
local CLASH_BALL_LEAVE_RADIUS = 80
local CLASH_NEAR_PLAYER_RADIUS = 60
local CLASH_LOCKED_ENEMY_MAX_DIST = 85
local CLASH_HOLD_TIME = 15.0
local ballSearchInterval = 0.008
local spamStepRate = 120         -- Dipercepat ke 120 Hz
local spamStep = 1 / spamStepRate
local spamBurst = 4              -- 4 putaran x 3 sent = 12 tap per frame
local spamAcc = 0
local spamLast = 0
local clashGraceUntil = 0
local CLASH_LOCK_GRACE = 0.1

-- ==========================================
-- CUSTOM SOUND
-- ==========================================
local isCustomSoundEnabled = true
local customSoundId = "rbxassetid://4590657391"

-- ==========================================
-- RONDE MUSIC
-- ==========================================
local isRoundMusicEnabled = true
local roundMusicId = "rbxassetid://5409360995"
local ROUND_MUSIC_VOLUME = 0.35
local roundMusicSound = nil
local roundMusicActive = false

-- ==========================================
-- MANUAL SPAM
-- ==========================================
local MANUAL_SPAM_INTERVAL = 0.001
local isManualSpamGuiVisible = false
local isManualSpamActive = false

-- ==========================================
-- ESP / LOOK
-- ==========================================
local isBallEspEnabled = true
local isAutoLookClashEnabled = false
local autoLookSmoothness = 0.35
local isParryRingEnabled = false

-- ==========================================
-- FPS BOOSTER
-- ==========================================
local isFpsBoosterEnabled = false
local fpsBoosterApplied = false
local savedShadows = nil
local explosionWatcherConn = nil

-- ==========================================
-- STATE
-- ==========================================
local bindId = 0
local isClashLockedOn = false
local isClashCurrentlyActive = false
local clashHoldUntil = 0
local lastManualSpamTick = 0
local lastEspUpdateTick = 0
local lastCleanupTick = os.clock()
local lockedEnemyChar = nil
local lockedEnemyHum = nil
local touchIdCounter = 700
local savedAutoRotate = nil
local smoothBallSpeed = 0
local lastPing = 0
local ENABLE_FAST_WATCHER = false

local cachedTouchTap = nil
local lastTouchTapSearch = 0

-- ==========================================
-- CUSTOM SOUND (preloaded pool — INSTANT)
-- ==========================================
local SOUND_POOL_SIZE = 6
local PARRY_VOLUME = 1.6
local soundPool = {}
local soundPoolIndex = 0

local function rebuildSoundPool()
	for i = 1, #soundPool do
		pcall(function() soundPool[i]:Destroy() end)
	end
	soundPool = {}
	soundPoolIndex = 0

	for i = 1, SOUND_POOL_SIZE do
		local s = Instance.new("Sound")
		s.Name = "PhantomParrySound_" .. i
		s.SoundId = customSoundId
		s.Volume = PARRY_VOLUME
		s.PlaybackSpeed = 1
		s.Parent = SoundService
		s.Looped = false
		pcall(function() s:PreloadAsync() end)
		table.insert(soundPool, s)
	end
end

local function playCustomSound()
	if not isCustomSoundEnabled then return end
	if #soundPool == 0 then return end
	soundPoolIndex = soundPoolIndex % #soundPool + 1
	local s = soundPool[soundPoolIndex]
	if not s or not s.Parent then return end
	pcall(function()
		s.TimePosition = 0
		s:Play()
	end)
end

rebuildSoundPool()

-- ==========================================
-- RONDE MUSIC
-- ==========================================
local function ensureRoundMusicObject()
	if roundMusicSound and roundMusicSound.Parent then
		return roundMusicSound
	end
	local s = Instance.new("Sound")
	s.Name = "PhantomRoundMusic"
	s.SoundId = roundMusicId
	s.Volume = ROUND_MUSIC_VOLUME
	s.Looped = true
	s.PlaybackSpeed = 1
	s.Parent = SoundService
	roundMusicSound = s
	return s
end

local function rebuildRoundMusic()
	if roundMusicSound then
		pcall(function()
			roundMusicSound:Stop()
			roundMusicSound:Destroy()
		end)
		roundMusicSound = nil
	end
	if isRoundMusicEnabled then
		local s = ensureRoundMusicObject()
		pcall(function() s:PreloadAsync() end)
		if roundMusicActive then
			pcall(function() s:Play() end)
		end
	end
end

local function startRoundMusic()
	roundMusicActive = true
	if not isRoundMusicEnabled then return end
	local s = ensureRoundMusicObject()
	pcall(function()
		if not s.IsLoaded then
			s:Play()
			s:Stop()
		end
		if not s.IsPlaying then
			s:Play()
		end
	end)
end

local function stopRoundMusic()
	roundMusicActive = false
	if roundMusicSound then
		pcall(function() roundMusicSound:Stop() end)
	end
end

-- ==========================================
-- BALL ESP
-- ==========================================
local ballEspGui = Instance.new("BillboardGui")
ballEspGui.Name = "PhantomBallDistanceEsp"
ballEspGui.AlwaysOnTop = true
ballEspGui.Size = UDim2.fromOffset(120, 40)
ballEspGui.StudsOffset = Vector3.new(0, 2.5, 0)
ballEspGui.MaxDistance = 500
ballEspGui.ResetOnSpawn = false
ballEspGui.Enabled = false

local ballEspLabel = Instance.new("TextLabel")
ballEspLabel.Name = "DistanceNumber"
ballEspLabel.Size = UDim2.fromScale(1, 1)
ballEspLabel.BackgroundTransparency = 1
ballEspLabel.Text = ""
ballEspLabel.TextColor3 = Color3.fromRGB(60, 175, 255)
ballEspLabel.TextStrokeColor3 = Color3.fromRGB(5, 18, 42)
ballEspLabel.TextStrokeTransparency = 0.15
ballEspLabel.TextSize = 24
ballEspLabel.Font = Enum.Font.GothamBlack
ballEspLabel.Parent = ballEspGui

-- ==========================================
-- PARRY RING
-- ==========================================
local existingRing = WS:FindFirstChild("PhantomBallParryRing")
if existingRing then existingRing:Destroy() end

local parryRingPart = Instance.new("Part")
parryRingPart.Name = "PhantomBallParryRing"
parryRingPart.Anchored = true
parryRingPart.CanCollide = false
parryRingPart.CanQuery = false
parryRingPart.CanTouch = false
parryRingPart.CastShadow = false
parryRingPart.Material = Enum.Material.Neon
parryRingPart.Color = Color3.fromRGB(60, 175, 255)
parryRingPart.Transparency = 1
parryRingPart.Size = Vector3.new(0.15, 0.15, 0.15)
parryRingPart.Parent = WS

local parryRingMesh = Instance.new("CylinderMesh")
parryRingMesh.Scale = Vector3.new(1, 0.08, 1)
parryRingMesh.Parent = parryRingPart

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function hideParryRing()
	parryRingPart.Transparency = 1
end

local function updateBallEsp(ball, dist, now)
	if not isBallEspEnabled or not ball or not ball.Parent or dist == math.huge then
		ballEspGui.Enabled = false
		if ballEspGui.Parent ~= nil then ballEspGui.Parent = nil end
		return
	end
	if ballEspGui.Parent ~= ball then ballEspGui.Parent = ball end
	ballEspGui.Enabled = true
	if (now - lastEspUpdateTick) >= 0.04 then
		lastEspUpdateTick = now
		ballEspLabel.Text = tostring(math.floor(dist + 0.5))
	end
end

-- ==========================================
-- COMPUTE PARRY RADIUS (STATIC - TANPA PING)
-- ==========================================
local function computeParryRadius(speed, ping)
	-- Rumus statis: (Kecepatan x LeadTime) + Radius Dasar
	return math.clamp(speed * baseLeadTime + 0.25 + extraHitRange, 10, 400)
end

local function updateParryRing(char, root, rootPos, speed)
	if not isParryRingEnabled or not root or not root.Parent then
		hideParryRing()
		return
	end
	rayParams.FilterDescendantsInstances = {char, parryRingPart}
	local rayResult = WS:Raycast(rootPos, Vector3.new(0, -12, 0), rayParams)
	local floorY = rayResult and (rayResult.Position.Y + 0.08) or (rootPos.Y - 2.7)
	local parryDiam = math.max(computeParryRadius(speed or 0, 0) * 2, 4)
	parryRingPart.Size = Vector3.new(parryDiam, 0.08, parryDiam)
	parryRingPart.CFrame = CFrame.new(rootPos.X, floorY, rootPos.Z)
	parryRingPart.Transparency = 0.72
end

-- ==========================================
-- FPS BOOSTER
-- ==========================================
local function destroyExplosionObject(obj)
	if obj and obj:IsA("Explosion") then
		pcall(function()
			for _, child in ipairs(obj:GetDescendants()) do
				if child:IsA("ParticleEmitter") then child.Enabled = false end
			end
			obj:Destroy()
		end)
	end
end

local function applyFpsBooster(enable)
	if enable and not fpsBoosterApplied then
		fpsBoosterApplied = true
		pcall(function()
			savedShadows = Lighting.GlobalShadows
			Lighting.GlobalShadows = false
		end)
		pcall(function()
			for _, obj in ipairs(Lighting:GetChildren()) do
				if obj:IsA("PostEffect") or obj:IsA("Atmosphere") then obj.Enabled = false end
			end
		end)
		pcall(function()
			for _, obj in ipairs(WS:GetDescendants()) do
				if obj:IsA("Explosion") then
					destroyExplosionObject(obj)
				elseif obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam") then
					obj.Enabled = false
				elseif obj:IsA("BasePart") and obj ~= parryRingPart then
					obj.CastShadow = false
				end
			end
		end)
		if not explosionWatcherConn then
			explosionWatcherConn = WS.DescendantAdded:Connect(function(desc)
				if isFpsBoosterEnabled and desc:IsA("Explosion") then
					destroyExplosionObject(desc)
				end
			end)
		end
	elseif not enable and fpsBoosterApplied then
		fpsBoosterApplied = false
		if explosionWatcherConn then
			explosionWatcherConn:Disconnect()
			explosionWatcherConn = nil
		end
		pcall(function()
			if savedShadows ~= nil then Lighting.GlobalShadows = savedShadows end
		end)
		pcall(function()
			for _, obj in ipairs(Lighting:GetChildren()) do
				if obj:IsA("PostEffect") or obj:IsA("Atmosphere") then obj.Enabled = true end
			end
		end)
	end
end

local function restoreAutoRotate()
	if savedAutoRotate ~= nil then
		local char = lp.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then hum.AutoRotate = savedAutoRotate end
		savedAutoRotate = nil
	end
end

local function clearClashLock()
	isClashLockedOn = false
	isClashCurrentlyActive = false
	clashHoldUntil = 0
	clashGraceUntil = 0
	spamAcc = 0
	spamLast = 0
	lockedEnemyChar = nil
	lockedEnemyHum = nil
	restoreAutoRotate()
end

-- ==========================================
-- HAPUS SAMPAH / CACHE (AUTO)
-- ==========================================
local function cleanupPhantomTrash()
	pcall(function()
		local rings = {}
		for _, obj in ipairs(WS:GetChildren()) do
			if obj.Name == "PhantomBallParryRing" then
				table.insert(rings, obj)
			end
		end
		if #rings > 1 then
			for i = 2, #rings do
				pcall(function() rings[i]:Destroy() end)
			end
		end
	end)

	pcall(function()
		local espCount = 0
		for _, obj in ipairs(WS:GetDescendants()) do
			if obj.Name == "PhantomBallDistanceEsp" then
				espCount = espCount + 1
				if espCount > 1 then
					pcall(function() obj:Destroy() end)
				end
			end
		end
	end)

	cachedTouchTap = nil
	lastTouchTapSearch = 0

	pcall(function()
		local musicList = {}
		for _, obj in ipairs(SoundService:GetChildren()) do
			if obj.Name == "PhantomRoundMusic" then
				table.insert(musicList, obj)
			end
		end
		if #musicList > 1 then
			for i = 2, #musicList do
				pcall(function() musicList[i]:Destroy() end)
			end
			if roundMusicSound and roundMusicSound.Parent == nil then
				roundMusicSound = musicList[1]
			end
		end
	end)
end

-- ==========================================
-- TOUCHTAP
-- ==========================================
local function getTouchTap(now)
	if cachedTouchTap and cachedTouchTap.Parent then
		return cachedTouchTap
	end
	if (now - lastTouchTapSearch) < 0.4 then
		return nil
	end
	lastTouchTapSearch = now

	local found = ReplicatedStorage:FindFirstChild("TouchTap", true)
	if found and found:IsA("BindableEvent") then
		cachedTouchTap = found
		return found
	end
	found = lp:FindFirstChild("TouchTap", true)
	if found and found:IsA("BindableEvent") then
		cachedTouchTap = found
		return found
	end
	return nil
end

local function fireTouchTap(now)
	local tt = getTouchTap(now)
	if not tt then return false end

	local ok = pcall(function()
		tt:Fire()
	end)
	if not ok then
		cachedTouchTap = nil
		return false
	end
	return true
end

local function isOverAnalog(x, y, viewportSize)
	local analogCenterX = 110
	local analogCenterY = viewportSize.Y - 110
	local dx = x - analogCenterX
	local dy = y - analogCenterY
	return (dx * dx + dy * dy) <= (analogDeadzoneRadius * analogDeadzoneRadius)
end

local function nextTouchId()
	touchIdCounter += 1
	if touchIdCounter > 9000 then touchIdCounter = 700 end
	return touchIdCounter
end

local function fireSingleTouch(x, y)
	local tid = nextTouchId()
	pcall(function()
		VirtualInputManager:SendTouchEvent(tid, Enum.UserInputState.Begin.Value, x, y)
		VirtualInputManager:SendTouchEvent(tid, Enum.UserInputState.End.Value, x, y)
	end)
end

-- ==========================================
-- SEND SINGLE PARRY — STRICT
-- ==========================================
local function sendSingleParry(ball, now, tapX, tapY, source)
	if hasParriedThisTurn then return false end
	if (now - lastParryTime) < parryCooldown then return false end
	if (now - lastParryFireTime) < PARRY_MIN_GAP then return false end
	if lastParriedBall == ball and (now - parriedAtTick) < (parryMinLockDuration + 0.3) then return false end

	hasParriedThisTurn = true
	lastParryTime = now
	lastParryFireTime = now
	lastParriedBall = ball
	parriedAtTick = now

	playCustomSound()

	task.delay(parryMinLockDuration, function()
		if (os.clock() - parriedAtTick) >= parryMinLockDuration then
			hasParriedThisTurn = false
		end
	end)

	if fireTouchTap(now) then return true end
	if tapX and tapY then
		local cam = WS.CurrentCamera
		if not cam or not isOverAnalog(tapX, tapY, cam.ViewportSize) then
			fireSingleTouch(tapX, tapY)
			return true
		end
	end
	hasParriedThisTurn = false
	return false
end

local function triggerManualSpamStep(tapX, tapY, now)
	if fireTouchTap(now) then return end
	if tapX and tapY then
		local cam = WS.CurrentCamera
		if not cam or not isOverAnalog(tapX, tapY, cam.ViewportSize) then
			fireSingleTouch(tapX, tapY)
		end
	end
end

local function getBall()
	return WS:FindFirstChild("GameBall", true) or WS:FindFirstChild("GameBall") or WS:FindFirstChild("Ball")
end

-- ==========================================
-- MANUAL SPAM GUI
-- ==========================================
local existingGui = playerGui:FindFirstChild("PhantomBallManualSpamGui")
if existingGui then existingGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "PhantomBallManualSpamGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 60
screenGui.Parent = playerGui

local spamCircleBtn = Instance.new("TextButton")
spamCircleBtn.Name = "SpamToggleCircle"
spamCircleBtn.Size = UDim2.fromOffset(100, 100)
spamCircleBtn.AnchorPoint = Vector2.new(0.5, 0.5)
spamCircleBtn.Position = UDim2.fromScale(0.79, 0.70)
spamCircleBtn.BackgroundColor3 = Color3.fromRGB(220, 48, 48)
spamCircleBtn.BackgroundTransparency = 0.05
spamCircleBtn.Text = "SPAM\nOFF"
spamCircleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
spamCircleBtn.TextSize = 17
spamCircleBtn.Font = Enum.Font.GothamBlack
spamCircleBtn.AutoButtonColor = false
spamCircleBtn.Visible = false
spamCircleBtn.ZIndex = 12
spamCircleBtn.Parent = screenGui

Instance.new("UICorner", spamCircleBtn).CornerRadius = UDim.new(1, 0)
local circleStroke = Instance.new("UIStroke", spamCircleBtn)
circleStroke.Color = Color3.fromRGB(255, 120, 120)
circleStroke.Thickness = 3

local function refreshManualSpamUI()
	spamCircleBtn.Visible = isManualSpamGuiVisible
	if isManualSpamActive then
		spamCircleBtn.BackgroundColor3 = Color3.fromRGB(22, 105, 48)
		spamCircleBtn.Text = "SPAM\nON"
		spamCircleBtn.TextColor3 = Color3.fromRGB(225, 255, 235)
		circleStroke.Color = Color3.fromRGB(75, 195, 115)
	else
		spamCircleBtn.BackgroundColor3 = Color3.fromRGB(220, 48, 48)
		spamCircleBtn.Text = "SPAM\nOFF"
		spamCircleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		circleStroke.Color = Color3.fromRGB(255, 120, 120)
	end
end

local function makeDraggableAndClickable(buttonOrFrame, targetObject, onTapCallback)
	local dragging = false
	local movedFar = false
	local activeInput = nil
	local dragStart = Vector2.zero
	local startPos = targetObject.Position

	buttonOrFrame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			activeInput = input
			dragStart = input.Position
			startPos = targetObject.Position
			movedFar = false
			dragging = true
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End and input == activeInput then
					local wasDragging = dragging and movedFar
					dragging = false
					activeInput = nil
					if not wasDragging and onTapCallback then onTapCallback() end
				end
			end)
		end
	end)

	buttonOrFrame.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			if activeInput == nil then activeInput = input end
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == activeInput then
			local delta = input.Position - dragStart
			if delta.Magnitude > 6 then movedFar = true end
			if dragging and movedFar then
				targetObject.Position = UDim2.new(
					startPos.X.Scale,
					startPos.X.Offset + delta.X,
					startPos.Y.Scale,
					startPos.Y.Offset + delta.Y
				)
			end
		end
	end)
end

makeDraggableAndClickable(spamCircleBtn, spamCircleBtn, function()
	isManualSpamActive = not isManualSpamActive
	refreshManualSpamUI()
end)

-- ==========================================
-- RAYFIELD UI
-- ==========================================
MainTab:CreateSection("Auto Parry")
MainTab:CreateToggle({
	Name = "Auto Parry", CurrentValue = isEnabled, Flag = "AutoParryToggle",
	Callback = function(Value) isEnabled = Value; hasParriedThisTurn = false; lastParriedBall = nil end
})
MainTab:CreateSlider({
	Name = "Extra Hit Range", Range = {0, 45}, Increment = 1, Suffix = " studs",
	CurrentValue = extraHitRange, Flag = "ExtraHitRangeSlider",
	Callback = function(Value) extraHitRange = Value end
})
MainTab:CreateSlider({
	Name = "Cooldown Parry", Range = {0.15, 2.00}, Increment = 0.05, Suffix = "s",
	CurrentValue = parryCooldown, Flag = "ParryCooldownSlider",
	Callback = function(Value) parryCooldown = Value end
})
MainTab:CreateSlider({
	Name = "Anti Double Gap", Range = {0.20, 0.60}, Increment = 0.01, Suffix = "s",
	CurrentValue = PARRY_MIN_GAP, Flag = "ParryMinGapSlider",
	Callback = function(Value) PARRY_MIN_GAP = Value end
})

MainTab:CreateSection("Auto Clash")
MainTab:CreateToggle({
	Name = "Auto Clash", CurrentValue = isClashEnabled, Flag = "AutoClashToggle",
	Callback = function(Value) isClashEnabled = Value; clearClashLock() end
})
MainTab:CreateSlider({
	Name = "Distance Ball For Clashing", Range = {5, 60}, Increment = 1, Suffix = " studs",
	CurrentValue = clashBallDistance, Flag = "ClashBallDistSlider",
	Callback = function(Value) clashBallDistance = Value end
})
MainTab:CreateSlider({
	Name = "Player Near Radius (Syarat Clash)", Range = {10, 150}, Increment = 1, Suffix = " studs",
	CurrentValue = CLASH_NEAR_PLAYER_RADIUS, Flag = "ClashNearPlayerRadiusSlider",
	Callback = function(Value) CLASH_NEAR_PLAYER_RADIUS = Value end
})
MainTab:CreateSlider({
	Name = "Ball Leave Radius (Saat Clash)", Range = {22, 120}, Increment = 1, Suffix = " studs",
	CurrentValue = CLASH_BALL_LEAVE_RADIUS, Flag = "ClashBallLeaveRadiusSlider",
	Callback = function(Value) CLASH_BALL_LEAVE_RADIUS = Value end
})

MainTab:CreateSection("FPS & Controls")
MainTab:CreateToggle({
	Name = "FPS Booster", CurrentValue = isFpsBoosterEnabled, Flag = "FpsBoosterToggle",
	Callback = function(Value) isFpsBoosterEnabled = Value; applyFpsBooster(Value) end
})
MainTab:CreateButton({
	Name = "Auto Spam GUI",
	Callback = function()
		isManualSpamGuiVisible = not isManualSpamGuiVisible
		if not isManualSpamGuiVisible then isManualSpamActive = false end
		refreshManualSpamUI()
	end
})

ClashLookTab:CreateSection("Clash Look")
ClashLookTab:CreateToggle({
	Name = "Auto Look Enemy (Clash Only)", CurrentValue = isAutoLookClashEnabled, Flag = "AutoLookClashEnemyToggle",
	Callback = function(Value) isAutoLookClashEnabled = Value; if not Value then restoreAutoRotate() end end
})
ClashLookTab:CreateSlider({
	Name = "Auto Look Smoothness", Range = {0.10, 1.00}, Increment = 0.05, Suffix = "",
	CurrentValue = autoLookSmoothness, Flag = "AutoLookSmoothnessSlider",
	Callback = function(Value) autoLookSmoothness = Value end
})

ClashLookTab:CreateSection("ESP Ball & Auto Parry Ring")
ClashLookTab:CreateToggle({
	Name = "ESP Ball Distance (Blue)", CurrentValue = isBallEspEnabled, Flag = "BallDistanceEspToggle",
	Callback = function(Value)
		isBallEspEnabled = Value
		if not Value then
			ballEspGui.Enabled = false
			if ballEspGui.Parent ~= nil then ballEspGui.Parent = nil end
		end
	end
})
ClashLookTab:CreateSlider({
	Name = "ESP Text Size", Range = {16, 36}, Increment = 1, Suffix = " px",
	CurrentValue = ballEspLabel.TextSize, Flag = "BallEspSizeSlider",
	Callback = function(Value) ballEspLabel.TextSize = Value end
})
ClashLookTab:CreateToggle({
	Name = "Visual Ring Radius (Auto Parry)", CurrentValue = isParryRingEnabled, Flag = "VisualParryRingToggle",
	Callback = function(Value) isParryRingEnabled = Value; if not Value then hideParryRing() end end
})

SettingsTab:CreateSection("Pengaturan Audio / Sound")
SettingsTab:CreateToggle({
	Name = "Enable Custom Sound", CurrentValue = isCustomSoundEnabled, Flag = "CustomSoundToggle",
	Callback = function(Value) isCustomSoundEnabled = Value end
})
SettingsTab:CreateInput({
	Name = "Sound Asset ID", PlaceholderText = "rbxassetid://...", RemoveTextAfterFocusLost = false,
	CurrentValue = customSoundId, Flag = "CustomSoundInput",
	Callback = function(Text)
		if Text ~= "" then
			customSoundId = Text
			rebuildSoundPool()
		end
	end
})

SettingsTab:CreateSection("Musik Ronde (Background)")
SettingsTab:CreateToggle({
	Name = "Enable Musik Ronde", CurrentValue = isRoundMusicEnabled, Flag = "RoundMusicToggle",
	Callback = function(Value)
		isRoundMusicEnabled = Value
		if not Value then
			stopRoundMusic()
		elseif roundMusicActive then
			startRoundMusic()
		end
	end
})
SettingsTab:CreateInput({
	Name = "Musik Ronde Asset ID", PlaceholderText = "rbxassetid://...", RemoveTextAfterFocusLost = false,
	CurrentValue = roundMusicId, Flag = "RoundMusicIdInput",
	Callback = function(Text)
		if Text ~= "" then
			roundMusicId = Text
			rebuildRoundMusic()
		end
	end
})
SettingsTab:CreateSlider({
	Name = "Volume Musik Ronde", Range = {0.0, 1.0}, Increment = 0.05, Suffix = "",
	CurrentValue = ROUND_MUSIC_VOLUME, Flag = "RoundMusicVolSlider",
	Callback = function(Value)
		ROUND_MUSIC_VOLUME = Value
		if roundMusicSound then
			pcall(function() roundMusicSound.Volume = Value end)
		end
	end
})

SettingsTab:CreateSection("1. Setting Auto Parry")
SettingsTab:CreateSlider({
	Name = "Parry Lock Duration", Range = {0.20, 1.00}, Increment = 0.02, Suffix = "s",
	CurrentValue = parryMinLockDuration, Flag = "ParryLockDurationSlider",
	Callback = function(Value) parryMinLockDuration = Value end
})
SettingsTab:CreateSlider({
	Name = "Lead Time Factor", Range = {0.10, 0.60}, Increment = 0.01, Suffix = "s",
	CurrentValue = baseLeadTime, Flag = "BaseLeadTimeSlider",
	Callback = function(Value) baseLeadTime = Value end
})
SettingsTab:CreateSlider({
	Name = "Deadzone Analog", Range = {120, 250}, Increment = 5, Suffix = " px",
	CurrentValue = analogDeadzoneRadius, Flag = "AnalogDeadzoneSlider",
	Callback = function(Value) analogDeadzoneRadius = Value end
})

SettingsTab:CreateSection("2. Setting Auto Clash")
SettingsTab:CreateSlider({
	Name = "Spam Burst", Range = {1, 32}, Increment = 1, Suffix = "x",
	CurrentValue = spamBurst, Flag = "ClashSpamBurstSlider",
	Callback = function(Value) spamBurst = Value end
})
SettingsTab:CreateSlider({
	Name = "Spam Step Rate", Range = {20, 120}, Increment = 1, Suffix = " hz",
	CurrentValue = spamStepRate, Flag = "ClashSpamStepRateSlider",
	Callback = function(Value)
		spamStepRate = math.max(Value, 1)
		spamStep = 1 / spamStepRate
	end
})
SettingsTab:CreateSlider({
	Name = "Clash Hold Time", Range = {3.0, 25.0}, Increment = 0.5, Suffix = "s",
	CurrentValue = CLASH_HOLD_TIME, Flag = "ClashHoldTimeSlider",
	Callback = function(Value) CLASH_HOLD_TIME = Value end
})

SettingsTab:CreateSection("3. Setting Jarak & Deteksi Lanjutan")
SettingsTab:CreateSlider({
	Name = "Max Clash Lock Distance", Range = {40, 140}, Increment = 5, Suffix = " studs",
	CurrentValue = CLASH_LOCKED_ENEMY_MAX_DIST, Flag = "MaxClashLockDistSlider",
	Callback = function(Value) CLASH_LOCKED_ENEMY_MAX_DIST = Value end
})
SettingsTab:CreateSlider({
	Name = "Ball Search Rate", Range = {0.005, 0.15}, Increment = 0.001, Suffix = "s",
	CurrentValue = ballSearchInterval, Flag = "BallSearchRateSlider",
	Callback = function(Value) ballSearchInterval = Value end
})

-- ==========================================
-- CLASH LOGIC — EARLY EXIT
-- ==========================================
local function findClashEnemy(myPos)
	local currentTarget = WS:GetAttribute("GameBallTarget")
	if currentTarget == nil then return nil, nil end

	if currentTarget ~= lp.UserId then
		local targetPlr = Players:GetPlayerByUserId(currentTarget)
		if targetPlr and targetPlr ~= lp and targetPlr.Character then
			local eHrp = targetPlr.Character:FindFirstChild("HumanoidRootPart")
			local eHum = targetPlr.Character:FindFirstChildOfClass("Humanoid")
			if eHrp and eHum and eHum.Health > 0 then
				if (eHrp.Position - myPos).Magnitude <= CLASH_NEAR_PLAYER_RADIUS then
					return targetPlr.Character, eHum
				end
			end
		end
		return nil, nil
	end

	local bestChar, bestHum, bestDist = nil, nil, CLASH_NEAR_PLAYER_RADIUS
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp and plr.Character then
			local eHrp = plr.Character:FindFirstChild("HumanoidRootPart")
			local eHum = plr.Character:FindFirstChildOfClass("Humanoid")
			if eHrp and eHum and eHum.Health > 0 then
				local d = (eHrp.Position - myPos).Magnitude
				if d <= bestDist then
					bestDist = d
					bestChar = plr.Character
					bestHum = eHum
				end
			end
		end
	end
	return bestChar, bestHum
end

local function isClashSituation(myPos, ballPos, ping)
	local currentTarget = WS:GetAttribute("GameBallTarget")
	if currentTarget == nil then return false, nil, nil end

	local ballDist = (ballPos - myPos).Magnitude
	if isClashLockedOn then
		if ballDist > CLASH_BALL_LEAVE_RADIUS then return false, nil, nil end
	else
		local dynamicBallLimit = clashBallDistance + (ping * 40)
		if ballDist > dynamicBallLimit then return false, nil, nil end
	end

	if currentTarget ~= lp.UserId then
		local targetPlr = Players:GetPlayerByUserId(currentTarget)
		if not targetPlr or not targetPlr.Character then return false, nil, nil end
		local tHrp = targetPlr.Character:FindFirstChild("HumanoidRootPart")
		if not tHrp then return false, nil, nil end
		if (tHrp.Position - myPos).Magnitude > CLASH_NEAR_PLAYER_RADIUS then
			return false, nil, nil
		end
	end

	local eChar, eHum = findClashEnemy(myPos)
	return (eChar ~= nil), eChar, eHum
end

local function hasNearPlayer(myPos)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp and plr.Character then
			local eHrp = plr.Character:FindFirstChild("HumanoidRootPart")
			local eHum = plr.Character:FindFirstChildOfClass("Humanoid")
			if eHrp and eHum and eHum.Health > 0 then
				if (eHrp.Position - myPos).Magnitude <= CLASH_NEAR_PLAYER_RADIUS then
					return true
				end
			end
		end
	end
	return false
end

-- ==========================================
-- RENDER STEPPED — CAMERA ONLY
-- ==========================================
RunService.RenderStepped:Connect(function()
	if not isAutoLookClashEnabled or not isClashLockedOn or not isClashCurrentlyActive then
		restoreAutoRotate()
		return
	end
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or not root or hum.Health <= 0 then
		restoreAutoRotate()
		return
	end
	if not lockedEnemyChar or not lockedEnemyChar.Parent or not lockedEnemyHum or lockedEnemyHum.Health <= 0 then
		restoreAutoRotate()
		return
	end
	local eRoot = lockedEnemyChar:FindFirstChild("HumanoidRootPart")
	if not eRoot then
		restoreAutoRotate()
		return
	end
	local rootPos = root.Position
	local ePos = eRoot.Position
	if (ePos - rootPos).Magnitude > CLASH_LOCKED_ENEMY_MAX_DIST then
		restoreAutoRotate()
		return
	end
	if savedAutoRotate == nil then
		savedAutoRotate = hum.AutoRotate
	end
	hum.AutoRotate = false

	local alpha = math.clamp(autoLookSmoothness, 0.10, 1.0)
	local flatTarget = Vector3.new(ePos.X, rootPos.Y, ePos.Z)
	if (flatTarget - rootPos).Magnitude > 0.20 then
		local lookDir = (flatTarget - rootPos).Unit
		local currentLook = root.CFrame.LookVector
		local blendedDir = currentLook:Lerp(lookDir, alpha)
		if blendedDir.Magnitude > 0.001 then blendedDir = blendedDir.Unit else blendedDir = lookDir end
		root.CFrame = CFrame.lookAt(rootPos, rootPos + blendedDir)
	end

	local cam = WS.CurrentCamera
	if cam then
		local camPos = cam.CFrame.Position
		local aimPos = ePos + Vector3.new(0, 1.2, 0)
		local toAim = aimPos - camPos
		if toAim.Magnitude > 0.25 then
			local targetLook = toAim.Unit
			local currentCamLook = cam.CFrame.LookVector
			local camAlpha = math.clamp(alpha * 0.75, 0.08, 0.85)
			local blendedCamLook = currentCamLook:Lerp(targetLook, camAlpha)
			if blendedCamLook.Magnitude > 0.001 then
				blendedCamLook = blendedCamLook.Unit
			else
				blendedCamLook = targetLook
			end
			cam.CFrame = CFrame.lookAt(camPos, camPos + blendedCamLook)
		end
	end
end)

-- ==========================================
-- FAST BALL WATCHER (RenderStepped) — OPSIONAL
-- ==========================================
if ENABLE_FAST_WATCHER then
	RunService.RenderStepped:Connect(function()
		local nowRS = os.clock()
		if not isEnabled then return end
		if isManualSpamActive then return end
		if (nowRS - lastParryFireTime) < PARRY_MIN_GAP then return end
		if hasParriedThisTurn then return end

		local char = lp.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then return end

		local ball = getBall()
		if not ball or not ball.Parent then return end

		local myPos = hrp.Position
		local bp = ball.Position
		local off = myPos - bp
		local distance = off.Magnitude

		if distance > 60 then return end

		local currentTarget = WS:GetAttribute("GameBallTarget")
		if currentTarget ~= lp.UserId then return end

		local speed = smoothBallSpeed
		if speed < 30 then return end

		local vel = ball.AssemblyLinearVelocity
		local approaching = vel:Dot(off) > 0
		if not approaching then return end

		local parryRadius = computeParryRadius(speed, 0)
		if distance <= parryRadius then
			local absPos = spamCircleBtn.AbsolutePosition
			local absSize = spamCircleBtn.AbsoluteSize
			local tapX = absPos.X + (absSize.X * 0.5)
			local tapY = absPos.Y + (absSize.Y * 0.5)
			sendSingleParry(ball, nowRS, tapX, tapY, "RenderStepped")
		end
	end)
end

-- ==========================================
-- MAIN BIND
-- ==========================================
local function bind(ch)
	if not (ch and ch.Parent) then return end
	local myId = bindId
	local hrp = ch:FindFirstChild("HumanoidRootPart") or ch:WaitForChild("HumanoidRootPart", 9e9)
	if myId ~= bindId or not (hrp and hrp.Parent) then return end

	local lastPos, lastT
	local vel = Vector3.zero
	local tau = 0.05
	local ping = 0
	local pingAt = 0
	local ball, ballAt = nil, 0
	local mainConn

	mainConn = RunService.Heartbeat:Connect(function(dt)
		if myId ~= bindId or not (ch.Parent and hrp.Parent) then
			if mainConn then mainConn:Disconnect() end
			return
		end

		local now = os.clock()

		if (now - lastCleanupTick) >= SESSION_CLEANUP_INTERVAL then
			lastCleanupTick = now
			cleanupPhantomTrash()
		end

		local roundActiveNow = (WS:GetAttribute("GameBallTarget") ~= nil) or (getBall() ~= nil)
		if roundActiveNow and not roundMusicActive then
			startRoundMusic()
		elseif not roundActiveNow and roundMusicActive then
			stopRoundMusic()
		end

		if now - pingAt >= 1 then
			pingAt = now
			local ok, val = pcall(function() return lp:GetNetworkPing() end)
			if ok and type(val) == "number" then
				ping = val
				lastPing = val
			end
		end

		local absPos = spamCircleBtn.AbsolutePosition
		local absSize = spamCircleBtn.AbsoluteSize
		local tapX = absPos.X + (absSize.X * 0.5)
		local tapY = absPos.Y + (absSize.Y * 0.5)

		if isManualSpamActive then
			isClashCurrentlyActive = false
			restoreAutoRotate()
			if (now - lastManualSpamTick) >= MANUAL_SPAM_INTERVAL then
				lastManualSpamTick = now
				triggerManualSpamStep(tapX, tapY, now)
			end
			return
		end

		if not (ball and ball.Parent) or (now - ballAt) >= ballSearchInterval then
			ball = getBall()
			ballAt = now
		end

		if not (ball and ball.Parent) then
			updateBallEsp(nil, math.huge, now)
			updateParryRing(ch, hrp, hrp.Position, 0)
			hasParriedThisTurn = false
			lastParriedBall = nil
			spamAcc = 0
			spamLast = 0
			if isClashLockedOn then clearClashLock() end
			return
		end

		local myPos = hrp.Position
		local bp = ball.Position
		local off = myPos - bp
		local distance = off.Magnitude

		updateBallEsp(ball, distance, now)

		local okVel, av = pcall(function() return ball.AssemblyLinearVelocity end)
		if okVel and typeof(av) == "Vector3" and av.Magnitude > 0.1 then
			vel = av
			lastPos = bp
			lastT = now
		else
			if lastPos and lastT then
				local dtt = now - lastT
				if dtt > 0 then
					local raw = (bp - lastPos) / dtt
					local frameDt = type(dt) == "number" and math.max(dt, 1 / 240) or 1 / 60
					vel = vel + (raw - vel) * (frameDt / (tau + frameDt))
				end
			end
			lastPos = bp
			lastT = now
		end

		smoothBallSpeed = vel.Magnitude
		updateParryRing(ch, hrp, myPos, smoothBallSpeed)

		local currentTarget = WS:GetAttribute("GameBallTarget")
		local isTargetMe = (currentTarget == lp.UserId)

		local clashNow, eChar, eHum = isClashSituation(myPos, bp, ping)

		if isClashLockedOn then
			local lockedPlayer = lockedEnemyChar and Players:GetPlayerFromCharacter(lockedEnemyChar)
			local lockedAlive = lockedEnemyHum and lockedEnemyHum.Health > 0 and lockedEnemyChar and lockedEnemyChar.Parent
			local targetChangedAway = currentTarget ~= nil
				and currentTarget ~= lp.UserId
				and (not lockedPlayer or currentTarget ~= lockedPlayer.UserId)
			local anyNearPlayer = hasNearPlayer(myPos)
			local ballInRange = distance <= CLASH_BALL_LEAVE_RADIUS

			if lockedAlive and ballInRange and not targetChangedAway and anyNearPlayer then
				clashGraceUntil = now + CLASH_LOCK_GRACE
			elseif now >= clashGraceUntil then
				clearClashLock()
			end
		end

		if clashNow then
			hasParriedThisTurn = true
			isClashLockedOn = true
			isClashCurrentlyActive = true
			clashHoldUntil = now + CLASH_HOLD_TIME
			clashGraceUntil = now + CLASH_LOCK_GRACE
			if eChar and eHum then
				lockedEnemyChar = eChar
				lockedEnemyHum = eHum
			end

			-- ==========================================
			-- LOGIKA CLASH 3-SENT (SUPER KENCANG)
			-- ==========================================
			local add = (spamLast > 0) and (now - spamLast) or (type(dt) == "number" and dt or 0)
			spamLast = now

			if type(dt) == "number" and dt > add and dt < 0.25 then add = dt end
			if add < 0 then add = 0 elseif add > spamStep * spamBurst then add = spamStep * spamBurst end
			spamAcc = math.min(spamAcc + add, spamStep * spamBurst)
			
			local sent = 0
			while spamAcc >= spamStep and sent < spamBurst do
				spamAcc = spamAcc - spamStep
				sent = sent + 1
				
				fireTouchTap(now)
				fireTouchTap(now)
				fireTouchTap(now)
			end
			return
		else
			spamAcc = 0
			spamLast = 0
			if isClashLockedOn and now >= clashGraceUntil then
				clearClashLock()
			else
				isClashCurrentlyActive = false
				restoreAutoRotate()
			end
		end

		if not isClashLockedOn and isTargetMe then
			local preRadius = clashBallDistance + 20
			if distance <= preRadius and smoothBallSpeed > 15 then
				for i = 1, 3 do
					fireTouchTap(now)
				end
			end
		end

		if not isEnabled or not isTargetMe or hasParriedThisTurn then return end
		local speed = smoothBallSpeed
		local approaching = distance > 0 and vel:Dot(off) > 0

		if approaching and speed > 5 then
			local parryRadius = computeParryRadius(speed, ping)
			local timeToHit = distance / math.max(speed, 1)
			local leadTime = parryRadius / math.max(speed, 1)

			if distance <= parryRadius or timeToHit <= leadTime * 1.2 then
				sendSingleParry(ball, now, tapX, tapY, "Heartbeat")
			end
		end
	end)
end

lp.CharacterAdded:Connect(function(ch)
	bindId = bindId + 1
	clearClashLock()
	hasParriedThisTurn = false
	lastParriedBall = nil
	stopRoundMusic()
	cleanupPhantomTrash()
	task.defer(bind, ch)
end)

if lp.Character then
	task.defer(bind, lp.Character)
end

refreshManualSpamUI()
cleanupPhantomTrash()
