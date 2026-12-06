-- ThreatTint: farba health baru na default Blizzard nameplatoch podla threatu
-- + percenta threatu na nameplate tvojho targetu.  /tt = nastavenia

local ADDON = ...
local f = CreateFrame("Frame")

local DEFAULTS = {
  aggro   = { 1.00, 0.00, 0.00 },  -- mam threat (cervena)
  losing  = { 1.00, 0.85, 0.00 },  -- stracam threat (zlta)
  none    = { 1.00, 0.50, 0.00 },  -- nemam threat (oranzova)
  percent = true,                  -- percenta na targete
}

local db
local testMode = false
local lastPath = "-"
local overridden = setmetatable({}, { __mode = "k" }) -- healthBar -> true, ked sme farbu zmenili my
local texts      = setmetatable({}, { __mode = "k" }) -- UnitFrame -> FontString s percentami

local issecret = issecretvalue or function() return false end
local function Print(msg) print("|cffff8800ThreatTint|r: " .. msg) end

local function SafeBool(fn, ...)
  if not fn then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or issecret(v) then return nil end
  return v
end

local function GetHealthBar(uf)
  if not uf then return nil end
  return uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar) or uf.HealthBar
end

local function IsGrouped() return (IsInGroup and IsInGroup()) or false end

-- ---------- farebna krivka pre skryte (secret) hodnoty ----------
local curve -- nil = este nepostavena, false = API nie je
local function GetCurve()
  if curve ~= nil then return curve or nil end
  curve = false
  if C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor then
    local ok, c = pcall(function()
      local c = C_CurveUtil.CreateColorCurve()
      if c.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then c:SetType(Enum.LuaCurveType.Step) end
      local N, L, A = db.none, db.losing, db.aggro
      c:AddPoint(0, CreateColor(N[1], N[2], N[3]))
      c:AddPoint(1, CreateColor(N[1], N[2], N[3]))
      c:AddPoint(2, CreateColor(L[1], L[2], L[3]))
      c:AddPoint(3, CreateColor(A[1], A[2], A[3]))
      return c
    end)
    if ok then curve = c end
  end
  return curve or nil
end

-- ---------- vypocet farby: r,g,b alebo nil = nechaj Blizzard farbu ----------
local function ComputeColor(unit)
  if testMode then lastPath = "test"; return unpack(db.none) end
  if not SafeBool(UnitCanAttack, "player", unit) then return nil end
  if SafeBool(UnitIsPlayer, unit) then return nil end
  if SafeBool(UnitIsTapDenied, unit) then return nil end -- seda: mob tagnuty niekym inym
  if not SafeBool(UnitAffectingCombat, unit) then return nil end
  if not SafeBool(UnitAffectingCombat, "player") then return nil end

  local ok, status = pcall(UnitThreatSituation, "player", unit)
  if not ok then lastPath = "error"; return nil end

  if not issecret(status) then
    lastPath = "readable"
    if status == 3 then return unpack(db.aggro) end
    if status == 2 then return unpack(db.losing) end
    if status == nil and not IsGrouped() then return nil end -- solo: cudzi mob v boji
    return unpack(db.none)
  end

  local c = GetCurve()
  if c then
    local okc, r, g, b = pcall(function() return c:Evaluate(status):GetRGB() end)
    if okc then lastPath = "curve"; return r, g, b end
  end

  local fromBool = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
  if fromBool then
    local okb, r, g, b = pcall(function()
      local isTanking = UnitDetailedThreatSituation("player", unit)
      local A, N = db.aggro, db.none
      return fromBool(isTanking, A[1], N[1]), fromBool(isTanking, A[2], N[2]), fromBool(isTanking, A[3], N[3])
    end)
    if okb then lastPath = "bool"; return r, g, b end
  end

  lastPath = "unsupported"
  return nil
end

-- ---------- percenta na targete ----------
local function GetText(uf, bar)
  local fs = texts[uf]
  if not fs then
    fs = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", bar, "RIGHT", 4, 0)
    fs:SetShadowOffset(1, -1)
    texts[uf] = fs
  end
  return fs
end

local function UpdatePercent(uf, bar, unit)
  local fs = texts[uf]
  local show = db.percent and (testMode or (SafeBool(UnitIsUnit, unit, "target") and SafeBool(UnitCanAttack, "player", unit)))
  if not show then if fs then fs:Hide() end return end
  fs = GetText(uf, bar)
  if testMode then fs:SetText("100%"); fs:Show(); return end
  local ok, _, _, scaled = pcall(UnitDetailedThreatSituation, "player", unit)
  if not ok or (not issecret(scaled) and scaled == nil) then fs:Hide(); return end
  if pcall(fs.SetFormattedText, fs, "%.0f%%", scaled) then fs:Show() else fs:Hide() end
end

-- ---------- aplikovanie na nameplate ----------
local function UpdateFrame(uf)
  if not uf then return end
  local unit = uf.unit or uf.displayedUnit
  if type(unit) ~= "string" or not unit:find("^nameplate") then return end
  local bar = GetHealthBar(uf)
  if not bar then return end

  local r, g, b = ComputeColor(unit)
  if r ~= nil then
    if pcall(bar.SetStatusBarColor, bar, r, g, b) then overridden[bar] = true end
  elseif overridden[bar] then
    pcall(bar.SetStatusBarColor, bar, bar.r or 1, bar.g or 0, bar.b or 0) -- Blizzard cache farby
    overridden[bar] = nil
  end
  UpdatePercent(uf, bar, unit)
end

local function UpdateUnit(unit)
  local plate = C_NamePlate.GetNamePlateForUnit(unit, issecure and issecure())
  if plate then UpdateFrame(plate.UnitFrame) end
end

local function UpdateAll()
  for _, plate in ipairs(C_NamePlate.GetNamePlates(issecure and issecure()) or {}) do UpdateFrame(plate.UnitFrame) end
end

if CompactUnitFrame_UpdateHealthColor then
  hooksecurefunc("CompactUnitFrame_UpdateHealthColor", function(frame)
    if frame and type(frame.unit) == "string" and frame.unit:find("^nameplate") then UpdateFrame(frame) end
  end)
end

local elapsed = 0
local function OnUpdate(_, dt)
  elapsed = elapsed + dt
  if elapsed >= 0.2 then elapsed = 0; UpdateAll() end
end

-- ---------- nastavenia ----------
local category

local function OpenPicker(key, swatch)
  local old = { unpack(db[key]) }
  local function apply(r, g, b)
    db[key] = { r, g, b }
    swatch.tex:SetColorTexture(r, g, b)
    curve = nil
    UpdateAll()
  end
  if ColorPickerFrame.SetupColorPickerAndShow then
    ColorPickerFrame:SetupColorPickerAndShow({
      r = old[1], g = old[2], b = old[3], hasOpacity = false,
      swatchFunc = function() apply(ColorPickerFrame:GetColorRGB()) end,
      cancelFunc = function() apply(old[1], old[2], old[3]) end,
    })
  else
    ColorPickerFrame.hasOpacity = false
    ColorPickerFrame.func = function() apply(ColorPickerFrame:GetColorRGB()) end
    ColorPickerFrame.cancelFunc = function() apply(old[1], old[2], old[3]) end
    ColorPickerFrame:SetColorRGB(old[1], old[2], old[3])
    ColorPickerFrame:Hide(); ColorPickerFrame:Show()
  end
end

local function BuildOptions()
  local panel = CreateFrame("Frame")
  panel.name = "ThreatTint"

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("ThreatTint")

  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText("Farba health baru nepriatelov v boji podla tvojho threatu. Klikni na stvorcek a vyber farbu.")

  local rows = {
    { "aggro",  "Mam threat" },
    { "losing", "Stracam threat" },
    { "none",   "Nemam threat" },
  }
  local y = -60
  for _, row in ipairs(rows) do
    local key, label = row[1], row[2]
    local b = CreateFrame("Button", nil, panel, "BackdropTemplate")
    b:SetSize(24, 24)
    b:SetPoint("TOPLEFT", 20, y)
    b:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    b:SetBackdropBorderColor(1, 1, 1, 0.8)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 1, -1); b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tex:SetColorTexture(unpack(db[key]))
    b:SetScript("OnClick", function(self) OpenPicker(key, self) end)
    local t = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    t:SetPoint("LEFT", b, "RIGHT", 10, 0)
    t:SetText(label)
    y = y - 36
  end

  local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", 16, y - 6)
  cb:SetChecked(db.percent)
  local cbt = cb.Text or cb.text or panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  if not cb.Text and not cb.text then cbt:SetPoint("LEFT", cb, "RIGHT", 4, 0) end
  cbt:SetText("Ukazovat percenta threatu na mojom targete")
  cb:SetScript("OnClick", function(self) db.percent = self:GetChecked() and true or false; UpdateAll() end)

  local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  reset:SetSize(140, 22)
  reset:SetPoint("TOPLEFT", 20, y - 50)
  reset:SetText("Povodne farby")
  reset:SetScript("OnClick", function()
    for _, k in ipairs({ "aggro", "losing", "none" }) do db[k] = { unpack(DEFAULTS[k]) } end
    curve = nil
    Print("farby vratene na povodne - zavri a otvor nastavenia")
    UpdateAll()
  end)

  if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "ThreatTint")
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
    category = panel
  end
end

local function OpenOptions()
  if Settings and Settings.OpenToCategory and category and category.GetID then
    Settings.OpenToCategory(category:GetID())
  elseif InterfaceOptionsFrame_OpenToCategory and category then
    InterfaceOptionsFrame_OpenToCategory(category); InterfaceOptionsFrame_OpenToCategory(category)
  end
end

-- ---------- eventy ----------
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    ThreatTintDB = ThreatTintDB or {}
    for k, v in pairs(DEFAULTS) do
      if ThreatTintDB[k] == nil then ThreatTintDB[k] = type(v) == "table" and { unpack(v) } or v end
    end
    db = ThreatTintDB
    BuildOptions()
    f:UnregisterEvent("ADDON_LOADED")
  elseif not db then
    return
  elseif event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_FLAGS" then
    if type(arg1) == "string" and arg1:find("^nameplate") then UpdateUnit(arg1) end
  elseif event == "PLAYER_REGEN_DISABLED" then
    f:SetScript("OnUpdate", OnUpdate); UpdateAll()
  elseif event == "PLAYER_REGEN_ENABLED" then
    f:SetScript("OnUpdate", nil); UpdateAll()
  else
    UpdateAll()
  end
end)

for _, e in ipairs({
  "ADDON_LOADED", "NAME_PLATE_UNIT_ADDED", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
  "UNIT_FLAGS", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED",
}) do f:RegisterEvent(e) end

-- ---------- prikazy ----------
SLASH_THREATTINT1 = "/tt"
SLASH_THREATTINT2 = "/threattint"
SlashCmdList.THREATTINT = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "test" then
    testMode = not testMode; UpdateAll()
    Print("test " .. (testMode and "ZAP - nepriatelske nameplaty maju farbu 'Nemam threat' a text 100%" or "VYP"))
  elseif msg == "debug" then
    local unit
    for _, p in ipairs(C_NamePlate.GetNamePlates() or {}) do
      local u = p.UnitFrame and p.UnitFrame.unit
      if u and SafeBool(UnitIsUnit, u, "target") then unit = u end
    end
    if not unit then Print("targetni moba v boji (s viditelnym nameplatom)"); return end
    ComputeColor(unit)
    local _, s = pcall(UnitThreatSituation, "player", unit)
    Print(("cesta=%s, threat hodnota je %s"):format(lastPath, issecret(s) and "SKRYTA" or tostring(s)))
  else
    OpenOptions()
  end
end
