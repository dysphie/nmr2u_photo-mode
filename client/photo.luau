local STOPPED = 0.002
local TURN = 0.75
local HELP = {
    "F6   exit",
    "WASD   move",
    "SPACE / CTRL   up / down",
    "SHIFT / ALT   fast / slow",
    "ARROWS   settings",
    "R   reset",
    "P   pause",
    "H   hide this",
}
local LIST = {
    { "FOV", 5, 130, 40, 90 },
    { "Tilt", -180, 180, 40, 0 },
    { "Blur", 0, 100, 40, 0 },
    { "Focus", 0.2, 200, 1, 0 },
    { "Exposure", -5, 5, 1.5, 0 },
    { "Contrast", -100, 100, 40, 0 },
    { "Saturation", -100, 100, 40, 0 },
    { "Warmth", -100, 100, 40, 0 },
    { "Vignette", 0, 100, 40, 0 },
    { "Grain", 0, 100, 40, 0 },
}
local s

local function World()
    return FindActors("WorldSettings")[1]
end
local function Alone()
    local g = GetGameState()
    local l = g and g:Get("PlayerArray")
    return type(l) ~= "table" or #l < 2
end
local function Pause(on)
    s.scale = if on and Alone() then STOPPED else s.normal
    local w = World()
    if w then
        w:Set("TimeDilation", s.scale)
    end
end
local function Show(i)
    local o, v = LIST[i], s.set[i]
    local name, y, color = o[1], 0.62 + i * 0.03, if i == s.pick then "ff3b30" else "ffffff"
    local text = string.format("%d", math.round(v))
    if name == "Focus" then
        text = if v == 0 then "auto" else string.format("%.1f m", v)
    elseif name == "Exposure" then
        text = string.format("%.1f", v)
    end
    SetHudText("name" .. i, if s.help then name else nil, 0.84, y, 0.9, color)
    SetHudText("value" .. i, if s.help then text else nil, 0.92, y, 0.9, color)
end
local function Help(on)
    for i, t in HELP do
        SetHudText("help" .. i, if on then t else nil, 0.12, 0.7 + i * 0.026, 0.9, "ffffff")
    end
    s.help = on
    for i in LIST do
        Show(i)
    end
end

local function MapLook(name, none)
    local best, top = none, -math.huge
    for _, v in FindActors("PostProcessVolume") do
        if v:Get("bUnbound") and v:Get("bEnabled") and v:Get("Settings.bOverride_" .. name) and v:Get("Priority") > top then
            best, top = v:Get("Settings." .. name .. (if name:find("^Color") then ".W" else "")), v:Get("Priority")
        end
    end
    return best
end
local function Look(name, value, part)
    s.lens:Set("PostProcessSettings.bOverride_" .. name, value ~= nil)
    if value ~= nil then
        s.lens:Set("PostProcessSettings." .. name .. (part or ""), value)
    end
end
local function Grade(name, v, f)
    Look(name, if v ~= 0 then MapLook(name, 1) * f else nil, ".W")
end
local function Mix(name, v, none, most)
    local from = MapLook(name, none)
    Look(name, if v ~= 0 then from + (most - from) * v / 100 else nil)
end
local USE = {
    FOV = function(v)
        s.lens:Call("SetFieldOfView", v)
    end,
    Blur = function(v)
        Look("DepthOfFieldFstop", if v > 0 then 2 else nil)
        Look("DepthOfFieldSensorWidth", if v > 0 then 10 + 240 * (v / 100) ^ 1.3 else nil)
        Look("DepthOfFieldFocalDistance", if v > 0 then s.focus else nil)
    end,
    Exposure = function(v)
        Grade("ColorGain", v, 2 ^ v)
    end,
    Contrast = function(v)
        Grade("ColorContrast", v, 1 + v / 200)
    end,
    Saturation = function(v)
        Grade("ColorSaturation", v, 1 + v / 100)
    end,
    Warmth = function(v)
        Look("WhiteTemp", if v ~= 0 then MapLook("WhiteTemp", 6500) + v * 20 else nil)
    end,
    Vignette = function(v)
        Mix("VignetteIntensity", v, 0.4, 1)
    end,
    Grain = function(v)
        Mix("FilmGrainIntensity", v, 0, 2)
    end,
}
local function Change(i, v)
    s.set[i] = v
    local f = USE[LIST[i][1]]
    if f then
        f(v)
    end
    Show(i)
end

local function Middle()
    local f = Vector(s.pitch, s.yaw, 0):ToForward()
    local best = (Trace(s.at, s.at + f * 20000).at - s.at):Length()
    local function try(c)
        local d = c:GetOrigin() - s.at
        local far = d:Dot(f)
        local off = d - f * far
        if far > 30 and far < best and math.abs(off.z) < 95 and off.x * off.x + off.y * off.y < 1600 then
            best = far - 30
        end
    end
    for _, z in GetZombies() do
        try(z)
    end
    if s.parts then
        try(GetLocalPlayer())
    end
    return math.max(best, 20)
end

local function At(name)
    for i, o in LIST do
        if o[1] == name then
            return s.set[i]
        end
    end
end

local function GameHud(on)
    local p = GetLocalPlayer()
    local hud = p and p:GetController():Get("MyHUD")
    if hud then
        hud:Call("SetShowGameplayHUDWidgets", on)
    end
end

local function Body(on)
    if on == (s.parts ~= nil) then
        return
    end
    if not on then
        for _, t in s.parts do
            pcall(t[1].Call, t[1], t[2], t[3])
        end
        s.parts = nil
        return
    end
    s.parts = {}
    local p = GetLocalPlayer()
    local function each(a, held)
        local arms, body = {}, {}
        for _, c in a:GetComponents("PrimitiveComponent") do
            local kind = tostring(c:Get("FirstPersonPrimitiveType"))
            if string.find(kind, "WorldSpace") then
                table.insert(body, c)
            elseif string.find(kind, "FirstPerson") and c:Call("IsVisible") then
                table.insert(arms, c)
            end
        end
        for _, c in arms do
            if not c:Get("bOnlyOwnerSee") then
                c:Call("SetOnlyOwnerSee", true)
                table.insert(s.parts, { c, "SetOnlyOwnerSee", false })
            end
        end
        if #arms == 0 and held then
            return
        end
        for _, c in body do
            if not c:Call("IsVisible") then
                c:Call("SetVisibility", true)
                table.insert(s.parts, { c, "SetVisibility", false })
            end
        end
    end
    each(p, false)
    for _, a in p:Call("GetAttachedActors", true, true) or {} do
        each(a, true)
    end
end

local function Stop()
    if not s then
        return
    end
    Help(false)
    Pause(false)
    pcall(Body, false)
    local o = s
    s = nil
    pcall(GameHud, true)
    Share("player.replay", nil)
    local p = GetLocalPlayer()
    if p then
        pcall(function()
            p:SetView(nil, 0)
            p:SetFrozen(false)
            p:Call("EnableInput", p:GetController())
        end)
    end
    pcall(o.cam.Remove, o.cam)
end

local function Start()
    local p = GetLocalPlayer()
    if not p or not p:IsAlive() then
        return
    end
    if not p.host then
        p:Print("Only in your own game")
        return
    end
    local v = GetCameraView()
    local cam = v and SpawnActor("CameraActor", v.at, v.angles)
    if not cam then
        return
    end
    local lens, w = cam:GetComponent("CameraComponent"), World()
    lens:Set("bConstrainAspectRatio", false)
    s = {
        cam = cam,
        lens = lens,
        at = v.at,
        eyes = v.at,
        pitch = v.angles.x,
        yaw = v.angles.y,
        set = {},
        pick = 1,
        focus = 1000,
        aim = 1000,
        look = 0,
        held = 0,
        speed = Vector(),
        normal = w and w:Get("TimeDilation") or 1,
        help = true,
    }
    for i, o in LIST do
        s.set[i] = o[5]
    end
    s.fov = v.fov
    s.set[1] = v.fov
    lens:Call("SetFieldOfView", v.fov)
    Look("MotionBlurAmount", 0)
    s.scale = s.normal
    p:SetFrozen(true)
    p:Call("DisableInput", p:GetController())
    p:SetView(cam, 0)
    Share("player.replay", "photo")
    GameHud(false)
    Help(true)
    Pause(GetSetting("PauseGame") ~= 0)
end

local function Toggle()
    if s then
        Stop()
    else
        Start()
    end
end
AddCommand("photomode", Toggle, "Photo mode")
BindKey("F6", function(down)
    if down then
        Toggle()
    end
end)
BindKey("P", function(down)
    if down and s then
        Pause(s.scale ~= STOPPED)
    end
end)
BindKey("H", function(down)
    if down and s then
        Help(not s.help)
    end
end)
BindKey("R", function(down)
    if down and s then
        Change(s.pick, if s.pick == 1 then s.fov else LIST[s.pick][5])
    end
end)
for key, way in { Up = -1, Down = 1 } do
    BindKey(key, function(down)
        if down and s then
            local was = s.pick
            s.pick = (was - 1 + way) % #LIST + 1
            Show(was)
            Show(s.pick)
        end
    end)
end

local function Axis(plus, minus)
    return (if IsKeyDown(plus) then 1 else 0) - (if IsKeyDown(minus) then 1 else 0)
end
On("frame", function(e)
    local p = GetLocalPlayer()
    if not s or not p then
        return
    end
    local dt = math.min(e.dt / s.scale, 0.1)
    local m = p:GetController():Call("GetInputMouseDelta")
    local turn = TURN * (GetSetting("MouseSpeed") or 1) * math.min(s.set[1] / 90, 1)
    s.yaw += m.DeltaX * turn
    s.pitch = math.clamp(s.pitch + m.DeltaY * turn, -89, 89)
    local way = Axis("Right", "Left")
    s.held = if way == 0 then 0 else s.held + dt
    if way ~= 0 then
        local o, v = LIST[s.pick], s.set[s.pick]
        local step = way * dt * math.min(0.25 + s.held, 1.5)
        if o[1] == "Focus" then
            v = (if v == 0 then s.focus / 100 else v) * math.exp(step)
        else
            v += step * o[4]
        end
        Change(s.pick, math.clamp(v, o[2], o[3]))
    end
    if At("Blur") > 0 then
        local v = At("Focus")
        if v == 0 then
            s.look -= dt
            if s.look <= 0 then
                s.look = 0.15
                s.aim = Middle()
            end
            s.focus += (s.aim - s.focus) * (1 - math.exp(-10 * dt))
        else
            s.focus = v * 100
        end
        s.lens:Set("PostProcessSettings.DepthOfFieldFocalDistance", s.focus)
    end
    local f = Vector(s.pitch, s.yaw, 0):ToForward()
    local y = math.rad(s.yaw)
    local go = f * Axis("W", "S")
        + Vector(-math.sin(y), math.cos(y), 0) * Axis("D", "A")
        + Vector(0, 0, Axis("SpaceBar", "LeftControl"))
    local fast = if IsKeyDown("LeftShift") then 4 elseif IsKeyDown("LeftAlt") then 0.2 else 1
    s.speed += (go * (GetSetting("CameraSpeed") or 400) * fast - s.speed) * (1 - math.exp(-9 * dt))
    s.at += s.speed * dt
    Body((s.at - s.eyes):Length() > 40)
    s.cam:SetOrigin(s.at)
    s.cam:SetAngles(s.pitch, s.yaw, At("Tilt"))
end)
Every(0.5, function()
    if s then
        local p = GetLocalPlayer()
        if not p or not p:IsAlive() or not s.cam:IsValid() then
            Stop()
        elseif s.scale == STOPPED and not Alone() then
            Pause(false)
        end
    end
end)

local w = World()
if w and w:Get("TimeDilation") < 0.01 then
    w:Set("TimeDilation", 1)
    local p = GetLocalPlayer()
    if p then
        p:SetView(nil, 0)
        p:SetFrozen(false)
        p:Call("EnableInput", p:GetController())
        GameHud(true)
    end
end
