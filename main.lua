-- LocalScript: Phantom Ball (Rayfield Gen 2 UI - Key: Atomic01, Main + Enemy Lock when clashing Tab)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Muat Rayfield Gen 2 UI dengan aman
local RayfieldSource = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
local Rayfield = type(RayfieldSource) == "table" and RayfieldSource or (type(RayfieldSource) == "function" and RayfieldSource()) or RayfieldSource

local Window = Rayfield:CreateWindow({
	Name = "Phantom Ball Menu",
	LoadingTitle = "Phantom Ball Automation",
	LoadingSubtitle = "Thanks Using My Script",
	ConfigurationSaving = {
		Enabled = false
	},
	KeySystem = true,
	KeySettings = {
		Title = "Phantom Ball Key System",
		Subtitle = "Enter Key to Continue",
		Note = "Key: Atomic01",
		FileName = "PhantomBallAtomicKey",
		SaveKey = false,
		GrabKeyFromSite = false,
		Key = {"Atomic01"}
	}
})

local MainTab = Window:CreateTab("Main", 4483362458)
local ClashLookTab = Window:CreateTab("Enemy Lock When Clashing", 4483362458)

-- Pengaturan Auto Parry
local isEnabled = true
local BASE_PARRY_DIST = 25
local SPEED_LEAD_FACTOR = 0.055
local PARRY_COOLDOWN = 0.30
local PARRY_LOCK_MIN_TIME = 0.30
local analogDeadzoneRadius = 190

-- Pengaturan Auto Clash (SpamBurst 4 & SpamStep 40)
local isClashEnabled = true
local CLASH_BALL_TRIGGER_DIST = 38
local CLASH_BALL_EXIT_DIST = 65
local CLASH_ENEMY_DIST = 38
local CLASH_LOCKED_ENEMY_MAX_DIST = 58
local CLASH_HOLD_TIME = 8.0
local CLASH_COOLDOWN = 0.001
local SpamBurst = 4
local SpamStep = 40

-- Pengaturan Auto Spam Manual (Tombol Bulat 100x100)
local MANUAL_SPAM_INTERVAL = 0.001
local isManualSpamGuiVisible = false
local isManualSpamActive = false

-- Pengaturan Tab Enemy Lock when clashing
local isBallEspEnabled = true
local isAutoLookClashEnabled = false
local autoLookSmoothness = 0.65
local isParryRingEnabled = false
local isTargetLockIndicatorEnabled = true

-- Pengaturan Quick Hide Menu Rayfield Gen 2
local isQuickHideVisible = true
local isRayfieldHidden = false

-- Pengaturan FPS Booster
local isFpsBoosterEnabled = false
local fpsBoosterApplied = false
local savedShadows = nil

-- State tracking
local isClashLockedOn = false
local hasParriedThisTurn = false
local parryLockTime = 0
local clashHoldUntil = 0
local lastParryTick = 0
local lastClashTick = 0
local lastManualSpamTick = 0
local lastEnemyCheckTick = 0
local lastBallSearchTick = 0
local lastEspUpdateTick = 0
local cachedBallPart = nil
local cachedEnemyChar = nil
local cachedEnemyHum = nil
local cachedEnemyRoot = nil
local cachedEnemyDist = nil
local lockedEnemyChar = nil
local lockedEnemyHum = nil
local lastBallRef = nil
local lastCharRef = nil
local prevBallPos = nil
local prevBallTick = nil
local prevDist = nil
local smoothBallSpeed = 0
local touchIdCounter = 700
local savedAutoRotate = nil

local touchTapEvent = nil
local lastTouchTapSearchTick = 0

-- Elemen ESP Jarak Bola (Hanya angka warna biru, di-attach langsung ke GameBall)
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

-- Target Lock Indicator (Highlight ringan pada lawan yang sedang dikunci saat clash)
local targetHighlight = Instance.new("Highlight")
targetHighlight.Name = "PhantomBallClashTargetHighlight"
targetHighlight.FillColor = Color3.fromRGB(255, 85, 85)
targetHighlight.OutlineColor = Color3.fromRGB(255, 210, 90)
targetHighlight.FillTransparency = 0.72
targetHighlight.OutlineTransparency = 0.10
targetHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
targetHighlight.Enabled = false

local function clearTargetLockIndicator()
	targetHighlight.Enabled = false
	targetHighlight.Adornee = nil
end

local function updateTargetLockIndicator(active, enemyChar, enemyHum)
	if not active or not isTargetLockIndicatorEnabled or not enemyChar or not enemyChar.Parent or not enemyHum or enemyHum.Health <= 0 then
		clearTargetLockIndicator()
		return
	end

	if targetHighlight.Parent ~= playerGui then
		targetHighlight.Parent = playerGui
	end
	if targetHighlight.Adornee ~= enemyChar then
		targetHighlight.Adornee = enemyChar
	end
	targetHighlight.Enabled = true
end

-- Visual Ring Radius Auto Parry Saja (Tanpa Clash Ring)
local existingRing = Workspace:FindFirstChild("PhantomBallParryRing")
if existingRing then
	existingRing:Destroy()
end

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
parryRingPart.Parent = Workspace

local parryRingMesh = Instance.new("CylinderMesh")
parryRingMesh.Scale = Vector3.new(1, 0.08, 1)
parryRingMesh.Parent = parryRingPart

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function hideParryRing()
	parryRingPart.Transparency = 1
end

local function updateParryRing(char, root, rootPos)
	if not isParryRingEnabled or not root or not root.Parent then
		hideParryRing()
		return
	end

	rayParams.FilterDescendantsInstances = {char, parryRingPart}
	local rayResult = Workspace:Raycast(rootPos, Vector3.new(0, -12, 0), rayParams)
	local floorY = rayResult and (rayResult.Position.Y + 0.08) or (rootPos.Y - 2.7)

	local parryDiam = math.max((BASE_PARRY_DIST + (smoothBallSpeed * SPEED_LEAD_FACTOR)) * 2, 4)
	parryRingPart.Size = Vector3.new(parryDiam, 0.08, parryDiam)
	parryRingPart.CFrame = CFrame.new(rootPos.X, floorY, rootPos.Z)
	parryRingPart.Transparency = 0.72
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
				if obj:IsA("PostEffect") or obj:IsA("Atmosphere") then
					obj.Enabled = false
				end
			end
		end)
		pcall(function()
			for _, obj in ipairs(Workspace:GetDescendants()) do
				if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam") then
					obj.Enabled = false
				elseif obj:IsA("BasePart") and obj ~= parryRingPart then
					obj.CastShadow = false
				end
			end
		end)
	elseif not enable and fpsBoosterApplied then
		fpsBoosterApplied = false
		pcall(function()
			if savedShadows ~= nil then
				Lighting.GlobalShadows = savedShadows
			end
		end)
		pcall(function()
			for _, obj in ipairs(Lighting:GetChildren()) do
				if obj:IsA("PostEffect") or obj:IsA("Atmosphere") then
					obj.Enabled = true
				end
			end
		end)
	end
end

local function restoreAutoRotate()
	if savedAutoRotate ~= nil then
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.AutoRotate = savedAutoRotate
		end
		savedAutoRotate = nil
	end
end

local function clearClashLock()
	isClashLockedOn = false
	clashHoldUntil = 0
	lockedEnemyChar = nil
	lockedEnemyHum = nil
	clearTargetLockIndicator()
	restoreAutoRotate()
end

local function resetParryOnly()
	hasParriedThisTurn = false
	parryLockTime = 0
	prevBallPos = nil
	prevBallTick = nil
	prevDist = nil
	smoothBallSpeed = 0
end

local function resetAllTracking()
	resetParryOnly()
	clearClashLock()
	cachedEnemyChar = nil
	cachedEnemyHum = nil
	cachedEnemyRoot = nil
	cachedEnemyDist = nil
end

local function getTouchTapEvent(now)
	if touchTapEvent and touchTapEvent.Parent then
		return touchTapEvent
	end
	touchTapEvent = nil
	if (now - lastTouchTapSearchTick) < 1.5 then
		return nil
	end
	lastTouchTapSearchTick = now

	local direct = ReplicatedStorage:FindFirstChild("TouchTap", true)
	if direct and direct:IsA("BindableEvent") then
		touchTapEvent = direct
		return direct
	end

	local guiTap = playerGui:FindFirstChild("TouchTap", true)
	if guiTap and guiTap:IsA("BindableEvent") then
		touchTapEvent = guiTap
		return guiTap
	end

	return nil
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
	if touchIdCounter > 9000 then
		touchIdCounter = 700
	end
	return touchIdCounter
end

local function fireSingleTouch(x, y)
	local tid = nextTouchId()
	pcall(function()
		VirtualInputManager:SendTouchEvent(tid, Enum.UserInputState.Begin.Value, x, y)
		VirtualInputManager:SendTouchEvent(tid, Enum.UserInputState.End.Value, x, y)
	end)
end

-- Strict 1x input untuk Auto Parry
local function triggerDeflectOnce(tapX, tapY, now)
	local tt = getTouchTapEvent(now)
	if tt then
		local ok = pcall(function()
			tt:Fire()
		end)
		if ok then
			return
		end
	end

	if tapX and tapY then
		local cam = Workspace.CurrentCamera
		if not cam or not isOverAnalog(tapX, tapY, cam.ViewportSize) then
			fireSingleTouch(tapX, tapY)
		end
	end
end

-- Clash Pintar: SpamBurst 4 x SpamStep 40 via TouchTap murni
local function triggerClashStep(now)
	local tt = getTouchTapEvent(now)
	if not tt then
		return
	end

	for _ = 1, SpamStep do
		for _ = 1, SpamBurst do
			pcall(function()
				tt:Fire()
			end)
		end
	end
end

-- Spam Manual: tetap memakai TouchTap / fallback sentuhan layar
local function triggerManualSpamStep(tapX, tapY, now)
	local tt = getTouchTapEvent(now)
	if tt then
		local ok = pcall(function()
			tt:Fire()
		end)
		if ok then
			return
		end
	end

	if tapX and tapY then
		local cam = Workspace.CurrentCamera
		if not cam or not isOverAnalog(tapX, tapY, cam.ViewportSize) then
			fireSingleTouch(tapX, tapY)
		end
	end
end

-- Cek apakah bola benar-benar sedang bergerak mengarah ke arah kamu atau mendekat saat clash
local function isBallHeadingTowardMe(ballPos, ballVel, rootPos, prevDistance, currentDistance)
	if not ballPos or not rootPos then
		return false
	end

	local toMe = rootPos - ballPos
	if toMe.Magnitude <= 0.01 then
		return false
	end

	if ballVel and ballVel.Magnitude > 1.5 then
		if ballVel.Unit:Dot(toMe.Unit) > 0.20 then
			return true
		end
	end

	if prevDistance and currentDistance < (prevDistance - 0.5) then
		return true
	end

	return false
end

-- Update ESP angka jarak bola berwarna biru
local function updateBallEsp(ball, dist, now)
	if not isBallEspEnabled or not ball or not ball.Parent or dist == math.huge then
		ballEspGui.Enabled = false
		ballEspGui.Parent = nil
		return
	end

	if ballEspGui.Parent ~= ball then
		ballEspGui.Parent = ball
	end
	ballEspGui.Enabled = true

	if (now - lastEspUpdateTick) >= 0.04 then
		lastEspUpdateTick = now
		ballEspLabel.Text = tostring(math.floor(dist + 0.5))
	end
end

-- GUI Overlay: Tombol Bulat 100x100 Auto Spam Manual + Tombol Quick Hide Menu Rayfield Gen 2
local existingGui = playerGui:FindFirstChild("PhantomBallManualSpamGui")
if existingGui then
	existingGui:Destroy()
end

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

local circleCorner = Instance.new("UICorner")
circleCorner.CornerRadius = UDim.new(1, 0)
circleCorner.Parent = spamCircleBtn

local circleStroke = Instance.new("UIStroke")
circleStroke.Color = Color3.fromRGB(255, 120, 120)
circleStroke.Thickness = 3
circleStroke.Parent = spamCircleBtn

local quickHideBtn = Instance.new("TextButton")
quickHideBtn.Name = "QuickHideMenuBtn"
quickHideBtn.Size = UDim2.fromOffset(86, 32)
quickHideBtn.AnchorPoint = Vector2.new(0.5, 0.5)
quickHideBtn.Position = UDim2.fromScale(0.50, 0.13)
quickHideBtn.BackgroundColor3 = Color3.fromRGB(26, 32, 46)
quickHideBtn.BackgroundTransparency = 0.12
quickHideBtn.Text = "HIDE UI"
quickHideBtn.TextColor3 = Color3.fromRGB(220, 238, 255)
quickHideBtn.TextSize = 12
quickHideBtn.Font = Enum.Font.GothamBold
quickHideBtn.AutoButtonColor = false
quickHideBtn.Visible = isQuickHideVisible
quickHideBtn.ZIndex = 15
quickHideBtn.Parent = screenGui

local quickHideCorner = Instance.new("UICorner")
quickHideCorner.CornerRadius = UDim.new(0, 8)
quickHideCorner.Parent = quickHideBtn

local quickHideStroke = Instance.new("UIStroke")
quickHideStroke.Color = Color3.fromRGB(70, 165, 255)
quickHideStroke.Thickness = 1.5
quickHideStroke.Parent = quickHideBtn

local function setRayfieldVisibility(hidden)
	isRayfieldHidden = hidden
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui ~= screenGui and gui ~= ballEspGui and gui:IsA("ScreenGui") and gui.Name ~= "TouchGui" then
			local nameLower = string.lower(gui.Name)
			local isLikelyUiLib = string.find(nameLower, "rayfield")
				or string.find(nameLower, "sirius")
				or string.find(nameLower, "gen2")
				or (gui.DisplayOrder >= 5 and gui.DisplayOrder < 60)

			if isLikelyUiLib then
				gui.Enabled = not hidden
			end
		end
	end
	if hidden then
		quickHideBtn.Text = "SHOW UI"
		quickHideBtn.BackgroundColor3 = Color3.fromRGB(24, 92, 52)
		quickHideStroke.Color = Color3.fromRGB(85, 210, 125)
	else
		quickHideBtn.Text = "HIDE UI"
		quickHideBtn.BackgroundColor3 = Color3.fromRGB(26, 32, 46)
		quickHideStroke.Color = Color3.fromRGB(70, 165, 255)
	end
end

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
					if not wasDragging and onTapCallback then
						onTapCallback()
					end
				end
			end)
		end
	end)

	buttonOrFrame.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			if activeInput == nil then
				activeInput = input
			end
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == activeInput then
			local delta = input.Position - dragStart
			if delta.Magnitude > 6 then
				movedFar = true
			end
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

makeDraggableAndClickable(quickHideBtn, quickHideBtn, function()
	setRayfieldVisibility(not isRayfieldHidden)
end)

-- Kontrol di Tab Main Rayfield Gen 2
MainTab:CreateSection("Auto Parry")

MainTab:CreateToggle({
	Name = "Auto Parry",
	CurrentValue = isEnabled,
	Flag = "AutoParryToggle",
	Callback = function(Value)
		isEnabled = Value
		resetAllTracking()
	end
})

MainTab:CreateSlider({
	Name = "Parry Dist",
	Range = {10, 80},
	Increment = 1,
	Suffix = " studs",
	CurrentValue = BASE_PARRY_DIST,
	Flag = "ParryRadiusSlider",
	Callback = function(Value)
		BASE_PARRY_DIST = Value
	end
})

MainTab:CreateSlider({
	Name = "Cooldown Parry",
	Range = {0.05, 2.00},
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = PARRY_COOLDOWN,
	Flag = "ParryCooldownSlider",
	Callback = function(Value)
		PARRY_COOLDOWN = Value
	end
})

MainTab:CreateSection("Auto Clash")

MainTab:CreateToggle({
	Name = "Auto Clash",
	CurrentValue = isClashEnabled,
	Flag = "AutoClashToggle",
	Callback = function(Value)
		isClashEnabled = Value
		clearClashLock()
	end
})

MainTab:CreateSlider({
	Name = "Distance Ball For Clashing",
	Range = {10, 80},
	Increment = 1,
	Suffix = " studs",
	CurrentValue = CLASH_BALL_TRIGGER_DIST,
	Flag = "ClashBallDistSlider",
	Callback = function(Value)
		CLASH_BALL_TRIGGER_DIST = Value
		if CLASH_BALL_EXIT_DIST < (Value + 27) then
			CLASH_BALL_EXIT_DIST = Value + 27
		end
	end
})

MainTab:CreateSlider({
	Name = "Enemy Distance For Clashing",
	Range = {10, 80},
	Increment = 1,
	Suffix = " studs",
	CurrentValue = CLASH_ENEMY_DIST,
	Flag = "ClashEnemyDistSlider",
	Callback = function(Value)
		CLASH_ENEMY_DIST = Value
		if CLASH_LOCKED_ENEMY_MAX_DIST < (Value + 20) then
			CLASH_LOCKED_ENEMY_MAX_DIST = Value + 20
		end
	end
})

MainTab:CreateSlider({
	Name = "Interval Auto Clash",
	Range = {0.001, 0.100},
	Increment = 0.001,
	Suffix = "s",
	CurrentValue = CLASH_COOLDOWN,
	Flag = "ClashCooldownSlider",
	Callback = function(Value)
		CLASH_COOLDOWN = Value
	end
})

MainTab:CreateSection("FPS & Controls")

MainTab:CreateToggle({
	Name = "FPS Booster",
	CurrentValue = isFpsBoosterEnabled,
	Flag = "FpsBoosterToggle",
	Callback = function(Value)
		isFpsBoosterEnabled = Value
		applyFpsBooster(Value)
	end
})

MainTab:CreateToggle({
	Name = "Quick Hide Button",
	CurrentValue = isQuickHideVisible,
	Flag = "QuickHideButtonToggle",
	Callback = function(Value)
		isQuickHideVisible = Value
		quickHideBtn.Visible = Value
		if not Value and isRayfieldHidden then
			setRayfieldVisibility(false)
		end
	end
})

MainTab:CreateButton({
	Name = "Auto Spam GUI",
	Callback = function()
		isManualSpamGuiVisible = not isManualSpamGuiVisible
		if not isManualSpamGuiVisible then
			isManualSpamActive = false
		end
		refreshManualSpamUI()
	end
})

-- Kontrol Terpisah di Tab Enemy Lock when clashing Rayfield Gen 2
ClashLookTab:CreateSection("Clash Look & Target Lock")

ClashLookTab:CreateToggle({
	Name = "Auto Look Enemy (Clash Only)",
	CurrentValue = isAutoLookClashEnabled,
	Flag = "AutoLookClashEnemyToggle",
	Callback = function(Value)
		isAutoLookClashEnabled = Value
		if not Value then
			restoreAutoRotate()
		end
	end
})

ClashLookTab:CreateSlider({
	Name = "Auto Look Smoothness",
	Range = {0.10, 1.00},
	Increment = 0.05,
	Suffix = "",
	CurrentValue = autoLookSmoothness,
	Flag = "AutoLookSmoothnessSlider",
	Callback = function(Value)
		autoLookSmoothness = Value
	end
})

ClashLookTab:CreateToggle({
	Name = "Target Lock Indicator",
	CurrentValue = isTargetLockIndicatorEnabled,
	Flag = "TargetLockIndicatorToggle",
	Callback = function(Value)
		isTargetLockIndicatorEnabled = Value
		if not Value then
			clearTargetLockIndicator()
		end
	end
})

ClashLookTab:CreateSection("ESP Ball & Auto Parry Ring")

ClashLookTab:CreateToggle({
	Name = "ESP Ball Distance (Blue)",
	CurrentValue = isBallEspEnabled,
	Flag = "BallDistanceEspToggle",
	Callback = function(Value)
		isBallEspEnabled = Value
		if not Value then
			ballEspGui.Enabled = false
			ballEspGui.Parent = nil
		end
	end
})

ClashLookTab:CreateSlider({
	Name = "ESP Text Size",
	Range = {16, 36},
	Increment = 1,
	Suffix = " px",
	CurrentValue = ballEspLabel.TextSize,
	Flag = "BallEspSizeSlider",
	Callback = function(Value)
		ballEspLabel.TextSize = Value
	end
})

ClashLookTab:CreateToggle({
	Name = "Visual Ring Radius (Auto Parry)",
	CurrentValue = isParryRingEnabled,
	Flag = "VisualParryRingToggle",
	Callback = function(Value)
		isParryRingEnabled = Value
		if not Value then
			hideParryRing()
		end
	end
})

local function isLockedEnemyAliveAndNear(rootPos)
	if not lockedEnemyChar or not lockedEnemyChar.Parent or not lockedEnemyHum or lockedEnemyHum.Health <= 0 then
		return false
	end
	local eRoot = lockedEnemyChar:FindFirstChild("HumanoidRootPart")
	return eRoot and ((eRoot.Position - rootPos).Magnitude <= CLASH_LOCKED_ENEMY_MAX_DIST) or false
end

local function findClashEnemy(rootPos, now, myChar)
	if (now - lastEnemyCheckTick) < 0.04 and cachedEnemyChar and cachedEnemyChar.Parent and cachedEnemyChar ~= myChar and cachedEnemyHum and cachedEnemyHum.Health > 0 and cachedEnemyRoot and cachedEnemyRoot.Parent then
		local d = (cachedEnemyRoot.Position - rootPos).Magnitude
		if d <= CLASH_ENEMY_DIST then
			cachedEnemyDist = d
			return true, cachedEnemyChar, cachedEnemyHum, cachedEnemyRoot, d
		end
	end
	lastEnemyCheckTick = now

	local bestChar, bestHum, bestRoot, bestDist = nil, nil, nil, CLASH_ENEMY_DIST

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and plr.Character ~= myChar then
			local eChar = plr.Character
			local eRoot = eChar:FindFirstChild("HumanoidRootPart")
			local eHum = eChar:FindFirstChildOfClass("Humanoid")
			if eRoot and eHum and eHum.Health > 0 then
				local dMe = (eRoot.Position - rootPos).Magnitude
				if dMe <= bestDist then
					bestDist = dMe
					bestChar = eChar
					bestHum = eHum
					bestRoot = eRoot
				end
			end
		end
	end

	cachedEnemyChar = bestChar
	cachedEnemyHum = bestHum
	cachedEnemyRoot = bestRoot
	cachedEnemyDist = bestChar and bestDist or nil
	return (bestChar ~= nil), bestChar, bestHum, bestRoot, cachedEnemyDist
end

local function resolveBallTarget(obj)
	if not obj then
		return nil
	end
	if obj:IsA("BasePart") then
		return obj
	end
	if obj:IsA("Model") then
		if obj.PrimaryPart then
			return obj.PrimaryPart
		end
		return obj:FindFirstChildWhichIsA("BasePart", true)
	end
	return obj:FindFirstChildWhichIsA("BasePart", true)
end

local function findGameBall(now)
	if cachedBallPart and cachedBallPart.Parent and cachedBallPart:IsDescendantOf(Workspace) then
		return cachedBallPart
	end
	cachedBallPart = nil

	if (now - lastBallSearchTick) < 0.25 then
		return nil
	end
	lastBallSearchTick = now

	local gameBallObj = Workspace:FindFirstChild("GameBall") or Workspace:FindFirstChild("GameBall", true)
	local p = resolveBallTarget(gameBallObj)
	if p then
		cachedBallPart = p
		return p
	end

	return nil
end

-- RenderStepped khusus untuk rotasi badan + kamera ke arah lawan saat Clash aktif
RunService.RenderStepped:Connect(function()
	if not isAutoLookClashEnabled or not isClashLockedOn then
		restoreAutoRotate()
		return
	end

	local char = player.Character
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

	local alpha = math.clamp(autoLookSmoothness, 0.05, 1.0)
	local flatTarget = Vector3.new(ePos.X, rootPos.Y, ePos.Z)
	if (flatTarget - rootPos).Magnitude > 0.15 then
		local targetBodyCF = CFrame.lookAt(rootPos, flatTarget)
		root.CFrame = root.CFrame:Lerp(targetBodyCF, alpha)
	end

	local cam = Workspace.CurrentCamera
	if cam then
		local camPos = cam.CFrame.Position
		local aimPos = ePos + Vector3.new(0, 1.5, 0)
		if (aimPos - camPos).Magnitude > 0.2 then
			local targetCamCF = CFrame.lookAt(camPos, aimPos)
			cam.CFrame = cam.CFrame:Lerp(targetCamCF, alpha)
		end
	end
end)

RunService.Heartbeat:Connect(function()
	local now = os.clock()

	if not isEnabled and not isClashEnabled and not isManualSpamActive and not isBallEspEnabled and not isParryRingEnabled then
		updateBallEsp(nil, math.huge, now)
		hideParryRing()
		clearTargetLockIndicator()
		return
	end

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not root or not humanoid or humanoid.Health <= 0 then
		lastCharRef = char
		isManualSpamActive = false
		refreshManualSpamUI()
		resetAllTracking()
		updateBallEsp(nil, math.huge, now)
		hideParryRing()
		return
	end

	if char ~= lastCharRef then
		lastCharRef = char
		isManualSpamActive = false
		refreshManualSpamUI()
		resetAllTracking()
		if isFpsBoosterEnabled then
			fpsBoosterApplied = false
			applyFpsBooster(true)
		end
	end

	local rootPos = root.Position
	local absPos = spamCircleBtn.AbsolutePosition
	local absSize = spamCircleBtn.AbsoluteSize
	local tapX = absPos.X + (absSize.X * 0.5)
	local tapY = absPos.Y + (absSize.Y * 0.5)

	local ball = findGameBall(now)
	local ballExists = (ball ~= nil and ball.Parent ~= nil)
	local ballPos = ballExists and ball.Position or nil
	local vel = Vector3.zero
	local dist = ballExists and (rootPos - ballPos).Magnitude or math.huge
	local movingToward = false
	local dynamicDist = BASE_PARRY_DIST

	updateBallEsp(ball, dist, now)
	updateParryRing(char, root, rootPos)

	if isManualSpamActive then
		clearTargetLockIndicator()
		if (now - lastManualSpamTick) >= MANUAL_SPAM_INTERVAL then
			lastManualSpamTick = now
			triggerManualSpamStep(tapX, tapY, now)
		end
		return
	end

	if ballExists then
		local ballRespawned = (ball ~= lastBallRef)
			or (prevBallPos ~= nil and (ballPos - prevBallPos).Magnitude > 220)
			or (prevBallTick ~= nil and (now - prevBallTick) > 1.0)

		if ballRespawned then
			lastBallRef = ball
			resetParryOnly()
			prevBallPos = ballPos
			prevBallTick = now
		else
			local toPlayer = rootPos - ballPos
			dist = toPlayer.Magnitude

			vel = ball.AssemblyLinearVelocity
			if vel.Magnitude < 2 and prevBallPos and prevBallTick then
				local dt = math.max(now - prevBallTick, 0.001)
				vel = (ballPos - prevBallPos) / dt
			end
			prevBallPos = ballPos
			prevBallTick = now

			smoothBallSpeed = smoothBallSpeed * 0.65 + vel.Magnitude * 0.35
			dynamicDist = BASE_PARRY_DIST + (smoothBallSpeed * SPEED_LEAD_FACTOR)

			local dotToMe = (dist > 0.01 and vel.Magnitude > 0.5) and vel.Unit:Dot(toPlayer.Unit) or 0
			movingToward = dotToMe > 0.35

			local movingAwayHard = (prevDist ~= nil) and (dist > prevDist + 10.0)
			local movingAwaySoft = (prevDist ~= nil) and (dist > prevDist + 2.5)
			prevDist = dist

			if isClashLockedOn and movingAwayHard and (dotToMe < -0.45) then
				clearClashLock()
			end

			if hasParriedThisTurn and (now - parryLockTime) >= PARRY_LOCK_MIN_TIME then
				if dist > (dynamicDist + 18) or (movingAwaySoft and not movingToward) then
					hasParriedThisTurn = false
				end
			end
		end
	else
		lastBallRef = nil
		resetParryOnly()
	end

	local hasEnemy, eChar, eHum = findClashEnemy(rootPos, now, char)

	if isClashEnabled then
		local ballOutOfRange = (not ballExists) or (dist > CLASH_BALL_EXIT_DIST)
		local enemyInvalid = not isLockedEnemyAliveAndNear(rootPos)

		if isClashLockedOn and (enemyInvalid or ballOutOfRange or now >= clashHoldUntil) then
			clearClashLock()
		end

		local ballAimedAtMe = ballExists and isBallHeadingTowardMe(ballPos, vel, rootPos, prevDist, dist)

		if (not isClashLockedOn) and hasEnemy and ballExists and ballAimedAtMe and (dist <= CLASH_BALL_TRIGGER_DIST) then
			isClashLockedOn = true
			lockedEnemyChar = eChar
			lockedEnemyHum = eHum
			clashHoldUntil = now + CLASH_HOLD_TIME
		elseif isClashLockedOn and isLockedEnemyAliveAndNear(rootPos) and ballExists and (dist <= CLASH_BALL_EXIT_DIST) then
			if ballAimedAtMe or (prevDist and dist < prevDist) then
				clashHoldUntil = now + CLASH_HOLD_TIME
			end
		end

		local activeClash = isClashLockedOn
			and isLockedEnemyAliveAndNear(rootPos)
			and ballExists
			and (dist <= CLASH_BALL_EXIT_DIST)
			and (now < clashHoldUntil)

		updateTargetLockIndicator(activeClash, lockedEnemyChar, lockedEnemyHum)

		if activeClash then
			if (now - lastClashTick) >= CLASH_COOLDOWN then
				lastClashTick = now
				triggerClashStep(now)
			end
			return
		end
	else
		clearClashLock()
	end

	if isEnabled and ballExists and not hasParriedThisTurn and movingToward and dist <= dynamicDist and (now - lastParryTick) >= PARRY_COOLDOWN then
		hasParriedThisTurn = true
		parryLockTime = now
		lastParryTick = now
		triggerDeflectOnce(tapX, tapY, now)
	end
end)

refreshManualSpamUI()
