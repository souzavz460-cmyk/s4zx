--[[
    AIMBOT + RAYFIELD (Luau, executor) - mobile
    Ativação pelo toggle dentro da interface.
]]

local genv = (type(getgenv) == "function" and getgenv()) or _G
if type(genv.AimbotRayfieldUnload) == "function" then
    pcall(genv.AimbotRayfieldUnload)
end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer      = Players.LocalPlayer

if not UserInputService.TouchEnabled then
    warn("[Aimbot] Este script foi configurado apenas para dispositivos móveis.")
    return
end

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
local CFG = {
    enabled    = false,
    part       = "Cabeça",
    priority   = "Mira",
    fov        = 200,
    syncBody   = true,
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
local connections = {}
local lockedHumanoid = nil
local originalAutoRotate = nil

local function restoreBodyRotation()
    if lockedHumanoid and lockedHumanoid.Parent and originalAutoRotate ~= nil then
        pcall(function() lockedHumanoid.AutoRotate = originalAutoRotate end)
    end
    lockedHumanoid = nil
    originalAutoRotate = nil
end

local function syncBodyRotation(targetPosition)
    if not CFG.syncBody then
        restoreBodyRotation()
        return
    end

    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or not root:IsA("BasePart") then
        restoreBodyRotation()
        return
    end

    if lockedHumanoid ~= humanoid then
        restoreBodyRotation()
        lockedHumanoid = humanoid
        originalAutoRotate = humanoid.AutoRotate
    end

    humanoid.AutoRotate = false
    local direction = Vector3.new(
        targetPosition.X - root.Position.X,
        0,
        targetPosition.Z - root.Position.Z
    )
    if direction.Magnitude > 0.001 then
        root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
    end
end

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

local function screenCenter(cam)
    return cam.ViewportSize * 0.5
end

local function aimPart(char)
    for _, name in ipairs(PARTS[CFG.part] or PARTS["Cabeça"]) do
        local part = char:FindFirstChild(name)
        if part and part:IsA("BasePart") then return part end
    end
    return nil
end

local function isVisible(cam, char, part)
    local ignore = { cam }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    rayParams.FilterDescendantsInstances = ignore
    local origin = cam.CFrame.Position
    local hit = workspace:Raycast(origin, part.Position - origin, rayParams)
    return hit == nil or hit.Instance:IsDescendantOf(char)
end

-- ignoreFov: quando true (alvo sticky), não aplica o limite de FOV
local function evaluate(plr, cam, center, ignoreFov)
    if plr == LocalPlayer or plr.Parent ~= Players then return nil end
    if CFG.teamCheck and LocalPlayer.Team and plr.Team == LocalPlayer.Team then return nil end
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    if CFG.ignoreFF and char:FindFirstChildOfClass("ForceField") then return nil end
    local part = aimPart(char)
    if not part then return nil end

    local dist = (part.Position - cam.CFrame.Position).Magnitude
    if dist > CFG.maxDist then return nil end
    local point = cam:WorldToViewportPoint(part.Position)
    if point.Z <= 0 then return nil end
    local screenDist = (Vector2.new(point.X, point.Y) - center).Magnitude
    if not ignoreFov and screenDist > CFG.fov then return nil end
    if CFG.wallCheck and not isVisible(cam, char, part) then return nil end
    return part, screenDist, dist, hum.Health
end

local function pickTarget(cam, center)
    -- mantém o alvo atual mesmo que saia do FOV (sticky de verdade)
    if CFG.sticky and target then
        local part = evaluate(target, cam, center, true)
        if part then return target, part end
    end
    local bestPlr, bestPart, bestScore = nil, nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        local part, screenDist, dist, health = evaluate(plr, cam, center, false)
        if part then
            local score = screenDist
            if CFG.priority == "Distância" then
                score = dist
            elseif CFG.priority == "Menor vida" then
                score = health
            end
            if score < bestScore then
                bestPlr, bestPart, bestScore = plr, part, score
            end
        end
    end
    return bestPlr, bestPart
end

-- ============================================================
-- Loop principal
-- ============================================================
local function isActive()
    if not CFG.enabled then return false end
    return true
end

local function step(dt)
    if not alive then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local center = screenCenter(cam)

    circle.Visible = CFG.enabled and CFG.showFov
    circle.Position = UDim2.fromOffset(center.X, center.Y)
    circle.Size = UDim2.fromOffset(CFG.fov * 2, CFG.fov * 2)

    if not isActive() then
        target = nil
        restoreBodyRotation()
        return
    end

    local part
    target, part = pickTarget(cam, center)
    if not target or not part then
        restoreBodyRotation()
        return
    end

    local pos = part.Position + part.AssemblyLinearVelocity * CFG.predict
    local origin = cam.CFrame.Position
    if (pos - origin).Magnitude < 0.1 then
        restoreBodyRotation()
        return
    end

    -- Alinhamento direto, sem interpolação: a câmera aponta exatamente para o alvo.
    cam.CFrame = CFrame.lookAt(origin, pos)
    syncBodyRotation(pos)
end

local function unload()
    if not alive then return end
    alive = false
    restoreBodyRotation()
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
    Theme = "Default",
    ConfigurationSaving = { Enabled = true, FolderName = "AimbotRayfield", FileName = "Config" },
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
local enabledToggle = Main:CreateToggle({
    Name = "Ativar Aimbot", CurrentValue = CFG.enabled, Flag = "enabled",
    Callback = function(v)
        CFG.enabled = v
        if not v then
            target = nil
            restoreBodyRotation()
        end
    end,
})
Main:CreateSection("Mira")
dropdown(Main, "Parte do corpo", "part", { "Cabeça", "Peito", "Centro" })
dropdown(Main, "Prioridade", "priority", { "Mira", "Distância", "Menor vida" })
slider(Main, "Predição", "predict", 0, 0.5, 0.01, "s")
toggle(Main, "Manter o mesmo alvo", "sticky")
toggle(Main, "Sincronizar corpo com a câmera", "syncBody")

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

-- Executa no último estágio do frame para evitar que a câmera padrão sobrescreva a mira.
RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, step)

Rayfield:LoadConfiguration()

Rayfield:Notify({ Title = "Aimbot", Content = "Carregado.", Duration = 4 })
