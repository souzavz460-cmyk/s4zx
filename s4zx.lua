--[[
    SOUSA AIMBOT (standalone) v1.0 - Luau, executor

    Aimbot "visível": gira a câmera pro alvo dentro do FOV, opcionalmente trava o
    corpo (yaw) e alinha a arma equipada (Tool.Grip) na mesma direção. É client-side
    puro: não usa remote, não precisa de hookmetamethod/hookfunction, roda em
    qualquer executor que aceite LocalScript normal.

    Diferença pro Silent Aim de outro script seu: aquele reescreve o remote sem
    mexer na câmera (invisível); este gira a câmera de verdade (visível, estilo
    "ADS trava no alvo").

    LIMITAÇÃO IMPORTANTE: isto não atira e não garante acerto no servidor por si só.
    Se o jogo valida o tiro via raycast/direção vindos do cliente, girar a câmera é
    o suficiente. Se o jogo usa outro método de hit-detection, aimbot visual sozinho
    não muda o resultado no servidor. Não testado dentro do Roblox; só verificação
    estática de estrutura e fluxo.

    R6:  Head, Torso, Left Arm, Right Arm, Left Leg, Right Leg, HumanoidRootPart
    R15: Head, UpperTorso, LowerTorso, LeftUpperArm, LeftLowerArm, LeftHand,
         RightUpperArm, RightLowerArm, RightHand, LeftUpperLeg, LeftLowerLeg,
         LeftFoot, RightUpperLeg, RightLowerLeg, RightFoot, HumanoidRootPart
]]

local genv = (type(getgenv) == "function" and getgenv()) or _G

local Boot = { gui = nil, label = nil }

local function guiCandidates()
    local out, seen = {}, {}
    local function add(parent)
        if parent and not seen[parent] then
            seen[parent] = true
            out[#out + 1] = parent
        end
    end
    pcall(function()
        if type(gethui) == "function" then add(gethui()) end
    end)
    pcall(function()
        local players = game:GetService("Players")
        local lp = players.LocalPlayer
        if lp then add(lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)) end
    end)
    pcall(function() add(game:GetService("CoreGui")) end)
    return out
end

local function bootStatus(message, isError)
    local ok = pcall(function()
        if not Boot.gui or not Boot.gui.Parent then
            for _, parent in ipairs(guiCandidates()) do
                local success, gui = pcall(function()
                    local g = Instance.new("ScreenGui")
                    g.Name = "SousaAimbotBootStatus"
                    g.ResetOnSpawn = false
                    g.IgnoreGuiInset = true
                    g.DisplayOrder = 10001
                    g.Parent = parent
                    return g
                end)
                if success and gui then
                    Boot.gui = gui
                    local panel = Instance.new("Frame")
                    panel.Name = "Status"
                    panel.AnchorPoint = Vector2.new(0.5, 0)
                    panel.Position = UDim2.new(0.5, 0, 0, 8)
                    panel.Size = UDim2.fromOffset(340, 42)
                    panel.BackgroundColor3 = Color3.fromRGB(18, 20, 27)
                    panel.BorderSizePixel = 0
                    panel.Parent = gui
                    local corner = Instance.new("UICorner")
                    corner.CornerRadius = UDim.new(0, 8)
                    corner.Parent = panel
                    local label = Instance.new("TextLabel")
                    label.Name = "Message"
                    label.BackgroundTransparency = 1
                    label.Position = UDim2.fromOffset(10, 4)
                    label.Size = UDim2.new(1, -20, 1, -8)
                    label.Font = Enum.Font.Code
                    label.TextSize = 12
                    label.TextWrapped = true
                    label.TextColor3 = Color3.fromRGB(120, 255, 180)
                    label.Text = tostring(message)
                    label.Parent = panel
                    Boot.label = label
                    break
                end
            end
        end
        if Boot.label and Boot.label.Parent then
            Boot.label.Text = tostring(message)
            Boot.label.TextColor3 = isError and Color3.fromRGB(255, 125, 125) or Color3.fromRGB(120, 255, 180)
        end
    end)
    return ok and Boot.gui ~= nil
end

local function fatal(msg)
    msg = tostring(msg)
    warn("[Sousa Aimbot] ERRO AO CARREGAR: " .. msg)
    bootStatus("SOUSA AIMBOT - ERRO AO CARREGAR\n" .. string.sub(msg, 1, 700), true)
    for _, parent in ipairs(guiCandidates()) do
        local ok = pcall(function()
            local sg = Instance.new("ScreenGui")
            sg.Name = "SousaAimbotError"
            sg.ResetOnSpawn = false
            sg.IgnoreGuiInset = true
            sg.DisplayOrder = 10000
            sg.Parent = parent
            local panel = Instance.new("Frame")
            panel.Size = UDim2.new(1, -30, 0, 220)
            panel.Position = UDim2.fromOffset(15, 15)
            panel.BackgroundColor3 = Color3.fromRGB(40, 0, 0)
            panel.BorderSizePixel = 0
            panel.Parent = sg
            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -20, 1, -20)
            lbl.Position = UDim2.fromOffset(10, 10)
            lbl.BackgroundTransparency = 1
            lbl.TextColor3 = Color3.fromRGB(255, 150, 150)
            lbl.TextSize = 12
            lbl.Font = Enum.Font.Code
            lbl.TextWrapped = true
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.TextYAlignment = Enum.TextYAlignment.Top
            lbl.Text = "[Sousa Aimbot] Erro ao carregar:\n\n" .. string.sub(msg, 1, 1600)
            lbl.Parent = panel
            task.delay(45, function() pcall(function() sg:Destroy() end) end)
        end)
        if ok then return end
    end
end

local function main()

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local TweenService     = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

local VERSION = "1.0"
local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local Env = { dead = false }
local unload

-- ============================================================
-- Janitor + safe (mesmo padrão do Sousa Mods)
-- ============================================================
local Janitor = { items = {} }
function Janitor.add(item)
    Janitor.items[#Janitor.items + 1] = item
    return item
end
function Janitor.connect(signal, fn)
    return Janitor.add(signal:Connect(fn))
end
function Janitor.clean()
    local items = Janitor.items
    Janitor.items = {}
    for i = #items, 1, -1 do
        local it = items[i]
        local t = typeof(it)
        if t == "RBXScriptConnection" then
            pcall(function() it:Disconnect() end)
        elseif t == "Instance" then
            pcall(function() it:Destroy() end)
        elseif t == "function" then
            pcall(it)
        end
    end
end

local errLast = {}
local function safe(tag, fn, ...)
    local ok, e = pcall(fn, ...)
    if not ok then
        local now = os.clock()
        if not errLast[tag] or now - errLast[tag] > 8 then
            errLast[tag] = now
            warn("[Sousa Aimbot] erro em " .. tag .. ": " .. tostring(e))
            if Env.notifyError then pcall(Env.notifyError, tag, tostring(e)) end
        end
    end
    return ok
end

-- limpa uma sessão anterior deste mesmo script
do
    if type(genv.SousaAimbot) == "table" and type(genv.SousaAimbot.Unload) == "function" then
        pcall(genv.SousaAimbot.Unload)
    end
    genv.SousaAimbot = nil
    local names = { "SousaAimbotUI", "SousaAimbotOverlay", "SousaAimbotError" }
    local parents = {}
    pcall(function() parents[#parents + 1] = game:GetService("CoreGui") end)
    pcall(function() if type(gethui) == "function" then parents[#parents + 1] = gethui() end end)
    pcall(function() parents[#parents + 1] = LocalPlayer:FindFirstChildOfClass("PlayerGui") end)
    for _, p in ipairs(parents) do
        for _, n in ipairs(names) do
            pcall(function()
                local o = p:FindFirstChild(n)
                if o then o:Destroy() end
            end)
        end
    end
end

-- ============================================================
-- Configuração
-- ============================================================
local DEFAULTS = {
    enabled = false,
    aimKey = "MouseButton2",      -- "MouseButton2"/"MouseButton3" ou nome de KeyCode (ex: "T")
    aimMode = "Hold",             -- "Hold" ou "Toggle"
    part = "Head",                -- Head / Neck / Chest / Root
    fov = 120,                    -- raio do FOV em pixels na tela
    showFov = true,
    centerMode = "Screen",        -- Screen ou Mouse
    smoothness = 0.22,            -- 0..1 (maior = trava mais rápido)
    predict = 0,                  -- segundos de predição de movimento
    wallCheck = true,
    teamCheck = true,
    ignoreFF = true,
    ignoreFriends = false,
    maxDist = 0,                  -- 0 = sem limite
    priority = "Crosshair",       -- Crosshair / Distance / Health
    lockBody = false,
    bodyTorque = 30000,
    alignWeapon = false,
    weaponSmoothness = 0.35,
}
local CFG = {}
for k, v in pairs(DEFAULTS) do CFG[k] = v end

-- ============================================================
-- Personagem: R6 e R15 (fallback automático pelos nomes padrão)
-- ============================================================
local function findCharacterRoot(char)
    local candidates = {}
    local function add(part)
        if part and part:IsA("BasePart") then candidates[#candidates + 1] = part end
    end
    add(char:FindFirstChild("HumanoidRootPart", true))
    add(char.PrimaryPart)
    add(char:FindFirstChild("UpperTorso", true))
    add(char:FindFirstChild("Torso", true))
    add(char:FindFirstChild("Head", true))
    if candidates[1] then return candidates[1] end
    local ok, part = pcall(function() return char:FindFirstChildWhichIsA("BasePart", true) end)
    return (ok and part) or nil
end

local function charParts(plr)
    local char = plr and plr.Character
    if not char or not char:IsA("Model") then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid") or char:FindFirstChildWhichIsA("Humanoid", true)
    if not hum or hum.Health <= 0 then return nil end
    local root = findCharacterRoot(char)
    if not root then return nil end
    return char, hum, root
end

-- ponto de mira por parte do corpo; cai pra R6 automaticamente se não achar os nomes de R15
local function pointOf(char, which)
    local upperTorso = char:FindFirstChild("UpperTorso")
    local head = char:FindFirstChild("Head")
    local torso = upperTorso or char:FindFirstChild("LowerTorso") or char:FindFirstChild("Torso")
    local root = char:FindFirstChild("HumanoidRootPart")

    local part
    if which == "Head" then
        part = head or torso or root
    elseif which == "Chest" then
        part = torso or root or head
    elseif which == "Root" then
        part = root or torso or head
    elseif which == "Neck" then
        if head and torso then
            return (head.Position + torso.Position) * 0.5, head
        end
        part = head or torso or root
    end
    if not part then
        local ok, p = pcall(function() return char:FindFirstChildWhichIsA("BasePart", true) end)
        part = ok and p or nil
    end
    if part then return part.Position, part end
    return nil
end

local function isTeammate(plr)
    if plr == LocalPlayer then return true end
    local mine, theirs = LocalPlayer.Team, plr.Team
    if mine == nil or theirs == nil then return false end
    return mine == theirs
end

local friendCache = {}
local function isFriend(plr)
    local c = friendCache[plr.UserId]
    if c == nil then
        friendCache[plr.UserId] = false
        task.spawn(function()
            local ok, res = pcall(function() return LocalPlayer:IsFriendsWith(plr.UserId) end)
            friendCache[plr.UserId] = (ok and res == true)
        end)
        return false
    end
    return c
end

local function targetParts(plr)
    if plr == LocalPlayer then return nil end
    local char, hum, root = charParts(plr)
    if not char then return nil end
    if CFG.teamCheck and isTeammate(plr) then return nil end
    if CFG.ignoreFF and char:FindFirstChildOfClass("ForceField") then return nil end
    if CFG.ignoreFriends and isFriend(plr) then return nil end
    return char, hum, root
end

local function equippedTool()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Tool")
end

-- ============================================================
-- Targeting: escolha de alvo por FOV (em pixels), prioridade e wall-check
-- ============================================================
local Targeting = {}
do
    local rayParams = RaycastParams.new()
    local okf = pcall(function() rayParams.FilterType = Enum.RaycastFilterType.Exclude end)
    if not okf then pcall(function() rayParams.FilterType = Enum.RaycastFilterType.Blacklist end) end
    rayParams.IgnoreWater = true

    local function ignoreList()
        local ig = {}
        local c = LocalPlayer.Character
        if c then ig[#ig + 1] = c end
        local cam = Workspace.CurrentCamera
        if cam then ig[#ig + 1] = cam end
        return ig
    end

    function Targeting.center(mode)
        if mode == "Mouse" and UserInputService.MouseEnabled then
            return UserInputService:GetMouseLocation()
        end
        local cam = Workspace.CurrentCamera
        local vs = (cam and cam.ViewportSize) or Vector2.new(800, 450)
        return Vector2.new(vs.X * 0.5, vs.Y * 0.5)
    end

    function Targeting.visible(origin, pos, char)
        local ignore = ignoreList()
        local dir = pos - origin
        for _ = 1, 32 do
            rayParams.FilterDescendantsInstances = ignore
            local hit = Workspace:Raycast(origin, dir, rayParams)
            if not hit then return true end
            local inst = hit.Instance
            if inst:IsDescendantOf(char) then return true end
            local okp, seeThru = pcall(function()
                return inst.Transparency >= 0.9 or not inst.CanCollide
            end)
            if okp and seeThru then
                ignore[#ignore + 1] = inst
            else
                return false
            end
        end
        return false
    end

    -- opts: part, fov, center, wall, predict, priority, maxDist
    function Targeting.pick(o)
        local cam = Workspace.CurrentCamera
        if not cam then return nil end
        local center = Targeting.center(o.center)
        local camPos = cam.CFrame.Position
        local cands = {}
        local list = Players:GetPlayers()

        for i = 1, #list do
            local plr = list[i]
            local okCandidate, candidate = pcall(function()
                local char, hum, root = targetParts(plr)
                if not char then return nil end

                local pos, part = pointOf(char, o.part)
                if not pos or not part then return nil end

                if o.predict and o.predict > 0 then
                    local okv, vel = pcall(function() return part.AssemblyLinearVelocity end)
                    if okv and vel then pos = pos + vel * o.predict end
                end

                local sp = cam:WorldToViewportPoint(pos)
                if sp.Z <= 0 then return nil end
                local dx, dy = sp.X - center.X, sp.Y - center.Y
                local d2 = math.sqrt(dx * dx + dy * dy)
                local dist = (root.Position - camPos).Magnitude
                local withinMax = (o.maxDist == nil) or (o.maxDist <= 0) or (dist <= o.maxDist)
                if d2 > o.fov or not withinMax then return nil end

                local score
                if o.priority == "Distance" then score = dist
                elseif o.priority == "Health" then score = hum.Health
                else score = d2 end

                return {
                    player = plr, char = char, hum = hum, root = root, pos = pos, part = part,
                    d2 = d2, dist = dist, score = score,
                }
            end)
            if okCandidate and candidate then
                cands[#cands + 1] = candidate
            end
        end

        if #cands == 0 then return nil end
        table.sort(cands, function(a, b) return a.score < b.score end)
        for i = 1, #cands do
            local c = cands[i]
            if not o.wall then return c end
            local okVisible, isVisible = pcall(Targeting.visible, camPos, c.pos, c.char)
            if okVisible and isVisible then return c end
        end
        return nil
    end
end

-- ============================================================
-- Overlay: círculo de FOV e marcador no alvo
-- ============================================================
local Overlay = { circle = nil, stroke = nil, dot = nil, target = nil }

local function overlayMk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end

function Overlay.build(parent)
    Overlay.circle = overlayMk("Frame", {
        Name = "Fov", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
        BorderSizePixel = 0, Visible = false, Size = UDim2.fromOffset(100, 100),
    }, parent)
    overlayMk("UICorner", { CornerRadius = UDim.new(1, 0) }, Overlay.circle)
    Overlay.stroke = overlayMk("UIStroke", {
        Color = Color3.fromRGB(255, 120, 120), Thickness = 1.5, Transparency = 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, Overlay.circle)

    Overlay.dot = overlayMk("Frame", {
        Name = "Mark", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10),
        BackgroundColor3 = Color3.fromRGB(255, 90, 90), BorderSizePixel = 0, Visible = false,
    }, parent)
    overlayMk("UICorner", { CornerRadius = UDim.new(1, 0) }, Overlay.dot)
    overlayMk("UIStroke", {
        Color = Color3.fromRGB(0, 0, 0), Thickness = 1.5, Transparency = 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, Overlay.dot)
end

function Overlay.update()
    local center = Targeting.center(CFG.centerMode)
    local showFov = CFG.showFov
    Overlay.circle.Visible = showFov
    if showFov then
        Overlay.circle.Position = UDim2.fromOffset(center.X, center.Y)
        local size = CFG.fov * 2
        Overlay.circle.Size = UDim2.fromOffset(size, size)
    end
    local cam = Workspace.CurrentCamera
    local tgt = Overlay.target
    if CFG.enabled and tgt and cam then
        local projected, onScreen = cam:WorldToViewportPoint(tgt.pos)
        local ok = projected.Z > 0
        Overlay.dot.Visible = ok
        if ok then
            Overlay.dot.Position = UDim2.fromOffset(projected.X, projected.Y)
        end
    else
        Overlay.dot.Visible = false
    end
end

-- ============================================================
-- Aim: câmera, corpo (BodyGyro, só yaw) e arma (Tool.Grip)
-- ============================================================
local Aim = { target = nil, active = false }
local Body = { gyro = nil, hum = nil }
local Weapon = { tool = nil }

local function wantsAim()
    if not CFG.enabled then return false end
    if CFG.aimMode == "Toggle" then return Aim.toggled end
    return Aim.held
end

function Aim.step(dt)
    local active = wantsAim()
    Aim.active = active
    if not active then
        Aim.target = nil
        Overlay.target = nil
        return
    end

    Aim.target = Targeting.pick({
        part = CFG.part, fov = CFG.fov, center = CFG.centerMode, wall = CFG.wallCheck,
        predict = CFG.predict, priority = CFG.priority, maxDist = CFG.maxDist,
    })
    Overlay.target = Aim.target
    if not Aim.target then return end

    local cam = Workspace.CurrentCamera
    if not cam then return end
    local camPos = cam.CFrame.Position
    local desired = CFrame.lookAt(camPos, Aim.target.pos)
    local alpha = 1 - (1 - clamp(CFG.smoothness, 0.01, 1)) ^ (clamp(dt, 0.001, 0.1) * 60)
    cam.CFrame = cam.CFrame:Lerp(desired, alpha)
end

-- Gira só o yaw (eixo Y) do HumanoidRootPart em direção ao alvo via BodyGyro, sem
-- travar o pitch (senão o personagem deitaria/levantaria o corpo todo, o que fica
-- visualmente quebrado). Desliga e destrói o BodyGyro assim que o aim para.
function Body.step()
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

    if not CFG.lockBody or not Aim.active or not Aim.target or not root or not hum or hum.Health <= 0 then
        if Body.gyro then
            pcall(function() Body.gyro:Destroy() end)
            Body.gyro = nil
        end
        return
    end

    if not Body.gyro or Body.gyro.Parent ~= root then
        if Body.gyro then pcall(function() Body.gyro:Destroy() end) end
        local bg = Instance.new("BodyGyro")
        bg.Name = "SousaAimbotBodyGyro"
        bg.MaxTorque = Vector3.new(0, CFG.bodyTorque, 0)
        bg.P = 9e4
        bg.CFrame = root.CFrame
        bg.Parent = root
        Body.gyro = bg
    end

    local flat = Aim.target.pos - root.Position
    flat = Vector3.new(flat.X, 0, flat.Z)
    if flat.Magnitude > 0.01 then
        Body.gyro.MaxTorque = Vector3.new(0, CFG.bodyTorque, 0)
        Body.gyro.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
    end
end

-- Alinha a Tool equipada (via Grip) na direção do alvo. Melhor esforço: gira a tool
-- inteira no pulso, não dobra o braço (isso exigiria mexer no Motor6D do ombro, que
-- varia por jogo/animação e eu não tenho como calibrar sem o jogo). Em ângulos
-- extremos o visual fica estranho; ajuste weaponSmoothness se parecer nervoso.
function Weapon.step(dt)
    local tool = equippedTool()
    if not CFG.alignWeapon or not Aim.active or not Aim.target or not tool then
        Weapon.tool = nil
        return
    end
    local handle = tool:FindFirstChild("Handle")
    if not handle then return end

    if Weapon.tool ~= tool then
        Weapon.tool = tool
        Weapon.baseGrip = tool.Grip
    end
    local baseGrip = Weapon.baseGrip or tool.Grip

    local dir = Aim.target.pos - handle.Position
    if dir.Magnitude < 0.05 then return end
    -- Direção desejada no espaço do Handle (a mesma rotação de Grip é relativa ao
    -- punho, então convertemos a direção do mundo pro espaço local do Handle antes
    -- de aplicar como rotação do Grip).
    local localDir = handle.CFrame:VectorToObjectSpace(dir.Unit)
    local desiredRot = CFrame.lookAt(Vector3.new(), localDir)
    local desiredGrip = CFrame.new(baseGrip.Position) * desiredRot * CFrame.Angles(0, math.pi, 0)

    local alpha = 1 - (1 - clamp(CFG.weaponSmoothness, 0.01, 1)) ^ (clamp(dt, 0.001, 0.1) * 60)
    local ok = pcall(function()
        tool.Grip = tool.Grip:Lerp(desiredGrip, alpha)
    end)
    if not ok then Weapon.tool = nil end
end

-- ============================================================
-- Entrada: tecla/botão de mira (Hold ou Toggle)
-- ============================================================
local function inputMatches(input, name)
    if not name or name == "None" then return false end
    local t = input.UserInputType
    if t == Enum.UserInputType.Keyboard then
        return input.KeyCode.Name == name
    end
    return t.Name == name
end

-- ============================================================
-- UI (compacta, autônoma - script separado do Sousa Mods)
-- ============================================================
local C = {
    bg = Color3.fromRGB(14, 15, 20), card = Color3.fromRGB(23, 25, 33),
    card2 = Color3.fromRGB(33, 36, 48), stroke = Color3.fromRGB(46, 50, 66),
    text = Color3.fromRGB(235, 238, 245), sub = Color3.fromRGB(145, 151, 170),
    off = Color3.fromRGB(52, 56, 74), accent = Color3.fromRGB(240, 60, 60),
    white = Color3.fromRGB(255, 255, 255),
}

local function mk(class, props, parent)
    local o = Instance.new(class)
    if props then for k, v in pairs(props) do o[k] = v end end
    if parent then o.Parent = parent end
    return o
end
local function round(o, r) return mk("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function roundFull(o) return mk("UICorner", { CornerRadius = UDim.new(1, 0) }, o) end
local function outline(o, color, th, tr)
    return mk("UIStroke", { Color = color, Thickness = th or 1, Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function vlist(o, gap)
    return mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap or 6) }, o)
end
local function padding(o, l, t, r, b)
    return mk("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingTop = UDim.new(0, t),
        PaddingRight = UDim.new(0, r), PaddingBottom = UDim.new(0, b) }, o)
end
local function text(parent, props)
    local p = { BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 13,
        TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }
    for k, v in pairs(props) do p[k] = v end
    return mk("TextLabel", p, parent)
end
local function tween(o, props, t)
    if t == 0 then
        pcall(function() for k, v in pairs(props) do o[k] = v end end)
        return
    end
    pcall(function()
        TweenService:Create(o, TweenInfo.new(t or 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
    end)
end

local UI = { controls = {}, visible = true, keyCapture = nil }

local function guiParent()
    for _, parent in ipairs(guiCandidates()) do
        local probe
        local ok = pcall(function()
            probe = Instance.new("ScreenGui")
            probe.Name = "SousaAimbotProbe"
            probe.Parent = parent
        end)
        if ok and probe and probe.Parent then
            pcall(function() probe:Destroy() end)
            return parent
        end
        pcall(function() if probe then probe:Destroy() end end)
    end
    error("Não foi possível criar ScreenGui em gethui, PlayerGui ou CoreGui.")
end

local activeDrag = nil
local function startDrag(input, update, finish)
    if activeDrag and activeDrag.finish then pcall(activeDrag.finish) end
    local d = { input = input, update = update, finish = finish }
    activeDrag = d
    local conn
    conn = input.Changed:Connect(function()
        if input.UserInputState == Enum.UserInputState.End then
            conn:Disconnect()
            if activeDrag == d then activeDrag = nil; if finish then pcall(finish) end end
        end
    end)
    Janitor.add(conn)
end

function UI.notify(title, msg, dur)
    if not UI.toasts then return end
    local toast = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = C.card, BorderSizePixel = 0,
    }, UI.toasts)
    round(toast, 8)
    outline(toast, C.accent, 1)
    padding(toast, 12, 8, 10, 8)
    vlist(toast, 2)
    text(toast, { Size = UDim2.new(1, 0, 0, 16), Text = tostring(title), Font = Enum.Font.GothamBold,
        TextSize = 13, TextColor3 = C.accent, LayoutOrder = 1 })
    text(toast, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        Text = tostring(msg or ""), TextWrapped = true, TextColor3 = C.sub, TextSize = 12,
        TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 2 })
    task.delay(dur or 4, function() if toast and toast.Parent then toast:Destroy() end end)
end

local Page = {}
Page.__index = Page
function Page:_order()
    self.n = self.n + 1
    return self.n
end
function Page:_row(h)
    local row = mk("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = C.card,
        BorderSizePixel = 0, LayoutOrder = self:_order() }, self.frame)
    round(row, 8)
    outline(row, C.stroke, 1, 0.68)
    return row
end
function Page:Section(txt)
    local f = mk("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = self:_order() }, self.frame)
    local bar = mk("Frame", { Size = UDim2.fromOffset(3, 13), Position = UDim2.new(0, 2, 0.5, -7),
        BackgroundColor3 = C.accent, BorderSizePixel = 0 }, f)
    round(bar, 2)
    text(f, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -18, 1, 0), Text = string.upper(txt),
        Font = Enum.Font.GothamBold, TextSize = 11 })
end
function Page:Label(txt)
    local row = mk("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = C.card, BorderSizePixel = 0, LayoutOrder = self:_order() }, self.frame)
    round(row, 8)
    outline(row, C.stroke, 1, 0.72)
    padding(row, 12, 8, 10, 8)
    text(row, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = txt,
        TextWrapped = true, TextColor3 = C.sub, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top })
end
function Page:Toggle(o)
    local row = self:_row(36)
    text(row, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -72, 1, 0), Text = o.name })
    local sw = mk("Frame", { Size = UDim2.fromOffset(40, 22), Position = UDim2.new(1, -52, 0.5, -11),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    roundFull(sw)
    local knob = mk("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3),
        BackgroundColor3 = C.white, BorderSizePixel = 0 }, sw)
    roundFull(knob)
    local state = CFG[o.flag] == true
    local ctl = {}
    local function render(t)
        tween(sw, { BackgroundColor3 = state and C.accent or C.off }, t)
        tween(knob, { Position = state and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3) }, t)
    end
    render(0)
    ctl.set = function(v, quiet)
        state = v and true or false
        CFG[o.flag] = state
        render()
        if o.callback and not quiet then safe("cb:" .. o.flag, o.callback, state) end
    end
    ctl.get = function() return state end
    local hit = mk("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    Janitor.add(hit.Activated:Connect(function() ctl.set(not state) end))
    UI.controls[o.flag] = ctl
    return ctl
end
function Page:Slider(o)
    local row = self:_row(50)
    text(row, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -96, 0, 18), Text = o.name })
    local val = text(row, { Position = UDim2.new(1, -84, 0, 6), Size = UDim2.fromOffset(72, 18),
        TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.accent })
    local trackF = mk("Frame", { Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 6),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    roundFull(trackF)
    local fill = mk("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.accent, BorderSizePixel = 0 }, trackF)
    roundFull(fill)
    local knob = mk("Frame", { Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 2 }, trackF)
    roundFull(knob)
    local lo, hi, step = o.min, o.max, o.step or 1
    local value = CFG[o.flag]
    local function fmt(v)
        if step >= 1 then return string.format("%d", math.floor(v + 0.5)) end
        if step >= 0.1 then return string.format("%.1f", v) end
        return string.format("%.2f", v)
    end
    local function render()
        local a = clamp((value - lo) / (hi - lo), 0, 1)
        fill.Size = UDim2.fromScale(a, 1)
        knob.Position = UDim2.fromScale(a, 0.5)
        val.Text = fmt(value) .. (o.suffix or "")
    end
    render()
    local ctl = {}
    ctl.set = function(v, quiet)
        v = clamp(v, lo, hi)
        v = lo + math.floor((v - lo) / step + 0.5) * step
        v = clamp(v, lo, hi)
        v = tonumber(string.format("%.4f", v))
        local changed = v ~= value
        value = v
        CFG[o.flag] = v
        render()
        if o.callback and not quiet and changed then safe("cb:" .. o.flag, o.callback, v) end
    end
    ctl.get = function() return value end
    local function fromX(x)
        local w = trackF.AbsoluteSize.X
        if w <= 0 then return end
        ctl.set(lo + (hi - lo) * clamp((x - trackF.AbsolutePosition.X) / w, 0, 1))
    end
    local hit = mk("TextButton", { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 26),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    Janitor.add(hit.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
            self.frame.ScrollingEnabled = false
            fromX(input.Position.X)
            startDrag(input, function(i) fromX(i.Position.X) end, function() self.frame.ScrollingEnabled = true end)
        end
    end))
    UI.controls[o.flag] = ctl
    return ctl
end
function Page:Dropdown(o)
    local H0, ITEM = 36, 30
    local row = self:_row(H0)
    text(row, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0.5, -12, 0, H0), Text = o.name })
    local cur = text(row, { Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, -32, 0, H0),
        TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.accent })
    local arrow = text(row, { Position = UDim2.new(1, -24, 0, 0), Size = UDim2.fromOffset(16, H0), Text = "v",
        TextSize = 12, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center })
    local list = mk("Frame", { Position = UDim2.fromOffset(0, H0), Size = UDim2.new(1, 0, 0, #o.options * ITEM + 6),
        BackgroundTransparency = 1 }, row)
    local value = CFG[o.flag]
    local buttons = {}
    local open = false
    local ctl = {}
    local function refresh()
        cur.Text = tostring(value)
        for opt, b in pairs(buttons) do
            b.TextColor3 = (opt == value) and C.accent or C.text
        end
    end
    local function setOpen(v)
        open = v
        row.Size = UDim2.new(1, 0, 0, v and (H0 + #o.options * ITEM + 6) or H0)
        arrow.Text = v and "^" or "v"
    end
    ctl.set = function(v, quiet)
        value = v
        CFG[o.flag] = v
        refresh()
        if o.callback and not quiet then safe("cb:" .. o.flag, o.callback, v) end
    end
    ctl.get = function() return value end
    for i, opt in ipairs(o.options) do
        local b = mk("TextButton", { Position = UDim2.new(0, 6, 0, (i - 1) * ITEM + 2), Size = UDim2.new(1, -12, 0, ITEM - 2),
            BackgroundColor3 = C.card2, BorderSizePixel = 0, Text = tostring(opt), Font = Enum.Font.Gotham,
            TextSize = 12, TextColor3 = C.text, AutoButtonColor = false }, list)
        round(b, 6)
        Janitor.add(b.Activated:Connect(function() ctl.set(opt); setOpen(false) end))
        buttons[opt] = b
    end
    refresh()
    local head = mk("TextButton", { Size = UDim2.new(1, 0, 0, H0), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    Janitor.add(head.Activated:Connect(function() setOpen(not open) end))
    UI.controls[o.flag] = ctl
    return ctl
end
function Page:Keybind(o)
    local row = self:_row(36)
    text(row, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -130, 1, 0), Text = o.name })
    local btn = mk("TextButton", { Position = UDim2.new(1, -118, 0.5, -13), Size = UDim2.fromOffset(106, 26),
        BackgroundColor3 = C.card2, BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12,
        TextColor3 = C.text, Text = "", AutoButtonColor = false }, row)
    round(btn, 6)
    local ctl = {}
    local function show()
        local v = CFG[o.flag]
        btn.Text = (v == nil or v == "None") and "Nenhuma" or tostring(v)
    end
    ctl.set = function(v, quiet)
        CFG[o.flag] = v
        show()
        if o.callback and not quiet then safe("cb:" .. o.flag, o.callback, v) end
    end
    ctl.get = function() return CFG[o.flag] end
    show()
    Janitor.add(btn.Activated:Connect(function()
        if UI.keyCapture then UI.keyCapture = nil; show(); return end
        btn.Text = "pressione..."
        UI.keyCapture = function(name)
            UI.keyCapture = nil
            ctl.set(name)
        end
    end))
    UI.controls[o.flag] = ctl
    return ctl
end
function Page:Button(o)
    local row = self:_row(34)
    row.BackgroundTransparency = 1
    local b = mk("TextButton", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Text = o.name,
        Font = Enum.Font.GothamBold, TextSize = 12, AutoButtonColor = false, BackgroundColor3 = C.accent,
        TextColor3 = Color3.fromRGB(10, 10, 10) }, row)
    round(b, 8)
    Janitor.add(b.Activated:Connect(function()
        tween(b, { BackgroundTransparency = 0.45 }, 0.06)
        task.delay(0.1, function() tween(b, { BackgroundTransparency = 0 }, 0.15) end)
        if o.callback then safe("btn:" .. o.name, o.callback) end
    end))
    return b
end

function UI.init()
    local parent = guiParent()
    local gui = mk("ScreenGui", { Name = "SousaAimbotUI", ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 9999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, parent)
    Janitor.add(gui)
    UI.gui = gui

    local overlayGui = mk("ScreenGui", { Name = "SousaAimbotOverlay", ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 9990, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, parent)
    Janitor.add(overlayGui)
    Overlay.build(overlayGui)

    Janitor.add(UserInputService.InputChanged:Connect(function(input)
        local d = activeDrag
        if not d then return end
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseMovement or (t == Enum.UserInputType.Touch and input == d.input) then
            pcall(d.update, input)
        end
    end))
    Janitor.add(UserInputService.InputBegan:Connect(function(input, gpe)
        local cap = UI.keyCapture
        if cap then
            local t = input.UserInputType
            if t == Enum.UserInputType.Keyboard then
                local kc = input.KeyCode
                if kc == Enum.KeyCode.Escape or kc == Enum.KeyCode.Backspace then cap("None") else cap(kc.Name) end
            elseif t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.MouseButton3 then
                cap(t.Name)
            end
            return
        end
        if gpe then return end
        if inputMatches(input, CFG.aimKey) then
            if CFG.aimMode == "Hold" then
                Aim.held = true
            else
                Aim.toggled = not Aim.toggled
            end
        end
    end))
    Janitor.add(UserInputService.InputEnded:Connect(function(input)
        if inputMatches(input, CFG.aimKey) and CFG.aimMode == "Hold" then
            Aim.held = false
        end
    end))

    local cam = Workspace.CurrentCamera
    local vp = (cam and cam.ViewportSize) or Vector2.new(800, 450)
    local W = math.max(260, math.min(vp.X - 24, 330))
    local H = math.max(240, math.min(vp.Y - 24, 420))
    local main = mk("Frame", { Name = "Main", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(W, H), BackgroundColor3 = C.bg, BorderSizePixel = 0, ClipsDescendants = true }, gui)
    round(main, 12)
    outline(main, C.stroke, 1)
    UI.main = main

    local top = mk("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.card, BorderSizePixel = 0 }, main)
    text(top, { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0, 160, 1, 0), Text = "SOUSA AIMBOT",
        Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = C.accent })
    text(top, { Position = UDim2.fromOffset(150, 2), Size = UDim2.new(0, 60, 1, 0), Text = "v" .. VERSION,
        TextColor3 = C.sub, TextSize = 11, Font = Enum.Font.Gotham })
    local close = mk("TextButton", { Size = UDim2.fromOffset(30, 26), Position = UDim2.new(1, -38, 0.5, -13),
        BackgroundColor3 = C.card2, BorderSizePixel = 0, Text = "-", TextColor3 = C.text, Font = Enum.Font.GothamBold,
        TextSize = 16, AutoButtonColor = false }, top)
    round(close, 6)
    Janitor.add(close.Activated:Connect(function() UI.setVisible(false) end))
    Janitor.add(top.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
            local s, p0 = input.Position, main.Position
            startDrag(input, function(i)
                local d = i.Position - s
                main.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y)
            end)
        end
    end))

    local page = setmetatable({ n = 0, frame = nil }, Page)
    page.frame = mk("ScrollingFrame", { Size = UDim2.new(1, 0, 1, -38), Position = UDim2.fromOffset(0, 38),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y }, main)
    padding(page.frame, 10, 10, 10, 12)
    vlist(page.frame, 6)

    page:Section("Geral")
    page:Toggle({ name = "Ativar aimbot", flag = "enabled" })
    page:Keybind({ name = "Tecla/botão de mira", flag = "aimKey" })
    page:Dropdown({ name = "Modo", flag = "aimMode", options = { "Hold", "Toggle" } })
    page:Dropdown({ name = "Parte do corpo", flag = "part", options = { "Head", "Neck", "Chest", "Root" } })
    page:Dropdown({ name = "Prioridade", flag = "priority", options = { "Crosshair", "Distance", "Health" } })
    page:Label("Hold = mira enquanto segura a tecla/botão. Toggle = aperta uma vez pra ligar, de novo pra desligar.")

    page:Section("FOV e mira")
    page:Slider({ name = "FOV", flag = "fov", min = 20, max = 800, step = 10, suffix = " px" })
    page:Toggle({ name = "Mostrar círculo de FOV", flag = "showFov" })
    page:Dropdown({ name = "Centro do FOV", flag = "centerMode", options = { "Screen", "Mouse" } })
    page:Slider({ name = "Suavização", flag = "smoothness", min = 0.02, max = 1, step = 0.02 })
    page:Slider({ name = "Predição de movimento", flag = "predict", min = 0, max = 0.4, step = 0.01, suffix = " s" })
    page:Toggle({ name = "Checar parede", flag = "wallCheck" })
    page:Slider({ name = "Distância máxima (0 = ilimitada)", flag = "maxDist", min = 0, max = 50000, step = 250, suffix = " studs" })

    page:Section("Filtros de alvo")
    page:Toggle({ name = "Ignorar aliados (mesmo time)", flag = "teamCheck" })
    page:Toggle({ name = "Ignorar ForceField", flag = "ignoreFF" })
    page:Toggle({ name = "Ignorar amigos do Roblox", flag = "ignoreFriends" })

    page:Section("Corpo e arma (visual)")
    page:Toggle({ name = "Girar corpo (yaw) pro alvo", flag = "lockBody" })
    page:Slider({ name = "Força do giro do corpo", flag = "bodyTorque", min = 5000, max = 80000, step = 1000 })
    page:Toggle({ name = "Alinhar arma (Tool.Grip)", flag = "alignWeapon" })
    page:Slider({ name = "Suavização da arma", flag = "weaponSmoothness", min = 0.02, max = 1, step = 0.02 })
    page:Label("Giro do corpo só mexe no eixo horizontal (yaw), não deita/levanta o personagem. Alinhar arma é melhor esforço: gira a tool inteira no pulso, não dobra o braço.")

    page:Section("Script")
    page:Button({ name = "Descarregar", callback = function() unload() end })

    local bubble = mk("TextButton", { Name = "Bubble", Size = UDim2.fromOffset(50, 50), Position = UDim2.new(0, 14, 0.42, 0),
        BackgroundColor3 = C.bg, Text = "A", Font = Enum.Font.GothamBold, TextSize = 20, AutoButtonColor = false,
        TextColor3 = C.accent, Visible = false }, gui)
    roundFull(bubble)
    outline(bubble, C.accent, 2)
    Janitor.add(bubble.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
            local s, p0 = input.Position, bubble.Position
            local moved = false
            startDrag(input, function(i)
                local d = i.Position - s
                if d.Magnitude > 6 then moved = true end
                if moved then bubble.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y) end
            end, function()
                if not moved then UI.setVisible(not UI.visible) end
            end)
        end
    end))
    UI.bubble = bubble

    UI.toasts = mk("Frame", { Name = "Toasts", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10),
        Size = UDim2.new(0, 240, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, gui)
    vlist(UI.toasts, 6)

    function UI.setVisible(v)
        UI.visible = v and true or false
        main.Visible = UI.visible
        bubble.Visible = not UI.visible
    end
end

-- ============================================================
-- Loops principais e Unload
-- ============================================================
local function startLoops()
    Janitor.add(RunService.RenderStepped:Connect(function(dt)
        safe("aim", Aim.step, dt)
        safe("body", Body.step)
        safe("weapon", Weapon.step, dt)
        safe("overlay", Overlay.update)
    end))
end

function unload()
    if Env.dead then return end
    Env.dead = true
    Aim.held = false
    Aim.toggled = false
    if Body.gyro then pcall(function() Body.gyro:Destroy() end); Body.gyro = nil end
    Janitor.clean()
    if type(genv.SousaAimbot) == "table" and genv.SousaAimbot.Unload == unload then genv.SousaAimbot = nil end
    warn("[Sousa Aimbot] descarregado.")
end

-- ============================================================
-- Inicialização
-- ============================================================
bootStatus("SOUSA AIMBOT v" .. VERSION .. " - criando interface...")
UI.init()
Env.notifyError = function(tag, e)
    UI.notify("Erro: " .. tag, string.sub(e, 1, 150), 6)
end
bootStatus("SOUSA AIMBOT v" .. VERSION .. " - conectando atualizações...")
startLoops()
genv.SousaAimbot = { Unload = unload, Config = CFG, Version = VERSION }
UI.notify("Sousa Aimbot v" .. VERSION, "Interface carregada.", 5)
bootStatus("SOUSA AIMBOT v" .. VERSION .. " - CARREGADO.")
task.delay(2, function() pcall(function() if Boot.gui then Boot.gui:Destroy() end end) end)

end

bootStatus("SOUSA AIMBOT - iniciando...")
warn("[Sousa Aimbot] início da execução")
local ok, err = xpcall(main, function(e)
    return tostring(e) .. "\n" .. tostring(debug.traceback())
end)
if not ok then fatal(err) end
