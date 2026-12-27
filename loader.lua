-- ALIOPZTE HUB v2.1 | Roblox | Delta mobile+PC | fixed
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local AZ = {}
AZ.Version = "2.1"
AZ.Running = false
AZ.Connections = {}
AZ.Threads = {}
AZ.PageConns = {}
AZ.Markers = {}
AZ.MarkerCount = 0
AZ.Characters = {}
AZ.Settings = {
    Range = 500, FocusRadius = 300, Smoothness = 0.15,
    InventoryThreshold = 80, VehicleSpeedScale = 1,
    FloraMarkers = false, CrateMarkers = false, PlayerMarkers = false,
    VehicleMarkers = false, NPCMarkers = false, Glow = false, Tracers = false,
    CameraAlign = false, VisibilityCheck = true, RadiusRing = false,
    ContinuousJump = false, Collision = false, Stabilizer = false,
    CameraFollow = false, LoopEnabled = false, AutoDeposit = false,
    HealthSync = false, RecoilDamping = false, ReloadOverride = false,
    AntiAFK = false, ParticleCleanup = false, HideDead = true,
}
AZ.Whitelist = {}
AZ.Blacklist = {}
AZ.TargetPriority = "Distance"
AZ.TargetPart = "Head"
AZ.MarkerLimit = 100

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local Camera = Workspace.CurrentCamera
local VirtualUser = nil
pcall(function() VirtualUser = game:GetService("VirtualUser") end)

local MarkerFolder = Instance.new("Folder")
MarkerFolder.Name = "ALIOPZTE_Markers"
MarkerFolder.Parent = PlayerGui

local VehicleWords = {
    "lamba","lambo","lamborghini","fren","arka","geri","trunk","car","wheel",
    "door","hood","plate","bumper","fender","spoiler","exhaust","chassis",
    "far","stop","cam","tire","ayna","koltuk","jant","lastik","tampon",
    "sanziman","egzoz","kaput","bagaj","kapi","teker","motor","direksiyon",
    "vehicle","truck","window","headlight","taillight",
}
local FloraWords = {
    "plant","potted","pot","bloom","verdant","crop","wheat","corn","bush",
    "tree","flower","herb","berry","mushroom","weed","cactus","reed",
    "sugarcane","seed","fern","moss","sp rout","sprout","stalk","grass",
    "نبات","عشب","شجرة","فطر","توت",
}
local CrateWords = {
    "cargo","crate","container","package","parcel","shipment","duffel","sack",
    "safe","vault","chest","treasure","briefcase","pallet","supply",
    "صندوق","كارجو","غنيمة","إمداد",
}

local function track(conn)
    if conn then table.insert(AZ.Connections, conn) end
    return conn
end

local function alive(inst)
    return inst ~= nil and inst.Parent ~= nil
end

local function tokenize(str)
    local s = tostring(str or "")
    s = s:gsub("([a-z0-9])([A-Z])", "%1 %2")
    s = s:gsub("([A-Z]+)([A-Z][a-z])", "%1 %2")
    s = s:gsub("([a-zA-Z])([0-9])", "%1 %2")
    s = s:gsub("([0-9])([a-zA-Z])", "%1 %2")
    s = string.lower(s)
    s = s:gsub("[^%w_\128-\255]+", " ")
    local toks = {}
    for tok in s:gmatch("%S+") do
        toks[tok] = true
        if tok:sub(1, 4) == "ال" and #tok > 4 then
            toks[tok:sub(5)] = true
        end
    end
    return toks
end

local function hasAnyToken(str, words)
    local toks = tokenize(str)
    for i = 1, #words do
        if toks[string.lower(words[i])] then return true end
    end
    return false
end

local function attrMatches(inst, words)
    local ok, attrs = pcall(function() return inst:GetAttributes() end)
    if not ok then return false end
    for k, v in pairs(attrs) do
        if hasAnyToken(k, words) then return true end
        if type(v) == "string" and hasAnyToken(v, words) then return true end
    end
    return false
end

local function tagMatches(inst, words)
    local ok, tags = pcall(function() return CollectionService:GetTags(inst) end)
    if not ok then return false end
    for _, tag in ipairs(tags) do
        if hasAnyToken(tag, words) then return true end
    end
    return false
end

local function promptTexts(inst, fn)
    local ok, desc = pcall(function() return inst:GetDescendants() end)
    if not ok then return false end
    for i = 1, #desc do
        local d = desc[i]
        if d:IsA("ProximityPrompt") then
            local t = tostring(d.ObjectText or "") .. " " .. tostring(d.ActionText or "")
            if fn(t) then return true end
        end
    end
    return false
end

local function promptVehicleRejected(inst)
    return promptTexts(inst, function(t)
        return hasAnyToken(t, {"trunk", "vehicle", "car"})
    end)
end

local function hasExplicitSignal(inst, words, attrName)
    local v = inst:GetAttribute(attrName)
    if v == true then return true end
    if type(v) == "string" and hasAnyToken(v, words) then return true end
    local cat = inst:GetAttribute("Category")
    if type(cat) == "string" and hasAnyToken(cat, words) then return true end
    if tagMatches(inst, words) then return true end
    if promptTexts(inst, function(t) return hasAnyToken(t, words) end) then return true end
    return false
end

local classCache = setmetatable({}, { __mode = "k" })

local function classify(inst, words, attrName)
    if not inst or not (inst:IsA("Model") or inst:IsA("BasePart")) then
        return false
    end
    if inst:IsA("Terrain") then return false end

    local cur = inst
    for _ = 1, 6 do
        if not cur or cur == Workspace then break end
        if cur:IsA("Model") and Players:GetPlayerFromCharacter(cur) then return false end
        if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then return false end
        cur = cur.Parent
    end

    local key = inst.Name:lower()
    if AZ.Blacklist[key] then return false end
    if AZ.Whitelist[key] then return true end

    local now = os.clock()
    local c = classCache[inst]
    if c and now - c.t < 15 then return c.v end

    local ok = true
    local cur2 = inst
    for _ = 1, 8 do
        if not cur2 or cur2 == Workspace then break end
        if hasAnyToken(cur2.Name, VehicleWords) or attrMatches(cur2, VehicleWords) then
            ok = false
            break
        end
        cur2 = cur2.Parent
    end

    if ok and promptVehicleRejected(inst) then ok = false end

    if ok then
        local explicit = hasExplicitSignal(inst, words, attrName)
        local named = hasAnyToken(inst.Name, words)
        if not explicit and not named then
            ok = false
        elseif not explicit then
            local part = inst:IsA("BasePart") and inst
                or inst.PrimaryPart
                or inst:FindFirstChildWhichIsA("BasePart", true)
            if part then
                local mx = math.max(part.Size.X, part.Size.Y, part.Size.Z)
                if mx > 14 then ok = false end
            end
        end
    end

    classCache[inst] = { v = ok, t = now }
    return ok
end

local function isFlora(inst) return classify(inst, FloraWords, "IsPlant") end
local function isCrate(inst) return classify(inst, CrateWords, "IsCargo") end

local function isVehicle(inst)
    if inst:IsA("VehicleSeat") then return true end
    if inst:IsA("Model") and inst:FindFirstChildWhichIsA("VehicleSeat", true) then
        return true
    end
    local cur = inst
    for _ = 1, 3 do
        if not cur or cur == Workspace then break end
        if hasAnyToken(cur.Name, VehicleWords) then return true end
        cur = cur.Parent
    end
    return false
end

local function charRoot()
    local ch = Player.Character
    if not ch then return nil end
    return ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart
end

local function charHumanoid()
    local ch = Player.Character
    if not ch then return nil end
    return ch:FindFirstChildOfClass("Humanoid")
end

-- markers ---------------------------------------------------------------

local function markerColor(kind)
    if kind == "FLORA" then return Color3.fromRGB(90, 220, 130) end
    if kind == "CRATE" then return Color3.fromRGB(245, 180, 70) end
    if kind == "VEHICLE" then return Color3.fromRGB(200, 150, 255) end
    if kind == "PLAYER" then return Color3.fromRGB(255, 100, 110) end
    if kind == "NPC" then return Color3.fromRGB(255, 150, 90) end
    return Color3.fromRGB(100, 145, 255)
end

local hasDrawing = pcall(function()
    local d = Drawing.new("Line")
    d:Remove()
end)

local function addMarker(inst, kind, hum)
    if AZ.Markers[inst] or AZ.MarkerCount >= AZ.MarkerLimit then return end
    local part = inst:IsA("BasePart") and inst
        or inst.PrimaryPart
        or inst:FindFirstChild("HumanoidRootPart")
        or inst:FindFirstChild("Head")
        or inst:FindFirstChildWhichIsA("BasePart", true)
    if not part then return end

    local color = markerColor(kind)
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "AZ_Marker"
    billboard.Adornee = part
    billboard.Size = UDim2.fromOffset(170, 44)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Parent = MarkerFolder

    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Text = kind
    label.TextColor3 = color
    label.TextStrokeTransparency = 0.3
    label.TextSize = 11
    label.Font = Enum.Font.GothamBold
    label.Parent = billboard

    local hl = Instance.new("Highlight")
    hl.Adornee = inst
    hl.FillColor = color
    hl.OutlineColor = color
    hl.FillTransparency = 0.8
    hl.OutlineTransparency = 0.15
    hl.Enabled = AZ.Settings.Glow == true
    hl.Parent = MarkerFolder

    local line = nil
    if hasDrawing then
        pcall(function()
            line = Drawing.new("Line")
            line.Visible = false
            line.Thickness = 1
            line.Color = color
        end)
    end

    AZ.Markers[inst] = {
        Billboard = billboard, Label = label, Highlight = hl,
        Kind = kind, Part = part, Humanoid = hum, Line = line,
    }
    AZ.MarkerCount += 1
end

local function removeMarker(inst)
    local m = AZ.Markers[inst]
    if not m then return end
    pcall(function() if m.Billboard then m.Billboard:Destroy() end end)
    pcall(function() if m.Highlight then m.Highlight:Destroy() end end)
    pcall(function() if m.Line then m.Line:Remove() end end)
    AZ.Markers[inst] = nil
    AZ.MarkerCount -= 1
end

local function removeKind(kind)
    local keys = {}
    for inst, m in pairs(AZ.Markers) do
        if m.Kind == kind then table.insert(keys, inst) end
    end
    for _, inst in ipairs(keys) do removeMarker(inst) end
end

local function clearMarkers()
    local keys = {}
    for inst in pairs(AZ.Markers) do table.insert(keys, inst) end
    for _, inst in ipairs(keys) do removeMarker(inst) end
end

-- world scan ------------------------------------------------------------

local lastScan = 0
local function scanWorld(force)
    local now = os.clock()
    if not force and now - lastScan < 1.2 then return end
    lastScan = now

    local chars = {}
    local list = Workspace:GetDescendants()
    local n = #list
    if n > 12000 then n = 12000 end

    for i = 1, n do
        local inst = list[i]
        if inst:IsA("Model") then
            local plr = Players:GetPlayerFromCharacter(inst)
            local hum = inst:FindFirstChildOfClass("Humanoid")
            if hum then
                local root = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart
                if root then
                    if plr and plr ~= Player then
                        table.insert(chars, {
                            Model = inst, Player = plr, Root = root,
                            Health = hum.Health, MaxHealth = hum.MaxHealth, Hum = hum,
                        })
                        if AZ.Settings.PlayerMarkers then addMarker(inst, "PLAYER", hum) end
                    elseif not plr then
                        table.insert(chars, {
                            Model = inst, Root = root,
                            Health = hum.Health, MaxHealth = hum.MaxHealth, Hum = hum,
                        })
                        if AZ.Settings.NPCMarkers then addMarker(inst, "NPC", hum) end
                    end
                end
            elseif not plr then
                if AZ.Settings.FloraMarkers and isFlora(inst) then
                    addMarker(inst, "FLORA")
                elseif AZ.Settings.CrateMarkers and isCrate(inst) then
                    addMarker(inst, "CRATE")
                elseif AZ.Settings.VehicleMarkers and isVehicle(inst) then
                    addMarker(inst, "VEHICLE")
                end
            end
        elseif inst:IsA("BasePart") and not inst:IsA("Terrain") then
            if not inst:FindFirstAncestorOfClass("Model") then
                if AZ.Settings.FloraMarkers and isFlora(inst) then
                    addMarker(inst, "FLORA")
                elseif AZ.Settings.CrateMarkers and isCrate(inst) then
                    addMarker(inst, "CRATE")
                elseif AZ.Settings.VehicleMarkers and isVehicle(inst) then
                    addMarker(inst, "VEHICLE")
                end
            end
        end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= Player and plr.Character then
            local ch = plr.Character
            local hum = ch:FindFirstChildOfClass("Humanoid")
            local root = ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart
            if hum and root then
                local exists = false
                for _, c in ipairs(chars) do
                    if c.Model == ch then exists = true break end
                end
                if not exists then
                    table.insert(chars, {
                        Model = ch, Player = plr, Root = root,
                        Health = hum.Health, MaxHealth = hum.MaxHealth, Hum = hum,
                    })
                end
                if AZ.Settings.PlayerMarkers then addMarker(ch, "PLAYER", hum) end
            end
        end
    end

    AZ.Characters = chars

    local dead = {}
    for inst in pairs(AZ.Markers) do
        if not alive(inst) then table.insert(dead, inst) end
    end
    for _, inst in ipairs(dead) do removeMarker(inst) end
end

-- camera / target -------------------------------------------------------

local function nearestCharacter(radius)
    local root = charRoot()
    if not root or not Camera then return nil end
    local best, bestScore = nil, math.huge
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    for _, c in ipairs(AZ.Characters) do
        if c.Health > 0 and not AZ.Blacklist[c.Model.Name:lower()] then
            local dist = (c.Root.Position - root.Position).Magnitude
            if dist <= radius then
                local score = dist
                if AZ.TargetPriority == "Health" then
                    score = c.Health
                elseif AZ.TargetPriority == "Reticle" then
                    local sp = Camera:WorldToViewportPoint(c.Root.Position)
                    if sp.Z > 0 then
                        score = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    end
                end
                if score < bestScore then bestScore = score; best = c end
            end
        end
    end
    return best
end

local function visibleFromCamera(part)
    if not AZ.Settings.VisibilityCheck then return true end
    if not Camera or not part then return false end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { Player.Character, part.Parent }
    local origin = Camera.CFrame.Position
    local hit = Workspace:Raycast(origin, part.Position - origin, params)
    return hit == nil or hit.Instance:IsDescendantOf(part.Parent)
end

local function alignCamera(target)
    if not target or not Camera then return end
    local part = target.Model:FindFirstChild(AZ.TargetPart)
        or target.Model:FindFirstChild("HumanoidRootPart")
        or target.Root
    if not part then return end
    if not visibleFromCamera(part) then return end
    local desired = CFrame.lookAt(Camera.CFrame.Position, part.Position)
    Camera.CFrame = Camera.CFrame:Lerp(desired, 1 - (AZ.Settings.Smoothness or 0.15))
end

-- prompts ---------------------------------------------------------------

local function promptPosition(prompt)
    local p = prompt.Parent
    if not p then return nil end
    if p:IsA("Attachment") then return p.WorldPosition end
    if p:IsA("BasePart") then return p.Position end
    if p:IsA("Model") then
        local r = p:FindFirstChild("HumanoidRootPart") or p.PrimaryPart
            or p:FindFirstChildWhichIsA("BasePart", true)
        return r and r.Position or nil
    end
    local model = p:FindFirstAncestorOfClass("Model")
    if model then
        local r = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
            or model:FindFirstChildWhichIsA("BasePart", true)
        return r and r.Position or nil
    end
    return nil
end

local function nearestPrompt(filterFn)
    local root = charRoot()
    if not root then return nil end
    local best, bestDist = nil, math.huge
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") and d.Enabled then
            local pos = promptPosition(d)
            if pos then
                local text = string.lower(tostring(d.ObjectText or "") .. " " .. tostring(d.ActionText or ""))
                if not filterFn or filterFn(text) then
                    local dist = (pos - root.Position).Magnitude
                    if dist <= 200 and dist < bestDist then
                        bestDist = dist; best = d
                    end
                end
            end
        end
    end
    return best, bestDist
end

local function approachPrompt(prompt)
    if not prompt or not alive(prompt) then return false end
    local pos = promptPosition(prompt)
    local hum = charHumanoid()
    if not pos or not hum then return false end
    hum:MoveTo(pos)
    local start = os.clock()
    while os.clock() - start < 8 do
        if not AZ.Running or not alive(prompt) then return false end
        local root = charRoot()
        if root then
            local p2 = promptPosition(prompt)
            if p2 and (p2 - root.Position).Magnitude <= (prompt.MaxActivationDistance or 10) then
                break
            end
        end
        task.wait(0.1)
    end
    local root = charRoot()
    local p2 = promptPosition(prompt)
    if not root or not p2 then return false end
    if (p2 - root.Position).Magnitude > (prompt.MaxActivationDistance or 10) + 1 then
        return false
    end
    pcall(function() prompt:InputHoldBegin() end)
    task.wait(math.max(1.6, prompt.HoldDuration or 0))
    pcall(function() prompt:InputHoldEnd() end)
    return true
end

local function deposit()
    local prompt = nearestPrompt(function(t)
        return t:find("deposit", 1, true) or t:find("sell", 1, true) or t:find("bank", 1, true)
    end)
    if prompt then return approachPrompt(prompt) end
    return false
end

local function collectInRange(range)
    local root = charRoot()
    if not root then return 0 end
    local done = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") and d.Enabled then
            local pos = promptPosition(d)
            if pos and (pos - root.Position).Magnitude <= range then
                local text = string.lower(tostring(d.ObjectText or "") .. " " .. tostring(d.ActionText or ""))
                if not text:find("deposit", 1, true) and not text:find("sell", 1, true) then
                    if approachPrompt(d) then done += 1 end
                end
            end
        end
    end
    return done
end

-- ui --------------------------------------------------------------------

local function pageConnect(sig, fn)
    local c = sig:Connect(fn)
    table.insert(AZ.PageConns, c)
    return c
end

local function clearPageConns()
    for _, c in ipairs(AZ.PageConns) do
        if c.Connected then pcall(function() c:Disconnect() end) end
    end
    table.clear(AZ.PageConns)
end

local Screen = Instance.new("ScreenGui")
Screen.Name = "ALIOPZTE_HUB_V21"
Screen.ResetOnSpawn = false
Screen.IgnoreGuiInset = false
Screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Screen.Parent = PlayerGui

local Accent = Color3.fromRGB(100, 145, 255)
local PanelColor = Color3.fromRGB(27, 30, 42)
local TextColor = Color3.fromRGB(235, 239, 255)
local Muted = Color3.fromRGB(145, 153, 175)

local function corner(obj, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = obj
end

local function stroke(obj, color)
    local s = Instance.new("UIStroke")
    s.Color = color or Accent
    s.Thickness = 1
    s.Transparency = 0.35
    s.Parent = obj
end

local Splash = Instance.new("Frame")
Splash.Size = UDim2.fromScale(1, 1)
Splash.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
Splash.ZIndex = 20
Splash.Parent = Screen

local splashTitle = Instance.new("TextLabel")
splashTitle.BackgroundTransparency = 1
splashTitle.Size = UDim2.new(1, 0, 0, 70)
splashTitle.Position = UDim2.new(0, 0, 0.35, 0)
splashTitle.Text = "ALIOPZTE HUB"
splashTitle.TextColor3 = Accent
splashTitle.TextSize = 30
splashTitle.Font = Enum.Font.GothamBlack
splashTitle.ZIndex = 21
splashTitle.Parent = Splash

local splashCount = Instance.new("TextLabel")
splashCount.BackgroundTransparency = 1
splashCount.Size = UDim2.new(1, 0, 0, 30)
splashCount.Position = UDim2.new(0, 0, 0.48, 0)
splashCount.Text = "INITIALIZING 4"
splashCount.TextColor3 = TextColor
splashCount.TextSize = 14
splashCount.Font = Enum.Font.GothamMedium
splashCount.ZIndex = 21
splashCount.Parent = Splash

local skipBtn = Instance.new("TextButton")
skipBtn.Size = UDim2.fromOffset(110, 44)
skipBtn.Position = UDim2.new(0.5, -55, 0.62, 0)
skipBtn.BackgroundColor3 = PanelColor
skipBtn.Text = "SKIP"
skipBtn.TextColor3 = TextColor
skipBtn.TextSize = 12
skipBtn.Font = Enum.Font.GothamBold
skipBtn.ZIndex = 21
skipBtn.Parent = Splash
corner(skipBtn, 8)

local Pill = Instance.new("TextButton")
Pill.Name = "AZ_Pill"
Pill.Size = UDim2.fromOffset(46, 46)
Pill.Position = UDim2.fromOffset(12, 12)
Pill.BackgroundColor3 = Accent
Pill.Text = "AZ"
Pill.TextColor3 = Color3.new(1, 1, 1)
Pill.TextSize = 16
Pill.Font = Enum.Font.GothamBlack
Pill.Parent = Screen
corner(Pill, 23)

local Panel = Instance.new("Frame")
Panel.Name = "MainPanel"
Panel.Size = UDim2.fromOffset(300, 420)
Panel.Position = UDim2.fromOffset(12, 68)
Panel.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
Panel.Visible = false
Panel.Parent = Screen
corner(Panel, 12)
stroke(Panel, Accent)

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 44)
Header.BackgroundColor3 = PanelColor
Header.Parent = Panel
corner(Header, 12)

local headerTitle = Instance.new("TextLabel")
headerTitle.BackgroundTransparency = 1
headerTitle.Size = UDim2.new(1, -55, 1, 0)
headerTitle.Position = UDim2.fromOffset(12, 0)
headerTitle.Text = "ALIOPZTE HUB | v2.1"
headerTitle.TextColor3 = TextColor
headerTitle.TextXAlignment = Enum.TextXAlignment.Left
headerTitle.TextSize = 12
headerTitle.Font = Enum.Font.GothamSemibold
headerTitle.Parent = Header

local Close = Instance.new("TextButton")
Close.Size = UDim2.fromOffset(38, 38)
Close.Position = UDim2.new(1, -42, 0, 3)
Close.BackgroundColor3 = Color3.fromRGB(65, 40, 50)
Close.Text = "X"
Close.TextColor3 = TextColor
Close.Font = Enum.Font.GothamBold
Close.TextSize = 14
Close.Parent = Header
corner(Close, 8)

local TabBar = Instance.new("ScrollingFrame")
TabBar.Size = UDim2.new(1, -12, 0, 38)
TabBar.Position = UDim2.fromOffset(6, 48)
TabBar.BackgroundTransparency = 1
TabBar.ScrollBarThickness = 2
TabBar.ScrollingDirection = Enum.ScrollingDirection.X
TabBar.CanvasSize = UDim2.fromOffset(0, 0)
TabBar.Parent = Panel

local TabLayout = Instance.new("UIListLayout")
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 5)
TabLayout.SortOrder = Enum.SortOrder.LayoutOrder
TabLayout.Parent = TabBar

track(TabLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    TabBar.CanvasSize = UDim2.fromOffset(TabLayout.AbsoluteContentSize.X + 8, 0)
end))

local Content = Instance.new("ScrollingFrame")
Content.Size = UDim2.new(1, -12, 1, -94)
Content.Position = UDim2.fromOffset(6, 88)
Content.BackgroundTransparency = 1
Content.ScrollBarThickness = 3
Content.CanvasSize = UDim2.fromOffset(0, 0)
Content.Parent = Panel

local ContentLayout = Instance.new("UIListLayout")
ContentLayout.Padding = UDim.new(0, 6)
ContentLayout.SortOrder = Enum.SortOrder.LayoutOrder
ContentLayout.Parent = Content

track(ContentLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    Content.CanvasSize = UDim2.fromOffset(0, ContentLayout.AbsoluteContentSize.Y + 12)
end))

local Tabs = {"OVERLAY","FOCUS","MOTION","ROSTER","INTERACT","LOOP","STATE"}
local TabButtons = {}

local function clearContent()
    clearPageConns()
    for _, ch in ipairs(Content:GetChildren()) do
        if ch ~= ContentLayout then ch:Destroy() end
    end
end

local function setTab(name)
    for tabName, btn in pairs(TabButtons) do
        btn.BackgroundColor3 = (tabName == name) and Accent or PanelColor
    end
end

for i, name in ipairs(Tabs) do
    local tb = Instance.new("TextButton")
    tb.Size = UDim2.fromOffset(82, 32)
    tb.BackgroundColor3 = PanelColor
    tb.Text = name
    tb.TextColor3 = TextColor
    tb.TextSize = 10
    tb.Font = Enum.Font.GothamBold
    tb.LayoutOrder = i
    tb.Parent = TabBar
    corner(tb, 7)
    TabButtons[name] = tb
    tb.MouseButton1Click:Connect(function()
        setTab(name)
        clearContent()
        AZ.RenderTab(name)
    end)
end

local dragging, dragStart, startPos = false, nil, nil
Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = Panel.Position
    end
end)
track(UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        Panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end))
track(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end))

Pill.MouseButton1Click:Connect(function()
    Panel.Visible = not Panel.Visible
end)
Close.MouseButton1Click:Connect(function()
    Panel.Visible = false
end)

local function addToggle(title, key, default, callback)
    AZ.Settings[key] = (AZ.Settings[key] ~= nil) and AZ.Settings[key] or default
    local enabled = AZ.Settings[key]
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 42)
    btn.BackgroundColor3 = enabled and Accent or PanelColor
    btn.Text = title .. ": " .. (enabled and "ON" or "OFF")
    btn.TextColor3 = TextColor
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamSemibold
    btn.AutoButtonColor = true
    btn.Parent = Content
    corner(btn, 8)
    btn.MouseButton1Click:Connect(function()
        enabled = not enabled
        AZ.Settings[key] = enabled
        btn.Text = title .. ": " .. (enabled and "ON" or "OFF")
        btn.BackgroundColor3 = enabled and Accent or PanelColor
        if callback then callback(enabled) end
    end)
    return btn
end

local function addAction(title, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 42)
    btn.BackgroundColor3 = PanelColor
    btn.Text = title
    btn.TextColor3 = TextColor
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamSemibold
    btn.Parent = Content
    corner(btn, 8)
    btn.MouseButton1Click:Connect(callback)
    return btn
end

local function addSlider(title, key, min, max, default, callback)
    AZ.Settings[key] = AZ.Settings[key] or default
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 58)
    frame.BackgroundColor3 = PanelColor
    frame.Parent = Content
    corner(frame, 8)

    local val = AZ.Settings[key]
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(1, -16, 0, 23)
    lbl.Position = UDim2.fromOffset(8, 2)
    lbl.Text = title .. ": " .. tostring(val)
    lbl.TextColor3 = TextColor
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextSize = 11
    lbl.Font = Enum.Font.GothamMedium
    lbl.Parent = frame

    local bar = Instance.new("Frame")
    bar.Position = UDim2.new(0, 9, 0, 34)
    bar.Size = UDim2.new(1, -18, 0, 8)
    bar.BackgroundColor3 = Color3.fromRGB(50, 55, 72)
    bar.Parent = frame
    corner(bar, 5)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((val - min) / math.max(max - min, 1), 0, 1, 0)
    fill.BackgroundColor3 = Accent
    fill.Parent = bar
    corner(fill, 5)

    local sliding = false
    local function update(input)
        local ratio = math.clamp((input.Position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        val = math.floor(min + ratio * (max - min))
        AZ.Settings[key] = val
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        lbl.Text = title .. ": " .. tostring(val)
        if callback then callback(val) end
    end

    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = true
            update(input)
        end
    end)
    pageConnect(UserInputService.InputChanged, function(input)
        if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            update(input)
        end
    end)
    pageConnect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = false
        end
    end)
    return frame
end

-- tabs content ----------------------------------------------------------

function AZ.RenderTab(name)
    if name == "OVERLAY" then
        addToggle("Flora Markers", "FloraMarkers", false, function(v) if not v then removeKind("FLORA") end end)
        addToggle("Crate Markers", "CrateMarkers", false, function(v) if not v then removeKind("CRATE") end end)
        addToggle("Player Markers", "PlayerMarkers", false, function(v) if not v then removeKind("PLAYER") end end)
        addToggle("Vehicle Markers", "VehicleMarkers", false, function(v) if not v then removeKind("VEHICLE") end end)
        addToggle("NPC Markers", "NPCMarkers", false, function(v) if not v then removeKind("NPC") end end)
        addToggle("Glow Highlight", "Glow", false, function(v)
            for _, m in pairs(AZ.Markers) do
                if m.Highlight then m.Highlight.Enabled = v end
            end
        end)
        addToggle("Tracer Lines", "Tracers", false)
        addSlider("Range", "Range", 50, 1500, 500)
        addSlider("Label Cap", "MarkerLimit", 10, 250, 100, function(v) AZ.MarkerLimit = v end)
        addAction("Refresh Scan", function() scanWorld(true) end)
        addAction("Clear Markers", clearMarkers)

    elseif name == "FOCUS" then
        addToggle("Camera Align", "CameraAlign", false)
        addToggle("Visibility Raycast", "VisibilityCheck", true)
        addToggle("Radius Ring", "RadiusRing", false)
        addSlider("Focus Radius", "FocusRadius", 50, 1500, 300)
        addSlider("Smoothness %", "Smoothness", 1, 100, 15, function(v) AZ.Settings.Smoothness = v / 100 end)
        addAction("Priority: " .. AZ.TargetPriority, function()
            if AZ.TargetPriority == "Distance" then AZ.TargetPriority = "Health"
            elseif AZ.TargetPriority == "Health" then AZ.TargetPriority = "Reticle"
            else AZ.TargetPriority = "Distance" end
            clearContent(); AZ.RenderTab("FOCUS")
        end)
        addAction("Part: " .. AZ.TargetPart, function()
            if AZ.TargetPart == "Head" then AZ.TargetPart = "UpperTorso"
            elseif AZ.TargetPart == "UpperTorso" then AZ.TargetPart = "HumanoidRootPart"
            else AZ.TargetPart = "Head" end
            clearContent(); AZ.RenderTab("FOCUS")
        end)
        addAction("Focus Nearest", function()
            local t = nearestCharacter(AZ.Settings.FocusRadius or 300)
            if t then alignCamera(t) end
        end)

    elseif name == "MOTION" then
        addSlider("Walk Speed", "WalkSpeed", 16, 200, 16, function(v)
            local hum = charHumanoid(); if hum then hum.WalkSpeed = v end
        end)
        addSlider("Jump Power", "JumpPower", 50, 400, 50, function(v)
            local hum = charHumanoid()
            if hum then hum.UseJumpPower = true; hum.JumpPower = v end
        end)
        addToggle("Continuous Jump", "ContinuousJump", false)
        addToggle("Collision Pass-through", "Collision", false, function(v)
            local ch = Player.Character
            if not ch then return end
            for _, p in ipairs(ch:GetDescendants()) do
                if p:IsA("BasePart") then
                    if v then
                        if p:GetAttribute("AZ_OrigCollide") == nil then
                            p:SetAttribute("AZ_OrigCollide", p.CanCollide)
                        end
                        p.CanCollide = false
                    else
                        local orig = p:GetAttribute("AZ_OrigCollide")
                        if orig ~= nil then
                            p.CanCollide = orig
                            p:SetAttribute("AZ_OrigCollide", nil)
                        end
                    end
                end
            end
        end)
        addAction("Elevation Up", function()
            local r = charRoot()
            if r then r.AssemblyLinearVelocity = Vector3.new(r.AssemblyLinearVelocity.X, 65, r.AssemblyLinearVelocity.Z) end
        end)
        addAction("Elevation Down", function()
            local r = charRoot()
            if r then r.AssemblyLinearVelocity = Vector3.new(r.AssemblyLinearVelocity.X, -65, r.AssemblyLinearVelocity.Z) end
        end)
        addToggle("Velocity Stabilizer", "Stabilizer", false)
        addAction("Restore Movement", function()
            local hum = charHumanoid()
            if hum then hum.WalkSpeed = 16; hum.JumpPower = 50 end
        end)

    elseif name == "ROSTER" then
        scanWorld(true)
        addToggle("Hide Dead", "HideDead", true)
        addAction("Refresh Roster", function() clearContent(); AZ.RenderTab("ROSTER") end)
        for _, c in ipairs(AZ.Characters) do
            if not AZ.Settings.HideDead or c.Health > 0 then
                local label = (c.Player and c.Player.Name or c.Model.Name)
                    .. string.format(" | %dm | HP %d", math.floor((c.Root.Position - (charRoot() and charRoot().Position or c.Root.Position)).Magnitude), c.Health)
                addAction(label, function()
                    if Camera then
                        Camera.CameraType = Enum.CameraType.Scriptable
                        Camera.CFrame = CFrame.lookAt(c.Root.Position + Vector3.new(0, 5, 12), c.Root.Position)
                    end
                end)
            end
        end
        addAction("Restore Player Camera", function()
            if Camera then
                Camera.CameraType = Enum.CameraType.Custom
                local hum = charHumanoid()
                if hum then Camera.CameraSubject = hum end
            end
        end)
        addToggle("Camera Follow", "CameraFollow", false)

    elseif name == "INTERACT" then
        addAction("Approach Nearest Prompt", function()
            local p = nearestPrompt(nil)
            if p then task.spawn(function() approachPrompt(p) end) end
        end)
        addAction("Deposit / Sell", function()
            task.spawn(function() deposit() end)
        end)
        addAction("Nearest Crate Camera", function()
            local nearest, dist = nil, math.huge
            local root = charRoot()
            if not root then return end
            for inst, m in pairs(AZ.Markers) do
                if m.Kind == "CRATE" and m.Part then
                    local d = (m.Part.Position - root.Position).Magnitude
                    if d < dist then nearest = m.Part; dist = d end
                end
            end
            if nearest and Camera then
                Camera.CameraType = Enum.CameraType.Scriptable
                Camera.CFrame = CFrame.lookAt(nearest.Position + Vector3.new(0, 5, 12), nearest.Position)
            end
        end)
        addAction("Collect Prompts 50m", function() task.spawn(function() collectInRange(50) end) end)
        addAction("Collect Prompts 150m", function() task.spawn(function() collectInRange(150) end) end)

    elseif name == "LOOP" then
        addToggle("Interaction Loop", "LoopEnabled", false)
        addToggle("Auto Deposit", "AutoDeposit", false)
        addSlider("Inventory Threshold", "InventoryThreshold", 1, 100, 80)
        addSlider("Vehicle Speed Scale", "VehicleSpeedScale", 1, 5, 1)
        addAction("Stop Loops", function()
            AZ.Settings.LoopEnabled = false
            AZ.Settings.AutoDeposit = false
            clearContent(); AZ.RenderTab("LOOP")
        end)

    elseif name == "STATE" then
        addToggle("Health Sync", "HealthSync", false)
        addToggle("Camera Kick Damping", "RecoilDamping", false)
        addToggle("Reload Attribute Override", "ReloadOverride", false, function(v)
            local ch = Player.Character
            if not ch then return end
            for _, t in ipairs(ch:GetChildren()) do
                if t:IsA("Tool") then
                    if v then
                        if t:GetAttribute("AZ_OrigReload") == nil then
                            t:SetAttribute("AZ_OrigReload", t:GetAttribute("ReloadTime"))
                        end
                        t:SetAttribute("ReloadTime", 0.1)
                    else
                        local orig = t:GetAttribute("AZ_OrigReload")
                        if orig ~= nil then
                            t:SetAttribute("ReloadTime", orig)
                            t:SetAttribute("AZ_OrigReload", nil)
                        end
                    end
                end
            end
        end)
        addToggle("Anti-AFK", "AntiAFK", false)
        addToggle("Particle Cleanup", "ParticleCleanup", false, function(v)
            for _, inst in ipairs(Workspace:GetDescendants()) do
                if inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam") then
                    inst.Enabled = not v
                end
            end
        end)
        addAction("Diagnostics Print", function()
            local count = 0
            for _ in pairs(AZ.Markers) do count += 1 end
            print("[ALIOPZTE]", "v" .. AZ.Version, "running=" .. tostring(AZ.Running),
                "markers=" .. count, "chars=" .. #AZ.Characters)
        end)
        addAction("Whitelist Nearest", function()
            local t = nearestCharacter(1500)
            if t then AZ.Whitelist[t.Model.Name:lower()] = true; AZ.Blacklist[t.Model.Name:lower()] = nil end
        end)
        addAction("Blacklist Nearest", function()
            local t = nearestCharacter(1500)
            if t then AZ.Blacklist[t.Model.Name:lower()] = true; AZ.Whitelist[t.Model.Name:lower()] = nil end
        end)
        addAction("Clear Lists", function()
            table.clear(AZ.Whitelist); table.clear(AZ.Blacklist)
        end)
        addAction("Restore Camera", function()
            if Camera then
                Camera.CameraType = Enum.CameraType.Custom
                local hum = charHumanoid()
                if hum then Camera.CameraSubject = hum end
            end
        end)
    end
end

-- render loop -----------------------------------------------------------

local ringDrawing = nil
if hasDrawing then
    pcall(function()
        ringDrawing = Drawing.new("Circle")
        ringDrawing.Visible = false
        ringDrawing.Thickness = 1.5
        ringDrawing.NumSides = 48
        ringDrawing.Color = Accent
        ringDrawing.Filled = false
    end)
end

local lastAfk = 0
local lastLoop = 0

local function updateMarkers()
    local root = charRoot()
    local origin = root and root.Position or (Camera and Camera.CFrame.Position) or Vector3.zero
    local range = AZ.Settings.Range or 500

    for inst, m in pairs(AZ.Markers) do
        if not alive(inst) or not m.Part or not m.Part.Parent then
            removeMarker(inst)
        else
            local dist = (m.Part.Position - origin).Magnitude
            local inRange = dist <= range
            local labelText
            if m.Kind == "PLAYER" or m.Kind == "NPC" then
                local hp = m.Humanoid and math.floor(m.Humanoid.Health) or 0
                local name = inst.Name
                if m.Kind == "PLAYER" then
                    local plr = Players:GetPlayerFromCharacter(inst)
                    if plr then name = plr.DisplayName or plr.Name end
                end
                labelText = string.format("%s | %d HP | %dm", name, hp, math.floor(dist))
            else
                labelText = string.format("%s | %dm", m.Kind, math.floor(dist))
            end
            m.Label.Text = labelText
            m.Billboard.Enabled = inRange
            if m.Highlight then
                m.Highlight.Enabled = inRange and AZ.Settings.Glow == true
            end

            if m.Line then
                if AZ.Settings.Tracers and inRange and Camera then
                    local sp, onScreen = Camera:WorldToViewportPoint(m.Part.Position)
                    if onScreen and sp.Z > 0 then
                        local vp = Camera.ViewportSize
                        m.Line.Visible = true
                        m.Line.From = Vector2.new(vp.X / 2, vp.Y)
                        m.Line.To = Vector2.new(sp.X, sp.Y)
                    else
                        m.Line.Visible = false
                    end
                else
                    m.Line.Visible = false
                end
            end
        end
    end
end

local function render()
    if not AZ.Running then return end
    local cam = Workspace.CurrentCamera
    if cam then Camera = cam end
    if not Camera then return end

    updateMarkers()

    if ringDrawing then
        if AZ.Settings.RadiusRing then
            local vp = Camera.ViewportSize
            ringDrawing.Position = Vector2.new(vp.X / 2, vp.Y / 2)
            ringDrawing.Radius = 150
            ringDrawing.Visible = true
        else
            ringDrawing.Visible = false
        end
    end

    if AZ.Settings.CameraAlign then
        local target = nearestCharacter(AZ.Settings.FocusRadius or 300)
        if target then alignCamera(target) end
    end

    if AZ.Settings.CameraFollow then
        local target = nearestCharacter(1500)
        if target then
            Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, target.Root.Position)
        end
    end

    local hum = charHumanoid()
    if hum then
        if AZ.Settings.ContinuousJump and hum.FloorMaterial ~= Enum.Material.Air then
            hum.Jump = true
        end
        if AZ.Settings.HealthSync and hum.Health > 0 then
            hum.Health = hum.MaxHealth
        end
        if AZ.Settings.RecoilDamping then
            hum.CameraOffset = Vector3.zero
        end
    end

    if AZ.Settings.Stabilizer then
        local r = charRoot()
        if r then
            local v = r.AssemblyLinearVelocity
            r.AssemblyLinearVelocity = Vector3.new(v.X * 0.95, v.Y, v.Z * 0.95)
        end
    end

    if AZ.Settings.AntiAFK and os.clock() - lastAfk > 60 then
        lastAfk = os.clock()
        if VirtualUser then
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton1(Vector2.new())
            end)
        end
    end

    if AZ.Settings.ReloadOverride then
        local ch = Player.Character
        if ch then
            for _, t in ipairs(ch:GetChildren()) do
                if t:IsA("Tool") and t:GetAttribute("ReloadTime") ~= nil then
                    t:SetAttribute("ReloadTime", 0.1)
                end
            end
        end
    end
end

-- main loops ------------------------------------------------------------

local function loopThread()
    while AZ.Running do
        task.wait(1)
        if AZ.Settings.LoopEnabled then
            local p = nearestPrompt(nil)
            if p then approachPrompt(p) end
            if AZ.Settings.AutoDeposit then
                local ch = Player.Character
                local count = Player:GetAttribute("InventoryCount")
                    or (ch and ch:GetAttribute("InventoryCount")) or 0
                local cap = Player:GetAttribute("InventoryCapacity")
                    or (ch and ch:GetAttribute("InventoryCapacity")) or 100
                if typeof(count) == "number" and typeof(cap) == "number" and cap > 0 then
                    if count >= cap * (AZ.Settings.InventoryThreshold or 80) / 100 then
                        deposit()
                    end
                end
            end
        end
        local scale = AZ.Settings.VehicleSpeedScale or 1
        if scale > 1 then
            local root = charRoot()
            if root then
                for _, inst in ipairs(Workspace:GetDescendants()) do
                    if inst:IsA("VehicleSeat") then
                        local d = (inst.Position - root.Position).Magnitude
                        if d <= 40 then
                            if inst:GetAttribute("AZ_OrigSpeed") == nil then
                                inst:SetAttribute("AZ_OrigSpeed", inst.MaxSpeed)
                            end
                            inst.MaxSpeed = math.max(inst:GetAttribute("AZ_OrigSpeed") or 0, 80 * scale)
                        end
                    end
                end
            end
        end
    end
end

function AZ.Start()
    if AZ.Running then return AZ end
    AZ.Running = true
    clearContent()
    AZ.RenderTab("OVERLAY")
    setTab("OVERLAY")

    task.spawn(function()
        for remaining = 4, 1, -1 do
            if not AZ.Running then return end
            splashCount.Text = "INITIALIZING " .. remaining
            task.wait(1)
        end
        if Splash then Splash.Visible = false end
    end)
    skipBtn.MouseButton1Click:Connect(function()
        if Splash then Splash.Visible = false end
    end)

    task.spawn(function()
        while AZ.Running do
            pcall(function() scanWorld(false) end)
            task.wait(0.6)
        end
    end)

    track(RunService.RenderStepped:Connect(function()
        pcall(render)
    end))

    local loop = task.spawn(loopThread)
    table.insert(AZ.Threads, loop)

    track(UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == Enum.KeyCode.F4 then
            Panel.Visible = not Panel.Visible
        elseif input.KeyCode == Enum.KeyCode.RightShift then
            local t = nearestCharacter(AZ.Settings.FocusRadius or 300)
            if t then alignCamera(t) end
        elseif input.KeyCode == Enum.KeyCode.RightControl then
            local p = nearestPrompt(nil)
            if p then task.spawn(function() approachPrompt(p) end) end
        elseif input.KeyCode == Enum.KeyCode.F5 then
            local root = charRoot()
            if root then
                local best, dist = nil, math.huge
                for _, m in pairs(AZ.Markers) do
                    if m.Kind == "CRATE" and m.Part then
                        local d = (m.Part.Position - root.Position).Magnitude
                        if d < dist then best = m; dist = d end
                    end
                end
                if best and Camera then
                    Camera.CameraType = Enum.CameraType.Scriptable
                    Camera.CFrame = CFrame.lookAt(best.Part.Position + Vector3.new(0, 5, 12), best.Part.Position)
                end
            end
        end
    end))

    return AZ
end

function AZ.Stop()
    AZ.Running = false
    clearPageConns()
    for _, c in ipairs(AZ.Connections) do
        if c.Connected then pcall(function() c:Disconnect() end) end
    end
    table.clear(AZ.Connections)
    local cur = coroutine.running()
    for _, th in ipairs(AZ.Threads) do
        if th ~= cur then pcall(function() task.cancel(th) end) end
    end
    table.clear(AZ.Threads)
    clearMarkers()
    if ringDrawing then pcall(function() ringDrawing:Remove() end); ringDrawing = nil end
    if Camera then
        Camera.CameraType = Enum.CameraType.Custom
        local hum = charHumanoid()
        if hum then Camera.CameraSubject = hum end
    end
    if Screen and Screen.Parent then Screen:Destroy() end
    if MarkerFolder and MarkerFolder.Parent then MarkerFolder:Destroy() end
end

AZ.Start()
return AZ
