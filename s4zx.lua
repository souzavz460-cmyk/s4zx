--[[
    AIMBOT + RAYFIELD (Luau, executor) - PC e celular
    Tecla K abre/fecha a interface no PC.
]]

local genv = (type(getgenv) == "function" and getgenv()) or _G
if type(genv.AimbotRayfieldUnload) == "function" then
    pcall(genv.AimbotRayfieldUnload)
end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer      = Players.LocalPlayer

local okLib, Rayfield = pcall(function()
    return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
end)
if not okLib or not Rayfield then
    warn("[Aimbot] Não foi possível carregar a Rayfield: " .. tostring(Rayfield))
    return
end

-- ============================================================
-- Configuração
-- ============================================================
local soToque = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local CFG = {
    enabled    = false,
    activation = soToque and "Sempre" or "Botão direito",
    part       = "Cabeça",
    priority   = "Mira",
    fov        = 150,
    smooth     = 5,
    predict    = 0,
    maxDist    = 1000,
    sticky     = true,
    teamCheck  = true,
    wallCheck  = true,
    ignoreFF   = true,
    showFov    = true,
    fovColor   = Color3.fromRGB(255, 70, 70),
}

local STEP_NAME = "AimbotRayfieldStep"
local alive = true
local target = nil
local rightHeld = false
local connections = {}

-- ============================================================
-- Círculo de FOV
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "AimbotFov"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local circle = Instance.new("Frame")
circle.AnchorPoint = Vector2.new(0.5, 0.5)
circle.BackgroundTransparency = 1
circle.Visible = false
circle.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(1, 0)
corner.Parent = circle

local stroke = Instance.new("UIStroke")
stroke.Thickness = 1.5
stroke.Color = CFG.fovColor
stroke.Parent = circle

-- ============================================================
-- Seleção de alvo
-- ============================================================
local PARTS = {
    ["Cabeça"] = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" },
    ["Peito"]  = { "UpperTorso", "Torso", "HumanoidRootPart", "Head" },
    ["Centro"] = { "HumanoidRootPart", "LowerTorso", "Torso", "Head" },
}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

CFG.activation = "Sempre"
CFG.method = "Câmera"
CFG.body = true
CFG.smooth = 2
CFG.fov = 250

local status = Instance.new("TextLabel")
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0, 40)
status.Size = UDim2.fromOffset(460, 20)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.new(1, 1, 1)
status.TextStrokeTransparency = 0.3
status.TextSize = 14
status.Text = ""
status.Parent = gui

local canMoveMouse = type(mousemoverel) == "function"
local function useMouse()
    return CFG.method == "Mouse" and canMoveMouse and UserInputService.MouseEnabled
end

local function screenCenter(cam)
    if useMouse() then return UserInputService:GetMouseLocation() end
    return cam.ViewportSize * 0.5
end

local function aimPart(char)
    for _, name in ipairs(PARTS[CFG.part] or PARTS["Cabeça"]) do
        local part = char:FindFirstChild(name, true)
        if part and part:IsA("BasePart") then return part end
    end
    return char.PrimaryPart or char:FindFirstChildWhichIsA("BasePart", true)
end

-- atravessa peças invisíveis ou sem colisão
local function isVisible(cam, char, part)
    local ignore = { cam }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    local origin = cam.CFrame.Position
    for _ = 1, 5 do
        rayParams.FilterDescendantsInstances = ignore
        local hit = workspace:Raycast(origin, part.Position - origin, rayParams)
        if not hit or hit.Instance:IsDescendantOf(char) then return true end
        if hit.Instance.Transparency < 0.8 and hit.Instance.CanCollide then return false end
        table.insert(ignore, hit.Instance)
    end
    return false
end

-- se todos estão no mesmo time, o filtro de aliados não se aplica
local function hasEnemyTeam()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Team ~= LocalPlayer.Team then return true end
    end
    return false
end

local function evaluate(plr, cam, center, locked, teams)
    if plr == LocalPlayer or plr.Parent ~= Players then return nil end
    if CFG.teamCheck and teams and LocalPlayer.Team and plr.Team == LocalPlayer.Team then
        return nil, "aliado"
    end
    local char = plr.Character
    local hum = char and char:FindFirstChildWhichIsA("Humanoid", true)
    if not hum or hum.Health <= 0 then return nil, "sem vida" end
    if CFG.ignoreFF and char:FindFirstChildOfClass("ForceField") then return nil, "ForceField" end
    local part = aimPart(char)
    if not part then return nil, "sem corpo" end
    local dist = (part.Position - cam.CFrame.Position).Magnitude
    if dist > CFG.maxDist then return nil, "longe" end
    local point = cam:WorldToViewportPoint(part.Position)
    local screenDist = (Vector2.new(point.X, point.Y) - center).Magnitude
    -- alvo já travado não se perde por sair do FOV
    if not locked and (point.Z <= 0 or screenDist > CFG.fov) then return nil, "fora do FOV" end
    if CFG.wallCheck and not isVisible(cam, char, part) then return nil, "parede" end
    return part, screenDist, dist, hum.Health
end

local function pickTarget(cam, center)
    local teams = hasEnemyTeam()
    if CFG.sticky and target then
        local part = evaluate(target, cam, center, true, teams)
        if part then return target, part end
    end
    local bestPlr, bestPart, bestScore, reasons = nil, nil, math.huge, {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local part, info, dist, health = evaluate(plr, cam, center, false, teams)
        if part then
            local score = info
            if CFG.priority == "Distância" then score = dist
            elseif CFG.priority == "Menor vida" then score = health end
            if score < bestScore then bestPlr, bestPart, bestScore = plr, part, score end
        elseif info then
            reasons[info] = (reasons[info] or 0) + 1
        end
    end
    return bestPlr, bestPart, reasons
end

local bodyHum, oldRotate
local function restoreBody()
    if bodyHum then
        local hum, value = bodyHum, oldRotate
        pcall(function() hum.AutoRotate = value end)
        bodyHum = nil
    end
end
-- o descarregamento chama Disconnect e devolve o giro normal
table.insert(connections, { Disconnect = restoreBody })

local function turnBody(pos)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not CFG.body or not hum or not root or hum.Health <= 0 or hum.Sit then
        restoreBody()
        return
    end
    if bodyHum ~= hum then
        restoreBody()
        bodyHum, oldRotate = hum, hum.AutoRotate
    end
    hum.AutoRotate = false
    local flat = Vector3.new(pos.X, root.Position.Y, pos.Z)
    if (flat - root.Position).Magnitude > 0.5 then
        root.CFrame = CFrame.lookAt(root.Position, flat)
    end
end

local function step(dt)
    if not alive then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local center = screenCenter(cam)
    circle.Visible = CFG.enabled and CFG.showFov
    circle.Position = UDim2.fromOffset(center.X, center.Y)
    circle.Size = UDim2.fromOffset(CFG.fov * 2, CFG.fov * 2)
    status.Visible = CFG.enabled

    if not CFG.enabled or (CFG.activation ~= "Sempre" and not rightHeld) then
        target = nil
        status.Text = "Segure o botão direito"
        restoreBody()
        return
    end

    local part, reasons
    target, part, reasons = pickTarget(cam, center)
    if not target or not part then
        local list = {}
        for name, n in pairs(reasons or {}) do table.insert(list, name .. ": " .. n) end
        status.Text = "Sem alvo | " .. table.concat(list, ", ")
        restoreBody()
        return
    end
    status.Text = "Alvo: " .. target.Name

    local pos = part.Position + part.AssemblyLinearVelocity * CFG.predict
    local alpha = 1
    if CFG.smooth > 0 then alpha = 1 - math.exp(-dt * 60 / (1 + CFG.smooth)) end

    local point = cam:WorldToViewportPoint(pos)
    if useMouse() and point.Z > 0 then
        local delta = Vector2.new(point.X, point.Y) - UserInputService:GetMouseLocation()
        local gain = math.min(alpha, 0.5)
        mousemoverel(delta.X * gain, delta.Y * gain)
    else
        local origin = cam.CFrame.Position
        if (pos - origin).Magnitude > 0.1 then
            cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(origin, pos), alpha)
        end
    end
    turnBody(pos)
end
table.insert(connections, UserInputService.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rightHeld = true end
end))
table.insert(connections, UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rightHeld = false end
end))

local function unload()
    if not alive then return end
    alive = false
    pcall(function() RunService:UnbindFromRenderStep(STEP_NAME) end)
    for _, c in ipairs(connections) do c:Disconnect() end
    gui:Destroy()
    genv.AimbotRayfieldUnload = nil
    pcall(function() Rayfield:Destroy() end)
end
genv.AimbotRayfieldUnload = unload

-- ============================================================
-- Interface Rayfield
-- ============================================================
local Window = Rayfield:CreateWindow({
    Name = "Aimbot",
    Icon = 0,
    LoadingTitle = "Aimbot",
    LoadingSubtitle = "Carregando...",
    ShowText = "Aimbot",
    Theme = "Default",
    ToggleUIKeybind = "K",
    ConfigurationSaving = { Enabled = true, FolderName = "AimbotRayfield", FileName = "Config2" },
    KeySystem = false,
})

local function toggle(tab, name, key)
    return tab:CreateToggle({
        Name = name, CurrentValue = CFG[key], Flag = key,
        Callback = function(v) CFG[key] = v end,
    })
end

local function slider(tab, name, key, min, max, inc, suffix)
    return tab:CreateSlider({
        Name = name, Range = { min, max }, Increment = inc, Suffix = suffix,
        CurrentValue = CFG[key], Flag = key,
        Callback = function(v) CFG[key] = v end,
    })
end

local function dropdown(tab, name, key, options)
    return tab:CreateDropdown({
        Name = name, Options = options, CurrentOption = { CFG[key] },
        MultipleOptions = false, Flag = key,
        Callback = function(v)
            CFG[key] = (type(v) == "table" and v[1]) or (type(v) == "string" and v) or CFG[key]
            target = nil
        end,
    })
end

local Main = Window:CreateTab("Aimbot")
Main:CreateSection("Principal")
local enabledToggle = toggle(Main, "Ativar Aimbot", "enabled")
Main:CreateKeybind({
    Name = "Tecla para ligar/desligar", CurrentKeybind = "Q", HoldToInteract = false, Flag = "toggleKey",
    Callback = function() if alive then enabledToggle:Set(not CFG.enabled) end end,
})
dropdown(Main, "Ativação", "activation", { "Sempre", "Botão direito" })
dropdown(Main, "Método", "method", { "Câmera", "Mouse" })
toggle(Main, "Virar o corpo para o alvo", "body")
Main:CreateSection("Mira")
dropdown(Main, "Parte do corpo", "part", { "Cabeça", "Peito", "Centro" })
dropdown(Main, "Prioridade", "priority", { "Mira", "Distância", "Menor vida" })
slider(Main, "Suavidade (0 = instantâneo)", "smooth", 0, 30, 1, "")
slider(Main, "Predição", "predict", 0, 0.5, 0.01, "s")
toggle(Main, "Manter o mesmo alvo", "sticky")

local Filters = Window:CreateTab("Filtros")
toggle(Filters, "Ignorar aliados", "teamCheck")
toggle(Filters, "Checar parede", "wallCheck")
toggle(Filters, "Ignorar ForceField", "ignoreFF")
slider(Filters, "Distância máxima", "maxDist", 50, 5000, 50, "studs")

local Visual = Window:CreateTab("FOV")
toggle(Visual, "Mostrar círculo", "showFov")
slider(Visual, "Tamanho do FOV", "fov", 20, 800, 10, "px")
Visual:CreateColorPicker({
    Name = "Cor do círculo", Color = CFG.fovColor, Flag = "fovColor",
    Callback = function(v) CFG.fovColor = v; stroke.Color = v end,
})

local System = Window:CreateTab("Sistema")
System:CreateButton({ Name = "Descarregar script", Callback = unload })

-- roda depois da câmera padrão do Roblox
RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value + 1, step)

Rayfield:LoadConfiguration()
Rayfield:Notify({ Title = "Aimbot", Content = "Carregado.", Duration = 4 })
