--[[ Phantom Lupa v6 ]]

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera

local Fluent           = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local SaveManager      = loadstring(game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/SaveManager.lua"))()
local InterfaceManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/InterfaceManager.lua"))()

local MULTIPLIER       = 1
local DELAY            = 0
local SPAM_DISTANCE    = 34.3
local CLICKS_PER_FRAME = 6

-- remotes

local TSFolder   = ReplicatedStorage:FindFirstChild("TS")
local Remotes    = ReplicatedStorage:FindFirstChild("Remotes")
local GenRemotes = TSFolder and TSFolder:FindFirstChild("GeneratedNetworkRemotes")
local abilFolder = TSFolder and TSFolder:FindFirstChild("Abilities")

local function safeReq(module)
    if not (module and module:IsA("ModuleScript")) then return nil end
    if type(require) ~= "function" then return nil end
    local ok, result = pcall(require, module)
    return ok and result or nil
end

local Deflect = (abilFolder and safeReq(abilFolder:FindFirstChild("DeflectAbility")) or {}).DeflectAbility or {}

local function refreshRefs()
    if not (TSFolder and TSFolder.Parent) then
        TSFolder   = ReplicatedStorage:FindFirstChild("TS")
        GenRemotes = TSFolder and TSFolder:FindFirstChild("GeneratedNetworkRemotes")
        abilFolder = TSFolder and TSFolder:FindFirstChild("Abilities")
        if abilFolder then
            Deflect = (safeReq(abilFolder:FindFirstChild("DeflectAbility")) or {}).DeflectAbility or {}
        end
    end
    if not (Remotes and Remotes.Parent) then
        Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    end
end

local function validRemote(remote)
    return typeof(remote) == "Instance" and remote.Parent ~= nil and remote:IsA("RemoteEvent")
end

local parryR, parryMode, parryInit, parryPath = nil, "buffer", false, nil

local function cacheRemote(remote, mode)
    if not validRemote(remote) then return nil end
    if remote.Name == "RE_1" then mode = "event" end
    parryR, parryMode = remote, mode
    parryPath = { folder = remote.Parent, name = remote.Name, fullName = remote:GetFullName() }
    return remote, mode
end

local function resolveRemote()
    refreshRefs()
    if parryR and (not parryR.Parent or not parryR:IsA("RemoteEvent")) then
        parryR, parryMode, parryInit, parryPath = nil, "buffer", false, nil
    end
    if validRemote(parryR) then return parryR, parryMode end

    parryR = nil

    local touchTap = ReplicatedStorage and ReplicatedStorage:FindFirstChild("TouchTap") or nil
    if not touchTap or not touchTap:IsA("BindableEvent") or type(getconnections) ~= "function" then
        return nil
    end

    local okConnections, connections = pcall(getconnections, touchTap.Event)
    if not okConnections or type(connections) ~= "table" then
        return nil
    end

    for _, connection in ipairs(connections) do
        local fn = connection.Function
        if type(fn) == "function" then
            if type(getfenv) == "function" then
                local okEnv, env = pcall(getfenv, fn)
                if okEnv and type(env) == "table" then
                    local globalEnv = rawget(env, "_G")
                    local did2 = type(globalEnv) == "table" and rawget(globalEnv, "did2") or nil
                    if validRemote(did2) then
                        return cacheRemote(did2, "buffer")
                    end
                end
            end

            if debug and type(debug.getupvalues) == "function" then
                local okUps, upvalues = pcall(debug.getupvalues, fn)
                if okUps and type(upvalues) == "table" then
                    for _, value in pairs(upvalues) do
                        if type(value) == "table" and rawget(value, "Owner") == LocalPlayer and rawget(value, "BaseDistance") == 8.5 then
                            local did = rawget(value, "did")
                            if validRemote(did) then
                                return cacheRemote(did, "buffer")
                            end
                        end
                    end
                end
            end
        end
    end

    return nil
end

local function probeNamedRemoteEvents()
    local pools = {
        { Remotes,    { "did", "RE_Deflect", "Deflect" } },
        { GenRemotes, { "RE_1", "RE_Deflect" } },
        { TSFolder,   { "Deflect", "RE_Deflect" } },
    }
    for _, pool in ipairs(pools) do
        local folder, names = pool[1], pool[2]
        if folder then
            for _, name in ipairs(names) do
                local r = folder:FindFirstChild(name)
                if validRemote(r) then
                    return cacheRemote(r, (r.Name == "RE_1") and "event" or "buffer")
                end
            end
        end
    end
    return nil
end

local cooldownFrame = nil
local function getCooldownFrame()
    if cooldownFrame and cooldownFrame.Parent then return cooldownFrame end
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local ok, frame = pcall(function()
        local iface   = pg:FindFirstChild("Interface", true)
        local hud     = iface:FindFirstChild("HUD", true)
        local bottom  = hud:FindFirstChild("Bottom", true)
        local deflect = bottom:FindFirstChild("Deflect", true)
        local btn     = deflect:FindFirstChild("Button", true)
        local clip    = btn:FindFirstChild("CooldownClipping", true)
        return clip:FindFirstChild("Cooldown", true)
    end)
    if ok and frame then cooldownFrame = frame end
    return cooldownFrame
end

local function sameSize(a, b)
    if not (a and b) then return false end
    return a.X.Scale == b.X.Scale and a.X.Offset == b.X.Offset
       and a.Y.Scale == b.Y.Scale and a.Y.Offset == b.Y.Offset
end

local probingRemote = false
local function probeByCooldown()
    if probingRemote or not Remotes then return nil end
    probingRemote = true
    local cf = getCooldownFrame()
    if not cf then probingRemote = false; return nil end

    local baseline = cf.Size
    local children = Remotes:GetChildren()

    local order, seen = {}, {}
    for _, name in ipairs({ "ReqDef", "NS_PaF" }) do
        local v = Remotes:FindFirstChild(name)
        if v and v:IsA("RemoteEvent") then
            order[#order + 1] = v
            seen[v] = true
        end
    end
    for _, v in ipairs(children) do
        if not seen[v] and v:IsA("RemoteEvent") then
            order[#order + 1] = v
            seen[v] = true
        end
    end

    for _, v in ipairs(order) do
        if type(buffer) == "table" then
            local p2
            if type(buffer.fromstring) == "function" then
                p2 = buffer.fromstring("\2")
            elseif type(buffer.create) == "function" and type(buffer.writeu8) == "function" then
                p2 = buffer.create(1); buffer.writeu8(p2, 0, 2)
            end
            if p2 then pcall(function() v:FireServer(p2) end) end
            task.wait(0.03)
            local p1
            if type(buffer.fromstring) == "function" then
                p1 = buffer.fromstring("\1")
            elseif type(buffer.create) == "function" and type(buffer.writeu8) == "function" then
                p1 = buffer.create(1); buffer.writeu8(p1, 0, 1)
            end
            if p1 then pcall(function() v:FireServer(p1) end) end
            task.wait(0.08)
            if not sameSize(cf.Size, baseline) then
                probingRemote = false
                return cacheRemote(v, "buffer")
            end
        end
    end

    probingRemote = false
    return nil
end

local function initParry()
    if parryInit then return true end
    local r, m = resolveRemote() or probeNamedRemoteEvents()
    if not r then return false end
    if m == "event" then parryInit = true; return true end
    local p
    if type(buffer) == "table" then
        if type(buffer.fromstring) == "function" then
            p = buffer.fromstring("\2")
        elseif type(buffer.create) == "function" and type(buffer.writeu8) == "function" then
            p = buffer.create(1); buffer.writeu8(p, 0, 2)
        end
    end
    if not p then return false end
    parryInit = pcall(r.FireServer, r, p)
    return parryInit
end

local _buf1, _buf2
local function initBufs()
    if type(buffer) ~= "table" then return end
    if type(buffer.fromstring) == "function" then
        _buf1 = buffer.fromstring("\1")
        _buf2 = buffer.fromstring("\2")
    elseif type(buffer.create) == "function" and type(buffer.writeu8) == "function" then
        _buf1 = buffer.create(1); buffer.writeu8(_buf1, 0, 1)
        _buf2 = buffer.create(1); buffer.writeu8(_buf2, 0, 2)
    end
end
initBufs()

local function makeBuf(flag)
    return flag == 2 and _buf2 or _buf1
end

local warnLast, warnGap = 0, 5
local function phantomWarn(tag, message)
    local t = os.clock()
    if (t - warnLast) < warnGap then return end
    warnLast = t
    warn(("[lupa] %s: %s"):format(tag, tostring(message)))
end

local function fireParry(remote, mode, flag)
    if not validRemote(remote) then return false end
    if mode == "event" then
        local ok, err = pcall(remote.FireServer, remote)
        if not ok then phantomWarn("fireParry.event", err) end
        return ok
    end
    local p = makeBuf(flag or 1)
    if not p then return false end
    if not pcall(initParry) then
        phantomWarn("fireParry.init", "init falhou")
        return false
    end
    local ok, err = pcall(remote.FireServer, remote, p)
    if not ok then phantomWarn("fireParry.fire", err) end
    return ok
end

local apResolveCache, spamResolveCache, spamCooldownUntil = 0, 0, 0

local function sendParry()
    local r, m = parryR, parryMode
    local t = os.clock()
    if (not validRemote(r)) or (t - apResolveCache) > 3.0 then
        r, m = resolveRemote()
        apResolveCache = t
    end
    if not r then return false end
    if not fireParry(r, m, 1) then
        apResolveCache = 0
        return false
    end
    return true
end

local function sendSpam()
    local t = os.clock()
    if t < spamCooldownUntil then return false end
    local r, m = parryR, parryMode
    if (not (r and r.Parent and r:IsA("RemoteEvent"))) or (t - spamResolveCache) > 3.0 then
        r, m = resolveRemote()
        spamResolveCache = t
    end
    if not r then
        r, m = probeNamedRemoteEvents()
        if not r then
            r, m = probeByCooldown()
            if not r then
                parryR, parryMode, parryInit, parryPath = nil, nil, false, nil
                return false
            end
        end
    end
    if not fireParry(r, m, 1) then
        spamCooldownUntil = t + 0.25
        parryR, parryMode, parryInit, parryPath = nil, nil, false, nil
        return false
    end
    return true
end

local function fireServerCode() return sendSpam() end

local function fireServerCodeFast()
    for _ = 1, CLICKS_PER_FRAME do
        sendSpam()
    end
end

-- state

local detectionDistance     = 28
local distanceIncrement     = 1.5
local maxDistanceIncrement  = 5
local incrementBonus        = 0
local spamDetectionDistance = SPAM_DISTANCE

local function n(value, fallback) return (type(value) == "number" and value) or (tonumber(value) or fallback) end

local playerDetectors        = {}
local playerDetectorCooldowns = {}

local isSpamming     = false
local isCameraLocked = false
local spamConnection = nil
local cameraResetDone = true

local lastDetectedBall = nil

local AutoParryEnabled  = false
local AutoSpamEnabled   = false
local CameraLockEnabled = false

-- window

local Window = Fluent:CreateWindow({
    Title       = "Phantom Ball",
    SubTitle    = "OceviaHub or discord.gg/vN59SU2bZr",
    TabWidth    = 160,
    Size        = UDim2.fromOffset(580, 460),
    Acrylic     = true,
    Theme       = "Darker",
    MinimizeKey = Enum.KeyCode.LeftControl,
})

local Tabs = {
    Main     = Window:AddTab({ Title = "Main Features", Icon = "zap"      }),
    Settings = Window:AddTab({ Title = "Settings",      Icon = "settings" }),
    Info     = Window:AddTab({ Title = "Information",   Icon = "info"     }),
}

local AutoParrySection = Tabs.Main:AddSection("Auto Parry")

local AutoParryToggle = Tabs.Main:AddToggle("AutoParry", {
    Title       = "Auto Parry",
    Description = "Automatically parry the ball at 26m distance",
    Default     = false,
    Callback    = function(value)
        AutoParryEnabled = value
        Fluent:Notify({
            Title    = "Auto Parry",
            Content  = value and "Enabled \u{2713}" or "Disabled \u{2717}",
            Duration = 3,
        })
    end,
})

Tabs.Main:AddButton({
    Title       = "Show Manual Spam",
    Description = "Abre a GUI flutuante de Manual Spam",
    Callback    = function()
        local gui = _G.__phantomMiniGui
        if gui then
            gui.Enabled = not gui.Enabled
            Fluent:Notify({
                Title    = "Manual Spam",
                Content  = gui.Enabled and "GUI visível" or "GUI oculta",
                Duration = 2,
            })
        else
            Fluent:Notify({
                Title    = "Manual Spam",
                Content  = "GUI ainda não foi criada",
                Duration = 3,
            })
        end
    end,
})

local SpamSection = Tabs.Main:AddSection("Auto Spam Features")

local function setAutoSpam(enabled)
    AutoSpamEnabled = enabled
    if not enabled and spamConnection and not isSpamByMe then
        spamConnection:Disconnect()
        spamConnection = nil
        isSpamming     = false
    end
end

local AutoSpamToggle = Tabs.Main:AddToggle("AutoSpam", {
    Title       = "Auto Spam",
    Description = "Spam parry when ball detected at " .. SPAM_DISTANCE .. "m",
    Default     = false,
    Callback    = function(value)
        setAutoSpam(value)
        Fluent:Notify({
            Title    = "Auto Spam",
            Content  = value and "Enabled" or "Disabled",
            Duration = 3,
        })
    end,
})

-- spam-by-me GUI

local isSpamByMe = false

local C_MINI = {
    bg       = Color3.fromRGB(14, 14, 34),
    card     = Color3.fromRGB(20, 20, 44),
    accent   = Color3.fromRGB(99, 102, 241),
    accentPx = Color3.fromRGB(139, 92, 246),
    red      = Color3.fromRGB(239, 68, 68),
    green    = Color3.fromRGB(34, 197, 94),
    subtext  = Color3.fromRGB(140, 140, 200),
}

local MINI_W, MINI_H = 120, 90

local function twPlay(obj, t, props)
    local tw = TweenService:Create(obj, TweenInfo.new(t, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end

local spamScreenGui = Instance.new("ScreenGui")
spamScreenGui.Name           = "PhantomUISystem"
spamScreenGui.ResetOnSpawn   = false
spamScreenGui.IgnoreGuiInset = true
spamScreenGui.DisplayOrder   = 50
spamScreenGui.Enabled        = false
spamScreenGui.Parent         = LocalPlayer:WaitForChild("PlayerGui")
_G.__phantomMiniGui = spamScreenGui
local screenGui = spamScreenGui

local miniVisibleX = workspace.CurrentCamera.ViewportSize.X - MINI_W - 14
local miniVisibleY = workspace.CurrentCamera.ViewportSize.Y / 2 - MINI_H / 2

local miniGui = Instance.new("Frame")
miniGui.Name                   = "PhantomSpamMini"
miniGui.Size                   = UDim2.fromOffset(MINI_W, MINI_H)
miniGui.Position               = UDim2.fromOffset(miniVisibleX, miniVisibleY)
miniGui.BackgroundColor3       = C_MINI.bg
miniGui.BackgroundTransparency = 0.1
miniGui.BorderSizePixel        = 0
miniGui.ZIndex                 = 15
miniGui.Parent                 = screenGui
Instance.new("UICorner", miniGui).CornerRadius = UDim.new(0, 14)

local miniGlow = Instance.new("Frame", miniGui)
miniGlow.Size                   = UDim2.new(1, 8, 1, 8)
miniGlow.Position               = UDim2.new(0, -4, 0, -4)
miniGlow.BackgroundColor3       = C_MINI.accent
miniGlow.BackgroundTransparency = 0.92
miniGlow.BorderSizePixel        = 0
miniGlow.ZIndex                 = 14
Instance.new("UICorner", miniGlow).CornerRadius = UDim.new(0, 18)

local miniStroke = Instance.new("UIStroke")
miniStroke.Color      = C_MINI.accent
miniStroke.Thickness  = 1.5
miniStroke.Parent     = miniGui

local GRAD_COLORS = {
    Color3.fromRGB(56,  189, 248),
    Color3.fromRGB(139, 92,  246),
    Color3.fromRGB(236, 72,  153),
}
local grad = Instance.new("UIGradient")
grad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0,   GRAD_COLORS[1]),
    ColorSequenceKeypoint.new(0.5, GRAD_COLORS[2]),
    ColorSequenceKeypoint.new(1,   GRAD_COLORS[3]),
})
grad.Rotation = 0
grad.Parent   = miniStroke

local miniTitleBar = Instance.new("Frame")
miniTitleBar.Size                   = UDim2.new(1, 0, 0, 26)
miniTitleBar.BackgroundColor3       = Color3.fromRGB(20, 20, 46)
miniTitleBar.BackgroundTransparency = 0.05
miniTitleBar.BorderSizePixel        = 0
miniTitleBar.ZIndex                 = 16
miniTitleBar.Parent                 = miniGui
miniTitleBar.Active                 = true
Instance.new("UICorner", miniTitleBar).CornerRadius = UDim.new(0, 14)

local miniTFill = Instance.new("Frame")
miniTFill.Size                   = UDim2.new(1, 0, 0, 12)
miniTFill.Position               = UDim2.new(0, 0, 1, -12)
miniTFill.BackgroundColor3       = Color3.fromRGB(20, 20, 46)
miniTFill.BackgroundTransparency = 0.05
miniTFill.BorderSizePixel        = 0
miniTFill.ZIndex                 = 16
miniTFill.Parent                 = miniTitleBar

local miniAccent = Instance.new("Frame", miniTitleBar)
miniAccent.Size             = UDim2.new(0.5, 0, 0, 2)
miniAccent.Position         = UDim2.new(0.25, 0, 0, 0)
miniAccent.BackgroundColor3 = C_MINI.accentPx
miniAccent.BorderSizePixel  = 0
miniAccent.ZIndex           = 17
Instance.new("UICorner", miniAccent).CornerRadius = UDim.new(1, 0)

local miniTitle = Instance.new("TextLabel")
miniTitle.Size                   = UDim2.new(1, -8, 1, 0)
miniTitle.Position               = UDim2.new(0, 8, 0, 0)
miniTitle.BackgroundTransparency = 1
miniTitle.Text                   = "Spam"
miniTitle.TextColor3             = C_MINI.subtext
miniTitle.TextScaled             = true
miniTitle.Font                   = Enum.Font.GothamBold
miniTitle.ZIndex                 = 17
miniTitle.Parent                 = miniTitleBar

local spamBtn = Instance.new("TextButton")
spamBtn.Size                   = UDim2.new(1, -16, 0, 48)
spamBtn.Position               = UDim2.new(0, 8, 0, 32)
spamBtn.BackgroundColor3       = C_MINI.red
spamBtn.BackgroundTransparency = 0.1
spamBtn.BorderSizePixel        = 0
spamBtn.Text                   = "OFF"
spamBtn.TextColor3             = Color3.new(1, 1, 1)
spamBtn.TextSize               = 24
spamBtn.Font                   = Enum.Font.GothamBold
spamBtn.ZIndex                 = 16
spamBtn.Parent                 = miniGui
spamBtn.Active                 = true
Instance.new("UICorner", spamBtn).CornerRadius = UDim.new(0, 10)

local function setSpam(value)
    isSpamByMe = value and true or false
    spamBtn.Text = value and "ON" or "OFF"
    twPlay(spamBtn, 0.25, {BackgroundColor3 = value and C_MINI.green or C_MINI.red})
    twPlay(spamBtn, 0.08, {Size = UDim2.new(1, -22, 0, 44)})
    task.delay(0.08, function()
        twPlay(spamBtn, 0.28, {Size = UDim2.new(1, -16, 0, 48)})
    end)
end

spamBtn.Activated:Connect(function()
    setSpam(not isSpamByMe)
end)

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.F then
        setSpam(not isSpamByMe)
    end
end)

-- drag

local dragState = "Idle"
local dragInput = nil
local dragOffX, dragOffY    = 0, 0
local startPosX, startPosY = 0, 0

miniTitleBar.InputBegan:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1
    and input.UserInputType ~= Enum.UserInputType.Touch then return end
    if dragState ~= "Idle" then return end
    dragState = "Pressed"
    local abs = miniGui.AbsolutePosition
    dragOffX = input.Position.X - abs.X
    dragOffY = input.Position.Y - abs.Y
    startPosX = input.Position.X
    startPosY = input.Position.Y
    dragInput = input
end)

UserInputService.InputChanged:Connect(function(input)
    if dragState == "Idle" then return end
    if input ~= dragInput then return end
    if input.UserInputType ~= Enum.UserInputType.MouseMovement
    and input.UserInputType ~= Enum.UserInputType.Touch then return end
    local dx = input.Position.X - startPosX
    local dy = input.Position.Y - startPosY
    if dragState == "Pressed" then
        if Vector2.new(dx, dy).Magnitude >= 10 then
            dragState = "Dragging"
        else
            return
        end
    end
    if dragState == "Dragging" then
        local vp = workspace.CurrentCamera.ViewportSize
        local sz = miniGui.AbsoluteSize
        miniGui.Position = UDim2.new(
            0, math.clamp(input.Position.X - dragOffX, 0, vp.X - sz.X),
            0, math.clamp(input.Position.Y - dragOffY, 0, vp.Y - sz.Y)
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input ~= dragInput then return end
    if dragState == "Idle" then return end
    dragState = "Idle"
    dragInput = nil
end)

task.spawn(function()
    while screenGui.Parent do
        for off = 0, 1, 0.004 do
            if not (screenGui.Parent and miniStroke.Parent) then return end
            grad.Offset = Vector2.new(off, 0)
            task.wait(0.03)
        end
    end
end)

-- camera

local CameraSection = Tabs.Main:AddSection("Camera Features")

local CameraLockToggle = Tabs.Main:AddToggle("CameraLock", {
    Title       = "Camera Lock",
    Description = "Lock camera on nearest player during spam",
    Default     = false,
    Callback    = function(value)
        CameraLockEnabled = value
        if not value then
            if LocalPlayer.Character then
                Camera.CameraSubject = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            end
            Camera.CameraType = Enum.CameraType.Custom
            cameraResetDone   = true
        end
        Fluent:Notify({ Title = "Camera Lock", Content = value and "Enabled" or "Disabled", Duration = 3 })
    end,
})

-- settings

local SettingsSection = Tabs.Settings:AddSection("Detection Settings")

local DistanceSlider = Tabs.Settings:AddSlider("DetectionDistance", {
    Title       = "Autoparry Detection Distance",
    Description = "Starting detection range in studs",
    Default     = 28,
    Min         = 15,
    Max         = 50,
    Rounding    = 1,
    Callback    = function(value) detectionDistance = tonumber(value) or 28 end,
})

local SpamDistanceSlider = Tabs.Settings:AddSlider("SpamDistance", {
    Title       = "Spam Detection Distance",
    Description = "Distance for spam activation",
    Default     = SPAM_DISTANCE,
    Min         = 20,
    Max         = 50,
    Rounding    = 1,
    Callback    = function(value) spamDetectionDistance = tonumber(value) or SPAM_DISTANCE end,
})

Tabs.Settings:AddButton({
    Title       = "Reset All Distances",
    Description = "Reset detection distances to default",
    Callback    = function()
        detectionDistance     = 28
        distanceIncrement     = 1.5
        incrementBonus        = 0
        spamDetectionDistance = SPAM_DISTANCE
        pcall(function() DistanceSlider:SetValue(28) end)
        pcall(function() SpamDistanceSlider:SetValue(SPAM_DISTANCE) end)
        Fluent:Notify({ Title = "Reset Complete", Content = "All distances reset to default", Duration = 3 })
    end,
})

-- info

Tabs.Info:AddParagraph({
    Title   = "About Phantom Ball",
    Content = "Advanced auto-parry script with adaptive distance detection and smart spam features.",
})

Tabs.Info:AddParagraph({
    Title   = "Current Stats",
    Content = string.format(
        "\u{2022} Detection Distance: %.1f studs\n\u{2022} Distance Increment: %.1f studs\n\u{2022} Max Increment: %.1f studs\n\u{2022} Status: Active",
        detectionDistance, distanceIncrement, maxDistanceIncrement
    ),
})

local StatsLabel = Tabs.Info:AddParagraph({ Title = "Live Stats", Content = "Waiting for data..." })

-- helpers

local function findGameBall()
    local ball = workspace:FindFirstChild("GameBall")
    return (ball and ball:IsA("BasePart")) and ball or nil
end

local function findNearestPlayer(maxDistance)
    local character = LocalPlayer.Character
    if not character or not character:FindFirstChild("HumanoidRootPart") then return nil end

    local hrp              = character.HumanoidRootPart
    local nearestPlayer    = nil
    local shortestDistance = maxDistance

    for _, player in pairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local targetHRP = player.Character:FindFirstChild("HumanoidRootPart")
            if targetHRP then
                local distance = (hrp.Position - targetHRP.Position).Magnitude
                if distance < shortestDistance then
                    shortestDistance = distance
                    nearestPlayer    = player
                end
            end
        end
    end
    return nearestPlayer
end

local function resetAdaptiveDetection()
    detectionDistance = 28
    distanceIncrement = 1.5
    incrementBonus    = 0
end

-- number guard

task.spawn(function()
    while task.wait(5) do
        detectionDistance     = n(detectionDistance, 28)
        distanceIncrement     = n(distanceIncrement, 1.5)
        maxDistanceIncrement  = n(maxDistanceIncrement, 5)
        incrementBonus        = n(incrementBonus, 0)
        spamDetectionDistance = n(spamDetectionDistance, SPAM_DISTANCE)
    end
end)

-- live stats

task.spawn(function()
    while task.wait(1) do
        local nearestPlayer = findNearestPlayer(100)
        local ball          = findGameBall()
        local ballDistance  = "N/A"

        if ball and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
            ballDistance = string.format("%.1f studs", (LocalPlayer.Character.HumanoidRootPart.Position - ball.Position).Magnitude)
        end

        local activeCount = (AutoParryEnabled  and 1 or 0)
                          + (AutoSpamEnabled   and 1 or 0)
                          + (CameraLockEnabled and 1 or 0)
                          + (isSpamByMe        and 1 or 0)

        StatsLabel:SetDesc(string.format(
            "\u{2022} Current Detection: %.1f studs\n\u{2022} Ball Distance: %s\n\u{2022} Nearest Player: %s\n\u{2022} Active Features: %d",
            detectionDistance,
            ballDistance,
            nearestPlayer and nearestPlayer.Name or "None",
            activeCount
        ))
    end
end)

-- save / interface

SaveManager:SetLibrary(Fluent)
InterfaceManager:SetLibrary(Fluent)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({})
InterfaceManager:SetFolder("PhantomBall")
SaveManager:SetFolder("PhantomBall/configs")
InterfaceManager:BuildInterfaceSection(Tabs.Settings)
SaveManager:BuildConfigSection(Tabs.Settings)
Window:SelectTab(1)

-- death detection

local function bindDeath(humanoid)
    humanoid.Died:Connect(resetAdaptiveDetection)
end

local function setupDeathDetection()
    for _, player in pairs(Players:GetPlayers()) do
        if player.Character then
            local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
            if humanoid then bindDeath(humanoid) end
        end
        player.CharacterAdded:Connect(function(character)
            bindDeath(character:WaitForChild("Humanoid"))
        end)
    end
end

Players.PlayerAdded:Connect(setupDeathDetection)
setupDeathDetection()

-- per-player detectors

local function createPlayerDetector(player)
    if player == LocalPlayer then return end

    local function setupDetector(character)
        task.wait(0.5)
        local hrp = character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end

        playerDetectorCooldowns[player.UserId] = false
        local detectorConnection

        local function teardown()
            if detectorConnection then
                detectorConnection:Disconnect()
                detectorConnection = nil
            end
            playerDetectors[player.UserId] = nil
        end

        detectorConnection = RunService.Heartbeat:Connect(function()
            if not AutoParryEnabled then teardown(); return end
            if not hrp or not hrp.Parent then teardown(); return end
            if playerDetectorCooldowns[player.UserId] then return end

            local ball = findGameBall()
            if ball and ball.BrickColor == BrickColor.new("Bright red") then
                if (hrp.Position - ball.Position).Magnitude <= 20 then
                    playerDetectorCooldowns[player.UserId] = true

                    if n(distanceIncrement, 1.5) < n(maxDistanceIncrement, 5) then
                        detectionDistance = n(detectionDistance, 28) + n(distanceIncrement, 1.5)
                        distanceIncrement = math.min(n(distanceIncrement, 1.5) + 0.5, n(maxDistanceIncrement, 5))
                    end

                    task.delay(0.3, function() playerDetectorCooldowns[player.UserId] = false end)
                end
            end
        end)

        playerDetectors[player.UserId] = detectorConnection

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid then humanoid.Died:Connect(teardown) end
    end

    if player.Character then setupDetector(player.Character) end
    player.CharacterAdded:Connect(setupDetector)
end

Players.PlayerRemoving:Connect(function(player)
    if playerDetectors[player.UserId] then
        playerDetectors[player.UserId]:Disconnect()
        playerDetectors[player.UserId]         = nil
        playerDetectorCooldowns[player.UserId] = nil
    end
end)

for _, player in pairs(Players:GetPlayers()) do createPlayerDetector(player) end
Players.PlayerAdded:Connect(createPlayerDetector)

-- unified heartbeat

local hasExecutedThisDetection = false
local lastBallColor            = nil
local wasInsideRange           = false

local function resetCamera()
    if cameraResetDone then return end
    if LocalPlayer.Character then
        Camera.CameraSubject = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    end
    Camera.CameraType = Enum.CameraType.Custom
    isCameraLocked    = false
    cameraResetDone   = true
end

RunService.Heartbeat:Connect(function()
    local character = LocalPlayer.Character
    local hrp       = character and character:FindFirstChild("HumanoidRootPart")
    local ball      = findGameBall()

    -- auto parry
    if AutoParryEnabled and hrp and ball and typeof(hrp.Position) == "Vector3" and typeof(ball.Position) == "Vector3" then
        local currentBallColor = ball.BrickColor
        local distance         = (hrp.Position - ball.Position).Magnitude
        if typeof(distance) ~= "number" then distance = 0 end

        if lastBallColor ~= currentBallColor then
            hasExecutedThisDetection = false
            wasInsideRange           = false
            lastBallColor            = currentBallColor
            if currentBallColor ~= BrickColor.new("Bright red") then
                lastDetectedBall = nil
            end
        end

        if n(distance, 0) > n(detectionDistance, 28) and wasInsideRange then
            hasExecutedThisDetection = false
            wasInsideRange           = false
        end

        if currentBallColor == BrickColor.new("Bright red") then
            if n(distance, 0) <= n(detectionDistance, 28) then
                if not hasExecutedThisDetection then
                    hasExecutedThisDetection = true
                    lastDetectedBall         = ball
                    wasInsideRange           = true
                    sendParry()

                    if n(detectionDistance, 28) < 100 then
                        detectionDistance = math.min(n(detectionDistance, 28) + n(distanceIncrement, 1.5) + n(incrementBonus, 0), 100)
                        incrementBonus    = n(incrementBonus, 0) + 0.25
                    end
                else
                    wasInsideRange = true
                end
            end
        else
            hasExecutedThisDetection = false
            lastDetectedBall         = nil
            wasInsideRange           = false
        end
    else
        hasExecutedThisDetection = false
        lastBallColor            = ball and ball.BrickColor or lastBallColor
        wasInsideRange           = false
    end

    -- manual spam
    if isSpamByMe and not isSpamming then
        isSpamming     = true
        spamConnection = RunService.Heartbeat:Connect(sendSpam)
    end

    -- auto spam
    if AutoSpamEnabled and hrp and ball and typeof(hrp.Position) == "Vector3" and typeof(ball.Position) == "Vector3" then
        local ballDistance  = (hrp.Position - ball.Position).Magnitude
        if typeof(ballDistance) ~= "number" then ballDistance = 0 end
        local nearestPlayer = findNearestPlayer(spamDetectionDistance)
        local inSpamRange   = nearestPlayer and n(ballDistance, 0) <= n(spamDetectionDistance, SPAM_DISTANCE) and ball.BrickColor == BrickColor.new("Bright red")

        if inSpamRange and not isSpamming then
            isSpamming     = true
            spamConnection = RunService.Heartbeat:Connect(sendSpam)
        elseif not inSpamRange and isSpamming and not isSpamByMe then
            isSpamming     = false
            if spamConnection then spamConnection:Disconnect(); spamConnection = nil end
        end
    end

    -- unified cleanup (manual OFF e auto OFF desligam juntos)
    if not isSpamByMe and not AutoSpamEnabled and isSpamming and spamConnection then
        isSpamming     = false
        spamConnection:Disconnect()
        spamConnection = nil
    end

    -- camera lock
    if CameraLockEnabled and hrp and ball and typeof(hrp.Position) == "Vector3" and typeof(ball.Position) == "Vector3" then
        local nearestPlayer = findNearestPlayer(spamDetectionDistance)
        if nearestPlayer and ball.BrickColor == BrickColor.new("Bright red") and n((hrp.Position - ball.Position).Magnitude, 0) <= n(spamDetectionDistance, SPAM_DISTANCE) then
            local targetHRP = nearestPlayer.Character and nearestPlayer.Character:FindFirstChild("HumanoidRootPart")
            if targetHRP then
                Camera.CameraType = Enum.CameraType.Scriptable
                Camera.CFrame     = CFrame.new(Camera.CFrame.Position, targetHRP.Position)
                isCameraLocked    = true
                cameraResetDone   = false
            end
        else
            resetCamera()
        end
    else
        resetCamera()
    end
end)

-- probe loop (boot)

task.spawn(function()
    for _ = 1, 30 do
        pcall(function()
            refreshRefs()
            if resolveRemote() or probeNamedRemoteEvents() then
                initParry()
            end
        end)
        task.wait(1)
    end
end)

-- revalidation

task.spawn(function()
    while task.wait(3) do
        pcall(function()
            if not (parryR and parryR:IsA("RemoteEvent") and parryR.Parent) then
                parryR, parryMode, parryInit, parryPath = nil, nil, false, nil
                if resolveRemote() then initParry() end
            end
        end)
    end
end)

Fluent:Notify({ Title = "Phantom Ball Loaded!", Content = "OceviaHub - Ready to use", Duration = 5 })
print("Phantom Ball loaded successfully!")
print("Current spam-by-me multiplier: " .. MULTIPLIER)
print("Delay between executions: " .. DELAY .. " seconds")
