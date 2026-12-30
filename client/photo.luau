local STOPPED = 0
local TURN = 0.75
local RED, DARK, WHITE = "d01c10", "040607", "ffffff"
local CHAR = 11.2
local PANEL, ROW, EDGE = 520, 42, 50
local TRACK, LONG = 196, 212
local ART = "/Game/UI/Shared/Materials/"
local HANDLE = ART .. "Menu/MI_UI_Slider_Handle"
local EMPTY, FULL = ART .. "Menu/MI_UI_Checkbox_Empty", ART .. "Menu/MI_UI_Checkbox_Fill"
local GLOW = ART .. "Common/MI_UI_HeaderTab_BottomLayer"
local STAIN = ART .. "ZombieHover/MI_UI_Background_ZombieHover"
local LABEL = "/Game/UI/Bootflow/Textures/M_UI_ActionPrompt_Inst"
local LINE = "/Game/UI/Game/ToastNotifications/Materials/MI_UI_DividerLine"
local TABS = { "Camera", "Focus", "Light", "Effects", "Scene" }
local KEYS = {
    { "RMB", "Look" },
    { "WASD", "Move" },
    { "LMB", "Focus" },
    { "WHEEL", "Zoom" },
    { "R", "Reset" },
    { "H", "Hide" },
    { "F6", "Exit" },
}
local function Whole(v)
    return string.format("%d", math.round(v))
end
local function Signed(v)
    return if math.abs(v) < 0.05 then "0.0" else string.format("%+.1f", v)
end
local LIST = {
    { tab = "Camera", name = "Focal length", low = 10, high = 150, start = 18, text = function(v)
        return Whole(v) .. " mm"
    end },
    { tab = "Camera", name = "Tilt", low = -90, high = 90, start = 0, middle = true, text = Whole },
    { tab = "Focus", name = "Aperture", low = 0, high = 100, start = 0, text = function(v)
        return if v < 1 then "off" else string.format("f/%.1f", 22 * (1.4 / 22) ^ (v / 100))
    end },
    { tab = "Focus", name = "Distance", low = 0, high = 50, start = 0, curve = 3, text = function(v)
        return if v < 0.2 then "auto" else string.format(if v < 10 then "%.2f m" else "%.1f m", v)
    end },
    { tab = "Light", name = "Exposure", low = -4, high = 4, start = 0, middle = true, text = Signed },
    { tab = "Light", name = "Contrast", low = -100, high = 100, start = 0, middle = true, text = Whole },
    { tab = "Light", name = "Saturation", low = -100, high = 100, start = 0, middle = true, text = Whole },
    { tab = "Light", name = "Warmth", low = -100, high = 100, start = 0, middle = true, text = Whole },
    { tab = "Effects", name = "Vignette", low = 0, high = 100, start = 0, text = Whole },
    { tab = "Effects", name = "Grain", low = 0, high = 100, start = 0, text = Whole },
    { tab = "Scene", name = "Paused", switch = true, start = true },
    { tab = "Scene", name = "Player", switch = true, start = true },
    { tab = "Scene", name = "Zombies", switch = true, start = true },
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
local function Attached(a)
    local r = a:Call("GetAttachedActors", true, true) or {}
    table.insert(r, a)
    return r
end
local function Visible(name, on)
    for _, a in s.gone[name] or {} do
        pcall(a.SetVisible, a, true)
    end
    s.gone[name] = nil
    if on then
        return
    end
    local gone = {}
    for _, c in if name == "Player" then { GetLocalPlayer() } else GetZombies() do
        for _, a in Attached(c) do
            if not a:Get("bHidden") then
                a:SetVisible(false)
                table.insert(gone, a)
            end
        end
    end
    s.gone[name] = gone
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
local function Fov(mm)
    return math.deg(2 * math.atan(18 / mm))
end
local USE = {
    ["Focal length"] = function(v)
        s.lens:Call("SetFieldOfView", Fov(v))
    end,
    Aperture = function(v)
        local on = v >= 1
        Look("DepthOfFieldFstop", if on then 2 else nil)
        Look("DepthOfFieldSensorWidth", if on then 10 + 240 * (v / 100) ^ 1.3 else nil)
        Look("DepthOfFieldFocalDistance", if on then s.focus else nil)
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
    Paused = function(v)
        Pause(v)
        s.set.Paused = s.scale == STOPPED
    end,
    Player = function(v)
        Visible("Player", v)
    end,
    Zombies = function(v)
        Visible("Zombies", v)
    end,
}
local function Change(o, v)
    if not o.switch then
        v = math.clamp(v, o.low, o.high)
    end
    s.set[o.name] = v
    if USE[o.name] then
        USE[o.name](v)
    end
end
local function Find(name)
    for _, o in LIST do
        if o.name == name then
            return o
        end
    end
end

local function Reach(way)
    local best = (Trace(s.at, s.at + way * 20000).at - s.at):Length()
    local function try(c)
        local d = c:GetOrigin() - s.at
        local far = d:Dot(way)
        local off = d - way * far
        if far > 30 and far < best and math.abs(off.z) < 95 and off.x * off.x + off.y * off.y < 1600 then
            best = far - 30
        end
    end
    if s.set.Zombies then
        for _, z in GetZombies() do
            try(z)
        end
    end
    if s.parts and s.set.Player then
        try(GetLocalPlayer())
    end
    return math.max(best, 20)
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

local shown, new, fresh = {}, {}, false
local function Put(name, text, x, y, size, color)
    local key = string.format("%s|%.4f|%.4f|%.2f|%s", text, x, y, size, color)
    if shown[name] ~= key then
        fresh = fresh or not shown[name]
        SetHudText(name, text, x, y, size, color)
    end
    new[name] = key
end
local function Box(name, x, y, w, h, color, opacity, art)
    Put(name, string.format("\1%.1f %.1f %.2f %s", w, h, opacity or 1, art or ""), (x + w / 2) / s.wide, (y + h / 2) / 1080, 1, color)
end
local function Text(name, text, x, y, size, color, side)
    local w = #text * CHAR * size
    Put(name, text, (x + w * (side or 0.5)) / s.wide, y / 1080, size, color)
end
local function Sweep()
    for name in shown do
        if not new[name] then
            RemoveHud(name)
        end
    end
    shown, new, fresh = new, {}, false
end
local function Over(x, y, w, h)
    return s.x >= x and s.x < x + w and s.y >= y and s.y < y + h
end

local function DrawRow(o, x, y)
    local v, hot, mid = s.set[o.name], s.hot == o, y + ROW / 2
    local top = if s.grab then "g" else ""
    if s.grab then
        Box("g0back", x, y, PANEL, ROW, DARK, 0.8)
    end
    Box(top .. "1" .. o.name, x + 6, y + 2, PANEL - 12, ROW - 4, WHITE, if hot and not s.grab then 0.55 else 0, STAIN)
    Text(top .. "4" .. o.name, o.name, x + 20, mid, 0.95, WHITE)
    if o.switch then
        Box(top .. "2" .. o.name .. tostring(v), x + PANEL - 48, mid - 14, 28, 28, RED, 1, if v then FULL else EMPTY)
        return
    end
    local part = ((v - o.low) / (o.high - o.low)) ^ (1 / (o.curve or 1))
    Box(top .. "2" .. o.name, x + TRACK, mid - 1, LONG, 2, WHITE, 0.4)
    if o.middle then
        Box(top .. "2m" .. o.name, x + TRACK + LONG / 2 - 1, mid - 5, 2, 10, WHITE, 0.4)
    end
    Box(top .. "3" .. o.name, x + TRACK + part * LONG - 13, mid - 13, 26, 26, RED, 1, HANDLE)
    Text(top .. "5" .. o.name, o.text(v), x + PANEL - 20, mid, 0.95, WHITE, -0.5)
end
local function DrawKeys()
    local size, x = 0.85, s.wide - EDGE
    for i = #KEYS, 1, -1 do
        local key, what = KEYS[i][1], KEYS[i][2]:upper()
        local a, b = #key * CHAR * size + 18, #what * CHAR * size
        x -= a + b + 9
        Box("1key" .. i, x, 1010, a, 28, WHITE, 1, LABEL)
        Text("4key" .. i, key, x + 9, 1024, size, "000000")
        Text("4what" .. i, what, x + a + 9, 1024, size, WHITE)
        x -= 24
    end
    Box("0keys", 0, 988, s.wide, 92, DARK, 0.7)
    Box("0line", 0, 986, s.wide, 4, WHITE, 0.6, LINE)
end
local function DrawPointer()
    if fresh then
        s.flip = if s.flip == "y" then "z" else "y"
    end
    for i = 1, 9 do
        Box(s.flip .. "a" .. i, s.x + 2, s.y + i * 2 + 1, i * 1.5 + 2, 3, "000000", 0.8)
    end
    for i = 1, 9 do
        Box(s.flip .. "b" .. i, s.x, s.y + i * 2 - 2, i * 1.5, 2, WHITE)
    end
end
local function DrawMark(dt)
    if not s.mark then
        return
    end
    s.mark.left -= dt
    if s.mark.left <= 0 then
        s.mark = nil
        return
    end
    local r = 40
    for i, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
        local x, y = s.mark.x + c[1] * r, s.mark.y + c[2] * r
        Box("6h" .. i, if c[1] < 0 then x else x - 18, y - 1, 18, 2, WHITE)
        Box("6v" .. i, x - 1, if c[2] < 0 then y else y - 18, 2, 18, WHITE)
    end
end
local function DrawThirds()
    for i = 1, 2 do
        Box("1across" .. i, 0, 360 * i, s.wide, 1, WHITE, 0.3)
        Box("1down" .. i, s.wide * i / 3, 0, 1, 1080, WHITE, 0.3)
    end
end

local function Panel(press, held)
    local x, rows = s.wide - EDGE - PANEL, {}
    for _, o in LIST do
        if o.tab == s.tab then
            table.insert(rows, o)
        end
    end
    local top = 958 - #rows * ROW
    if not held then
        s.grab = nil
    end
    s.hot = s.grab
    for i, o in rows do
        local y = top + (i - 1) * ROW
        if not s.grab and Over(x, y, PANEL, ROW) then
            s.hot = o
            if press then
                if o.switch then
                    Change(o, not s.set[o.name])
                elseif s.x >= x + TRACK - 16 then
                    s.grab = o
                end
            end
        end
        if not s.grab or s.grab == o then
            DrawRow(o, x, y)
        end
    end
    if s.grab then
        local o = s.grab
        local v = o.low + (o.high - o.low) * math.clamp((s.x - x - TRACK) / LONG, 0, 1) ^ (o.curve or 1)
        Change(o, if o.middle and math.abs(v) < (o.high - o.low) * 0.01 then 0 else v)
        return true
    end
    Box("0back", x, top - 56, PANEL, #rows * ROW + 66, DARK, 0.8)
    Box("0under", x, top - 11, PANEL, 4, RED, 0.9, LINE)
    local tx = x + 20
    local gap = (PANEL - 40 - 28 * CHAR) / 4
    for _, t in TABS do
        local w = #t * CHAR
        local over = Over(tx - gap / 2, top - 56, w + gap, 46)
        if over and press then
            s.tab = t
        end
        Box("1tab" .. t, tx - gap / 2, top - 56, w + gap, 34, WHITE, if t == s.tab then 1 else 0, GLOW)
        Text("4tab" .. t, t:upper(), tx, top - 33, 1, if t == s.tab or over then WHITE else RED)
        tx += w + gap
    end
    DrawKeys()
    return s.hot ~= nil or Over(x, top - 56, PANEL, 1080) or s.y > 986
end

local function Stop()
    if not s then
        return
    end
    Sweep()
    pcall(Visible, "Player", true)
    pcall(Visible, "Zombies", true)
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
    local lens, w, screen = cam:GetComponent("CameraComponent"), World(), GetScreenSize()
    lens:Set("bConstrainAspectRatio", false)
    s = {
        cam = cam,
        lens = lens,
        at = v.at,
        eyes = v.at,
        pitch = v.angles.x,
        yaw = v.angles.y,
        speed = Vector(),
        normal = w and w:Get("TimeDilation") or 1,
        wide = if screen.y > 0 then 1080 * screen.x / screen.y else 1920,
        y = 540,
        set = {},
        gone = {},
        tab = TABS[1],
        flip = "y",
        ui = true,
        focus = 1000,
        aim = 1000,
        wait = 0,
        last = GetTime(),
        mm = 18 / math.tan(math.rad(v.fov) / 2),
    }
    s.x = s.wide / 2
    s.scale = s.normal
    for _, o in LIST do
        s.set[o.name] = o.start
    end
    p:SetFrozen(true)
    p:Call("DisableInput", p:GetController())
    p:SetView(cam, 0)
    Share("player.replay", "photo")
    GameHud(false)
    Look("MotionBlurAmount", 0)
    Change(Find("Focal length"), s.mm)
    Change(Find("Paused"), GetSetting("PauseGame") ~= 0)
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
BindKey("H", function(down)
    if down and s then
        s.ui = not s.ui
    end
end)
BindKey("R", function(down)
    if down and s then
        for _, o in LIST do
            if not o.switch then
                Change(o, if o.name == "Focal length" then s.mm else o.start)
            end
        end
    end
end)

local function Axis(plus, minus)
    return (if IsKeyDown(plus) then 1 else 0) - (if IsKeyDown(minus) then 1 else 0)
end
local function Wheel(pc)
    return (if pc:Call("WasInputKeyJustPressed", { KeyName = "MouseScrollUp" }) then 1 else 0)
        - (if pc:Call("WasInputKeyJustPressed", { KeyName = "MouseScrollDown" }) then 1 else 0)
end
local function Focus()
    local ray = ScreenToWorld(s.x / s.wide, s.y / 1080)
    if not ray then
        return
    end
    local far = Reach(ray.forward) * ray.forward:Dot(Vector(s.pitch, s.yaw, 0):ToForward())
    Change(Find("Distance"), far / 100)
    s.focus = far
    if s.set.Aperture < 1 then
        Change(Find("Aperture"), 50)
    end
    s.mark = { x = s.x, y = s.y, left = 0.9 }
end
On("frame", function()
    local p = GetLocalPlayer()
    local pc = s and p and p:GetController()
    if not pc then
        return
    end
    local now = GetTime()
    local dt = math.clamp(now - s.last, 0, 0.1)
    s.last = now
    local m = pc:Call("GetInputMouseDelta")
    local mouse = GetSetting("MouseSpeed") or 1
    local looking = IsKeyDown("RightMouseButton")
    local held = IsKeyDown("LeftMouseButton")
    local press = held and not s.held
    s.held = held
    if looking or not s.ui then
        local turn = TURN * mouse * math.min(18 / s.set["Focal length"], 1)
        s.yaw += m.DeltaX * turn
        s.pitch = math.clamp(s.pitch + m.DeltaY * turn, -89, 89)
    else
        s.x = math.clamp(s.x + m.DeltaX / 0.07 * mouse, 0, s.wide - 4)
        s.y = math.clamp(s.y - m.DeltaY / 0.07 * mouse, 0, 1076)
    end
    local wheel = Wheel(pc)
    if wheel ~= 0 then
        Change(Find("Focal length"), s.set["Focal length"] * 1.08 ^ wheel)
    end
    if s.ui then
        if looking then
            DrawThirds()
        else
            local busy = Panel(press, held)
            if press and not busy then
                Focus()
            end
            local nudge = Axis("Right", "Left")
            if nudge ~= 0 and s.hot and not s.hot.switch then
                Change(s.hot, s.set[s.hot.name] + nudge * dt * (s.hot.high - s.hot.low) * 0.1)
            end
            DrawMark(dt)
            if not s.grab then
                DrawPointer()
            end
        end
    end
    Sweep()
    if s.set.Aperture >= 1 then
        if s.set.Distance < 0.2 then
            s.wait -= dt
            if s.wait <= 0 then
                s.wait = 0.15
                s.aim = Reach(Vector(s.pitch, s.yaw, 0):ToForward())
            end
            s.focus += (s.aim - s.focus) * (1 - math.exp(-10 * dt))
        else
            s.focus = s.set.Distance * 100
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
    s.cam:SetAngles(s.pitch, s.yaw, s.set.Tilt)
end)
Every(0.5, function()
    if s then
        local p = GetLocalPlayer()
        if not p or not p:IsAlive() or not s.cam:IsValid() then
            Stop()
        elseif s.scale == STOPPED and not Alone() then
            Change(Find("Paused"), false)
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
