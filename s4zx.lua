--[[
    AIMBOT + RAYFIELD (Luau, executor) - PC e celular
    PC: tecla K abre/fecha a interface, botão direito ativa.
    Celular: segure o botão "AIM" na tela (modo "Botão na tela").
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
-- Detecção de dispositivo
-- ============================================================
local isTouch  = UserInputService.TouchEnabled
local hasMouse = UserInputService.MouseEnabled

-- ============================================================
-- Configuração
-- ============================================================
local CFG = {
    enabled    = false,
    activation = isTouch and "Botão na tela" or "Botão direito",
    part       = "Cabeça",
    priority   = "Mira",
    fov        = isTouch and 200 or 150,
    smooth     = isTouch and 2 or 5,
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
local touchHeld = false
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
-- Botão AIM (celular)
-- ============================================================
local aimBtn = nil
if isTouch then
    aimBtn = Instance.new("TextButton")
    aimBtn.Name = "AimbotButton"
    aimBtn.Size = UDim2.fromOffset(90, 90)
    aimBtn.Position = UDim2.new(1, -110, 0.5, -45) -- lado direito, meio da tela
    aimBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 100)
    aimBtn.BackgroundTransparency = 0.2
    aimBtn.Text = "AIM"
    aimBtn.TextColor3 = Color3.new(1, 1, 1)
    aimBtn.TextScaled = true
    aimBtn.Font = Enum.Font.GothamBold
    aimBtn.Parent = gui

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(1, 0)
    btnCorner.Parent = aimBtn

    local btnStroke = Instance.new("UIStroke")
    btnStroke.Thickness = 2
    btnStroke.Color = Color3.new(1, 1, 1)
    btnStroke.Transparency = 0.5
    btnStroke.Parent = aimBtn

    aimBtn.MouseButton1Down:Connect(function()
        touchHeld = true
        updateButtonVisual()
    end)
    aimBtn.MouseButton1Up:Connect(function()
        touchHeld = false
        updateButtonVisual()
    end)
end

function updateButtonVisual()
    if not aimBtn then return end
    if not CFG.enabled then
        aimBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 100)
    elseif touchHeld then
        aimBtn.BackgroundColor3 = Color3.fromRGB(255, 200, 0)
    else
        aimBtn.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
    end
end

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
    if not isTouch then
        return UserInputService:GetMouseLocation()
    end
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
    if CFG.activation == "Sempre" then return true end
    if CFG.activation == "Botão na tela" then return touchHeld or rightHeld end
    if CFG.activation == "Botão direito" then return rightHeld end
    return false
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
        return
    end

    local part
    target, part = pickTarget(cam, center)
    if not target or not part then return end

    local pos = part.Position + part.AssemblyLinearVelocity * CFG.predict
    local origin = cam.CFrame.Position
    if (pos - origin).Magnitude < 0.1 then return end

    local alpha = 1
    if CFG.smooth > 0 then
        alpha = 1 - math.exp(-dt * 60 / (1 + CFG.smooth))
    end
    cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(origin, pos), alpha)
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
    Callback = function(v) CFG.enabled = v; updateButtonVisual() end,
})
Main:CreateKeybind({
    Name = "Tecla para ligar/desligar", CurrentKeybind = "Q", HoldToInteract = false, Flag = "toggleKey",
    Callback = function()
        if alive then
            enabledToggle:Set(not CFG.enabled)
            updateButtonVisual()
        end
    end,
})

-- opções de ativação válidas para o dispositivo
local activationOptions = { "Sempre" }
if isTouch then table.insert(activationOptions, "Botão na tela") end
if hasMouse then table.insert(activationOptions, "Botão direito") end
dropdown(Main, "Ativação", "activation", activationOptions)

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
RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, step)

Rayfield:LoadConfiguration()

-- corrige ativação salva que não existe no dispositivo atual
if isTouch and not hasMouse and CFG.activation == "Botão direito" then
    CFG.activation = "Botão na tela"
elseif not isTouch and CFG.activation == "Botão na tela" then
    CFG.activation = "Botão direito"
end

updateButtonVisual()

Rayfield:Notify({ Title = "Aimbot", Content = "Carregado.", Duration = 4 })
