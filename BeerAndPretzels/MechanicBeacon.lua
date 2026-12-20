--[[
    Beer And Pretzels (folder name: BeerAndPretzels; SavedVariables name: MechanicBeaconDB)
    Encounter alerts, boss cast bar, raid mechanic notes, disabled route planner,
    loot history and roll sessions. All output is local; nothing is sent to chat.
]]

if type(MechanicBeaconDB) ~= "table" then MechanicBeaconDB = {} end
local addonData = {}
local applyUITheme
-- Publish the compartment callback before building the settings UI so the
-- Blizzard menu can always resolve the TOC metadata name.
function BeerAndPretzels_AddonCompartmentClick(addonName, buttonName)
    if addonData.openSettingsTab then addonData.openSettingsTab("alerts") end
end
addonData.uiPalettes = {
    tavern = { label = "Tavern Amber", root = {0.025, 0.015, 0.008}, rootBorder = {0.92, 0.55, 0.16}, panel = {0.10, 0.052, 0.018}, border = {0.75, 0.42, 0.10}, accent = {1, 0.79, 0.36}, text = {1, 0.93, 0.80}, button = {0.24, 0.105, 0.025}, pressed = {0.48, 0.22, 0.025} },
    stout = { label = "Midnight Stout", root = {0.018, 0.022, 0.032}, rootBorder = {0.48, 0.57, 0.68}, panel = {0.035, 0.045, 0.062}, border = {0.31, 0.39, 0.50}, accent = {0.74, 0.86, 1}, text = {0.83, 0.87, 0.92}, button = {0.055, 0.072, 0.10}, pressed = {0.12, 0.17, 0.23} },
    copper = { label = "Copper Kettle", root = {0.075, 0.027, 0.018}, rootBorder = {0.91, 0.40, 0.20}, panel = {0.12, 0.044, 0.025}, border = {0.68, 0.26, 0.12}, accent = {1, 0.60, 0.37}, text = {0.98, 0.83, 0.72}, button = {0.20, 0.065, 0.033}, pressed = {0.39, 0.12, 0.055} },
    forest = { label = "Forest Ale", root = {0.018, 0.050, 0.032}, rootBorder = {0.35, 0.72, 0.45}, panel = {0.028, 0.085, 0.052}, border = {0.20, 0.49, 0.30}, accent = {0.57, 1, 0.68}, text = {0.80, 0.93, 0.82}, button = {0.035, 0.12, 0.065}, pressed = {0.07, 0.25, 0.13} },
    violet = { label = "Arcane Reserve", root = {0.045, 0.022, 0.075}, rootBorder = {0.63, 0.42, 0.90}, panel = {0.072, 0.035, 0.12}, border = {0.42, 0.25, 0.68}, accent = {0.83, 0.67, 1}, text = {0.89, 0.84, 0.96}, button = {0.11, 0.05, 0.18}, pressed = {0.23, 0.11, 0.34} },
}
-- Drop the obsolete combat-log cache saved by older versions.
MechanicBeaconDB.combatLog = nil

do
local defaults = {
    -- alerts
    enabled = true, sound = true, yells = true, emotes = true,
    voiceCallouts = false, ttsVoiceID = nil, ttsVolume = 100, vemVoiceEnabled = false,
    castStarts = true, castBar = true, castBarLocked = false,
    interruptAlerts = false, encounterNotices = true, bossTargetAlerts = false,

    stageRaidChat = false,
    genericBossHPAlerts = false, genericBossHPPercent = 20,
    raidWarning = true, predict = true, bossHPAlerts = true,
    duration = 5, lead = 5,
    -- alert panel
    locked = false, opacity = 0.9, anchorX = 0, anchorY = -150,
    -- look and sound
    theme = "midnight", fontChoice = "default", customFont = "Custom.ttf",
    fontSize = 20, fontOutline = true, fontBold = true, fontShadow = true, textColor = "theme", textAlign = "CENTER",
    soundChoice = "raid", customSound = "Alert.ogg",
    -- settings window
    settingsTab = "alerts", settingsScale = 1, settingsTextScale = 100, uiPalette = "tavern", uiCardOpacity = 96,
    watermarkEnabled = true, watermarkOpacity = 24, alertWidth = 440, alertHeight = 100, visualReadabilityMigration = false,
    autoCombatLog = false, raidPlanAutoStart = false, raidMarkBarVisible = true,
}

for _, key in ipairs({ "learned", "mutedInstances", "knownInstances", "raidRoute", "raidPlans", "lootHistory", "journalLoot", "rollHistory" }) do
    if type(MechanicBeaconDB[key]) ~= "table" then MechanicBeaconDB[key] = {} end
end
for key, value in pairs(defaults) do
    if MechanicBeaconDB[key] == nil then MechanicBeaconDB[key] = value end
end
if type(MechanicBeaconDB.raidMarkHotkeys) ~= "table" then MechanicBeaconDB.raidMarkHotkeys = {} end
for index = 1, 8 do
    if type(MechanicBeaconDB.raidMarkHotkeys[index]) ~= "string" then
        MechanicBeaconDB.raidMarkHotkeys[index] = "ALT-CTRL-" .. index
    elseif MechanicBeaconDB.raidMarkHotkeys[index] ~= "" then
        local key = MechanicBeaconDB.raidMarkHotkeys[index]
        local hasAlt, hasControl, hasShift = key:find("ALT%-") ~= nil, key:find("CTRL%-") ~= nil, key:find("SHIFT%-") ~= nil
        local baseKey = key:gsub("ALT%-", ""):gsub("CTRL%-", ""):gsub("SHIFT%-", "")
        local modifiers = {}
        if hasAlt then table.insert(modifiers, "ALT") end
        if hasControl then table.insert(modifiers, "CTRL") end
        if hasShift then table.insert(modifiers, "SHIFT") end
        MechanicBeaconDB.raidMarkHotkeys[index] = (#modifiers > 0 and (table.concat(modifiers, "-") .. "-") or "") .. baseKey
    end
end
if type(MechanicBeaconDB.genericBossHPPercent) ~= "number" then MechanicBeaconDB.genericBossHPPercent = 20 end

local function clampSetting(key, minimum, maximum, fallback)
    local value = tonumber(MechanicBeaconDB[key]) or fallback
    MechanicBeaconDB[key] = math.max(minimum, math.min(maximum, value))
end
addonData.getSettingsFitScale = function()
    local fitScale, foundBounds = 1.25, false
    if UIParent and type(UIParent.GetWidth) == "function" then
        local width = UIParent:GetWidth()
        if type(width) == "number" and width > 0 then
            fitScale = math.min(fitScale, (width - 32) / 620)
            foundBounds = true
        end
    end
    if UIParent and type(UIParent.GetHeight) == "function" then
        local height = UIParent:GetHeight()
        if type(height) == "number" and height > 0 then
            fitScale = math.min(fitScale, (height - 48) / 760)
            foundBounds = true
        end
    end
    if not foundBounds then return 1 end
    return math.max(0.75, fitScale)
end
clampSetting("settingsScale", 0.75, 1.25, 1)
clampSetting("settingsTextScale", 85, 115, 100)
clampSetting("ttsVolume", 0, 100, 100)
clampSetting("uiCardOpacity", 35, 100, 96)
clampSetting("watermarkOpacity", 0, 50, 24)
clampSetting("alertWidth", 320, 600, 440)
clampSetting("alertHeight", 70, 200, 100)
if not addonData.uiPalettes[MechanicBeaconDB.uiPalette] then MechanicBeaconDB.uiPalette = "tavern" end
if not MechanicBeaconDB.visualReadabilityMigration then
    MechanicBeaconDB.uiCardOpacity = math.max(82, MechanicBeaconDB.uiCardOpacity)
    if not MechanicBeaconDB.watermarkEnabled or MechanicBeaconDB.watermarkOpacity < 12 then
        MechanicBeaconDB.watermarkEnabled = true
        MechanicBeaconDB.watermarkOpacity = 20
    end
    MechanicBeaconDB.visualReadabilityMigration = true
end
if not MechanicBeaconDB.settingsFitMigration then
    MechanicBeaconDB.settingsScale = addonData.getSettingsFitScale()
    MechanicBeaconDB.settingsFitMigration = true
end
end

local function ensureSavedTable(key)
    if type(MechanicBeaconDB[key]) ~= "table" then MechanicBeaconDB[key] = {} end
    return MechanicBeaconDB[key]
end
----------------------------------------------------------------------
-- Shared helpers
----------------------------------------------------------------------

-- Boss data can be "secret" (unreadable) in newer clients; only use values we can read.
local function isReadableValue(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        return ok and secret ~= true and value ~= nil
    end
    if type(canaccessvalue) == "function" then
        local ok, readable = pcall(canaccessvalue, value)
        return ok and readable == true
    end
    return value ~= nil
end
local function isReadableString(value) return isReadableValue(value) and type(value) == "string" end

local function tooltipBackdrop(edgeSize)
    return {
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = edgeSize,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    }
end

addonData.addTavernHeader = function(panel, titleText)
    panel.titleText = titleText
    local band = panel:CreateTexture(nil, "BORDER")
    band:SetTexture("Interface\\Buttons\\WHITE8X8")
    band:SetVertexColor(0.20, 0.105, 0.042, 0.96)
    band:SetPoint("TOPLEFT", 5, -5)
    band:SetPoint("TOPRIGHT", -5, -5)
    band:SetHeight(31)
    local rule = panel:CreateTexture(nil, "BORDER")
    rule:SetTexture("Interface\\Buttons\\WHITE8X8")
    rule:SetVertexColor(0.67, 0.39, 0.13, 0.9)
    rule:SetPoint("TOPLEFT", 8, -36)
    rule:SetPoint("TOPRIGHT", -8, -36)
    rule:SetHeight(1)
    if titleText then
        local palette = addonData.uiPalettes[MechanicBeaconDB.uiPalette] or addonData.uiPalettes.tavern
        titleText:SetTextColor(palette.accent[1], palette.accent[2], palette.accent[3])
    end
end

----------------------------------------------------------------------
-- Alert panel and boss cast bar
----------------------------------------------------------------------

local addon = CreateFrame("Frame", "MechanicBeaconFrame", UIParent, "BackdropTemplate")
addon:SetSize(MechanicBeaconDB.alertWidth, MechanicBeaconDB.alertHeight)
addon:SetPoint("TOP", UIParent, "TOP", MechanicBeaconDB.anchorX, MechanicBeaconDB.anchorY)
addon:SetFrameStrata("HIGH")
addon:EnableMouse(not MechanicBeaconDB.locked)
addon:SetMovable(true)
addon:RegisterForDrag("LeftButton")
addon:SetScript("OnDragStart", function(self) if not MechanicBeaconDB.locked then self:StartMoving() end end)
addon:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); local _, _, _, x, y = self:GetPoint(); MechanicBeaconDB.anchorX, MechanicBeaconDB.anchorY = x, y end)

local message = addon:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
message:SetPoint("CENTER", addon, "CENTER")
message:SetWidth(math.max(100, MechanicBeaconDB.alertWidth - 30))
message:SetJustifyH(MechanicBeaconDB.textAlign)
message:SetFont(GameFontNormalHuge:GetFont(), MechanicBeaconDB.fontSize, "OUTLINE")
local function applyAlertDimensions()
    local width = math.floor(math.max(320, math.min(600, tonumber(MechanicBeaconDB.alertWidth) or 440)))
    local height = math.floor(math.max(70, math.min(200, tonumber(MechanicBeaconDB.alertHeight) or 100)))
    MechanicBeaconDB.alertWidth, MechanicBeaconDB.alertHeight = width, height
    addon:SetSize(width, height)
    message:SetWidth(math.max(100, width - 30))
end
addonData.stageCalloutButton = CreateFrame("Button", nil, addon, "UIPanelButtonTemplate")
addonData.stageCalloutButton:SetSize(150, 24)
addonData.stageCalloutButton:SetPoint("TOP", addon, "BOTTOM", 0, -2)
addonData.stageCalloutButton:SetText("Stage in Raid Chat")
addonData.stageCalloutButton:Hide()
addonData.stageCalloutButton:SetScript("OnClick", function()
    if not MechanicBeaconDB.stageRaidChat or not isReadableString(addonData.lastAlertText) then return end
    local inRaid = false
    if type(IsInRaid) == "function" then
        local ok, result = pcall(IsInRaid)
        inRaid = ok and isReadableValue(result) and result == true
    end
    if not inRaid then
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage("Beer And Pretzels: join a raid before staging a RAID chat callout.") end
        return
    end
    if ChatFrameUtil and type(ChatFrameUtil.GetActiveWindow) == "function" then
        local ok, editBox = pcall(ChatFrameUtil.GetActiveWindow)
        if ok and editBox and type(editBox.GetText) == "function" then
            local textOK, draft = pcall(editBox.GetText, editBox)
            if textOK and isReadableString(draft) and draft ~= "" then
                if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage("Beer And Pretzels: send or clear your current chat draft before staging this callout.") end
                return
            end
        end
    end
    local calloutText = addonData.lastAlertText:gsub("[%c]", " ")
    if #calloutText > 230 then calloutText = calloutText:sub(1, 227) .. "..." end
    local staged = false
    if ChatFrameUtil and type(ChatFrameUtil.OpenChat) == "function" then
        staged = pcall(ChatFrameUtil.OpenChat, "/raid " .. calloutText)
    elseif type(ChatFrame_OpenChat) == "function" then
        staged = pcall(ChatFrame_OpenChat, "/raid " .. calloutText)
    end
    if not staged and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("Beer And Pretzels: chat could not be staged. The callout remains on screen; type it manually.")
    end
end)
addonData.refreshStageCalloutButton = function()
    if MechanicBeaconDB.stageRaidChat and addon:IsShown() and isReadableString(addonData.lastAlertText) then
        addonData.stageCalloutButton:Show()
    else
        addonData.stageCalloutButton:Hide()
    end
end
addon:Hide()

local castBarWrap = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
castBarWrap:SetSize(440, 30)
local defaultCastBarX = 0
local defaultCastBarY = UIParent:GetHeight() / 2 + MechanicBeaconDB.anchorY - addon:GetHeight() / 2 - 21
if type(MechanicBeaconDB.castBarX) ~= "number" then MechanicBeaconDB.castBarX = defaultCastBarX end
if type(MechanicBeaconDB.castBarY) ~= "number" then MechanicBeaconDB.castBarY = defaultCastBarY end
castBarWrap:SetPoint("CENTER", UIParent, "CENTER", MechanicBeaconDB.castBarX, MechanicBeaconDB.castBarY)
castBarWrap:SetFrameStrata("HIGH")
castBarWrap:SetClampedToScreen(true)
castBarWrap:SetMovable(not MechanicBeaconDB.castBarLocked)
castBarWrap:EnableMouse(not MechanicBeaconDB.castBarLocked)
castBarWrap:RegisterForDrag("LeftButton")
castBarWrap:SetScript("OnDragStart", function(self)
    if not MechanicBeaconDB.castBarLocked then self:StartMoving() end
end)
castBarWrap:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, bottom = self:GetLeft(), self:GetBottom()
    if left and bottom then
        MechanicBeaconDB.castBarX = left + self:GetWidth() / 2 - UIParent:GetWidth() / 2
        MechanicBeaconDB.castBarY = bottom + self:GetHeight() / 2 - UIParent:GetHeight() / 2
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", MechanicBeaconDB.castBarX, MechanicBeaconDB.castBarY)
    end
end)
castBarWrap:SetBackdrop(tooltipBackdrop(10))
castBarWrap:SetBackdropColor(0.02, 0.025, 0.04, 0.96)
local castBar = CreateFrame("StatusBar", nil, castBarWrap)
castBar:SetPoint("TOPLEFT", 5, -5)
castBar:SetPoint("BOTTOMRIGHT", -5, 5)
castBar:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
castBar:SetMinMaxValues(0, 1)
local castBarBackground = castBar:CreateTexture(nil, "BACKGROUND")
castBarBackground:SetAllPoints()
castBarBackground:SetColorTexture(0.08, 0.09, 0.12, 1)
local castBarText = castBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
castBarText:SetPoint("LEFT", 8, 0)
castBarText:SetJustifyH("LEFT")
local castBarTimer = castBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
castBarTimer:SetPoint("RIGHT", -8, 0)
castBarTimer:SetJustifyH("RIGHT")
local activeCastUnit, activeCastEnd, activeCastDuration, activeCastInterruptible
local function clearActiveCast()
    activeCastUnit, activeCastEnd, activeCastDuration, activeCastInterruptible = nil, nil, nil, nil
    castBarWrap:Hide()
end
castBarWrap:Hide()
castBar:SetScript("OnUpdate", function(self)
    if not activeCastEnd then return end
    local remaining = math.max(0, activeCastEnd - GetTime())
    self:SetValue(1 - remaining / math.max(0.01, activeCastDuration or 1))
    castBarTimer:SetText(string.format("%.1f", remaining))
    if remaining <= 3 then self:SetStatusBarColor(1, 0.22, 0.12, 1) else self:SetStatusBarColor(0.95, 0.62, 0.12, 1) end
    if remaining <= 0 then
        clearActiveCast()
    end
end)

----------------------------------------------------------------------
-- Raid mechanic notes (static, paraphrased from public guides)
----------------------------------------------------------------------
addonData.raidProfiles = {
    ["Onyxia"] = {
        ["Encounter plan"] = "ONYXIA: Pull — main tank turns her toward the back wall; everyone else waits at the door until she faces away. P1 100–65% ground, P2 65–40% air, P3 40% to kill. In P1/P3 stand at her sides, clear of her head and tail.",
        ["Flame Breath"] = "ONYXIA P1/P3: frontal cone. Only the main tank stands in front; keep her facing the back wall and the raid out of the cone.",
        ["Tail Sweep"] = "ONYXIA P1/P3: hits and throws players behind her. Never stand behind her; use her sides.",
        ["Onyxian Whelps"] = "ONYXIA P1/P2: the first pack appears at 94%, before takeoff; more come from both side caves in P2. Assigned whelp tanks gather them at the cave mouths for area damage. Others stay clear of the add pile.",
        ["Onyxian Lair Guards"] = "ONYXIA P2: guards join the air phase. Tanks hold them away from the raid. Leave their 12-yard Blast Nova radius when its cast starts; keep 5 yards from the guard's target during Ignite Weapon.",
        ["Blast Nova"] = "ONYXIA P2, LAIR GUARDS: 5-second cast, hits within 12 yards. Move beyond 12 yards from the guard as the cast begins; tanks keep guards away from the group.",
        ["Ignite Weapon"] = "ONYXIA P2, LAIR GUARDS: fire splashes within 5 yards of the guard's target. Spread away from that target; don't stack on the guard.",
        ["Fireball"] = "ONYXIA P2: hits a marked spot and players within 8 yards. Ranged and healers leave a few yards between each other; if marked, step away from the raid.",
        ["Deep Breath"] = "ONYXIA P2: Run to either side of her facing line as soon as the Deep Breath warning appears; never stand in front or behind her.",
        ["Bellowing Roar"] = "ONYXIA P3: raid-wide fear. Fear Ward or Tremor Totem can stop it. Spread before the roar and avoid crossing floor cracks while feared.",
        ["Eruption"] = "ONYXIA P3: lava bursts from floor cracks after the roar, hitting within 10 yards. Spread before the fear so fewer people run across cracks; stay clear of the cracks and their 10-yard area.",
    },
    ["Bandalar, Summit Guardian"] = {
        ["Wild Slash"] = "HYJAL / BANDALAR: 15-yard frontal cone. Main tank holds him at the rim facing away; only the tank stands in front.",
        ["Thorns Aura"] = "HYJAL / BANDALAR: melee attacks cause steady Nature damage to melee players. Healers keep melee topped up.",
        ["Force of Nature"] = "HYJAL / BANDALAR: Treants enter from several sides, first around 20 seconds and then about once a minute. Off-tank gathers them to the boss for cleave; remaining Treants vanish when he dies.",
        ["Entangling Roots"] = "HYJAL / BANDALAR: dispel the rooted player. Turn Bandalar away from the raid before the root lands.",
        ["Heaven's Wrath"] = "HYJAL / BANDALAR: marked player explodes after about 5 seconds, hitting within 10 yards. If marked, run out of the group.",
    },
    ["Ancient of Decay"] = {
        ["Spore Explosion"] = "HYJAL / ANCIENT OF DECAY: mushrooms gather before a 5-second explosion. Walk out of the mushroom cluster before it finishes casting.",
        ["Mycosis"] = "HYJAL / ANCIENT OF DECAY: disease that ticks Nature damage. Assign disease dispels before the pull.",
        ["Rotting Breath"] = "HYJAL / ANCIENT OF DECAY: 15-yard frontal cone and reduced healing received for 30 seconds. Tank faces him away from the raid.",
        ["Putrid Strike"] = "HYJAL / ANCIENT OF DECAY: heavy hit on the tank. Tank mitigate; healers prepare for the hit.",
    },
    ["Anara Chillwind"] = {
        ["Lunar Mark"] = "HYJAL / ANARA: run to the arena edge before dispel; the mark leaves a damaging, slowing Collapsing Star.",
        ["Umbral Mark"] = "HYJAL / ANARA: take the marked player far from the group before dispel. The resulting void pulls players within 20 yards, and touching it is fatal.",
        ["Lunar Fire"] = "HYJAL / ANARA: 20-second damage-over-time; move away from the group before it ends, when it hits within 20 yards. Umbral Fire is its Shadow counterpart.",
        ["Umbral Fire"] = "HYJAL / ANARA: Shadow counterpart to Lunar Fire. Move away from the group before the effect ends and bursts within 20 yards.",
        ["Starfall"] = "HYJAL / ANARA: stars target the places players stood when the cast ended. Stay 3 yards apart and move off each marked impact.",
        ["Lunar Cascade"] = "HYJAL / ANARA: raid damage and knockback. Expect the push and recover before the next mechanic.",
        ["Singularity"] = "HYJAL / ANARA: pulls players for 15 seconds and falling into it kills. Run against the pull; keep away from its edge.",
        ["Astral Bulwark"] = "HYJAL / ANARA: absorbs physical damage for up to a minute while draining her mana. Physical attackers avoid wasting major burst into the shield.",
        ["Marked tank"] = "HYJAL / ANARA: swap tanks so the tank with a mark can move clear of the group before it is dispelled.",
    },
    ["Council of Thorns"] = {
        ["Sunfire"] = "HYJAL / COUNCIL OF THORNS: Mave casts Fire on her tank. Tank Mave beside a wall.",
        ["Force of Nature"] = "HYJAL / COUNCIL OF THORNS: Treants appear around the central platform amid fog and blue-white strikes. Keep clearing the Treants even after the Council dies.",
        ["Shared health"] = "HYJAL / COUNCIL OF THORNS: several members appeared to share health, but the guide says the exact rule is unconfirmed. Follow the raid leader's target call.",
    },
    ["Elder Minderel"] = {
        ["Crystallize"] = "HYJAL / ELDER MINDEREL: he freezes for 10 seconds and takes 25% more Fire damage. Save Fire burst for the window; the trigger is unconfirmed.",
        ["Prismatic Affliction"] = "HYJAL / ELDER MINDEREL: appears on the cast bar, but its effect is unconfirmed. The guide gives no reliable position or counter yet.",
        ["Moving Whirlwind"] = "HYJAL / ELDER MINDEREL: after he calls 'Succumb to the winds,' a dark whirlwind crosses the shore. Move out of its path.",
    },
    ["Gharalis the Abyssal"] = {
        ["Boiling Scream"] = "HYJAL / GHARALIS: raid damage plus a 30-second damage-over-time. Healers top the raid after each scream.",
        ["Rotting Spit"] = "HYJAL / GHARALIS: acid hits near its landing point and leaves a damaging pool. Tank him along the rim; keep the middle clear.",
        ["Vicious Bite"] = "HYJAL / GHARALIS: heavy tank hit and 20-second bleed. Swap tanks on the bite.",
        ["Reeking Miasma"] = "HYJAL / GHARALIS: slows and damages players nearby. Take the affected player away from the group; how to remove it is unconfirmed.",
        ["Boiling Water"] = "HYJAL / GHARALIS: boiling water damages anyone standing in it. Move out of the water while it boils.",
        ["Unstable Possession"] = "HYJAL / GHARALIS: he deals 5% more damage but takes 20% more. Use the increased damage window and watch incoming damage.",
        ["Abyssal Shield"] = "HYJAL / GHARALIS: makes him immune to damage. Whether a purge removes it is unconfirmed; don't assume it can be dispelled.",
        ["Piercing Wail"] = "HYJAL / GHARALIS and KATHRIS: 8-second raid stun when Kathris leaves at the end. Top everyone up before she goes.",
    },
    ["Kathris the Haunted"] = {
        ["Soul Tether"] = "HYJAL / KATHRIS: channel calls Fragmented Souls; each soul reaching her adds Malady to everyone within 100 yards. Stopping the souls is unconfirmed; save raid healing and cooldowns.",
        ["Malady"] = "HYJAL / KATHRIS: stacking Shadow damage over time, up to 10 stacks. Healers prepare for rising raid damage during Soul Tether.",
        ["Aura of Fear"] = "HYJAL / KATHRIS: fears everyone within 50 yards for 3 seconds. Keep fear protection on the tanks.",
        ["Piercing Wail"] = "HYJAL / GHARALIS AND KATHRIS: 8-second raid stun when Kathris leaves at the end. Top everyone up before she goes.",
    },
    ["Nythus the Dreambound"] = {
        ["Crushing Brambles"] = "HYJAL / NYTHUS: brambles spread across the arena and root players, preventing actions. Leave room around the platform and don't get caught in the growth.",
        ["Breath of Decay"] = "HYJAL / NYTHUS: 3-second cast leaves players taking 60% more Nature damage for 30 seconds. Tank keeps him facing away from the raid.",
        ["Dreamless Waking"] = "HYJAL / NYTHUS: stuns him and doubles his damage taken for 10 seconds. Save damage cooldowns; the trigger is unconfirmed.",
        ["Unstable Dream"] = "HYJAL / NYTHUS: 5-second cast grants the raid much faster mana regeneration and 15% haste for 30 seconds while stopping his mana regeneration. Use the damage window.",
        ["Emerald Stasis"] = "HYJAL / NYTHUS: lets players commune with the Dream to subdue him. Use the interaction to finish the encounter rather than killing him.",
    },
    ["Old Gloomlurker"] = {
        ["Beseech the Mists"] = "HYJAL / OLD GLOOMLURKER: summons a Mist-Forgotten Horror in the fog. Off-tank finds it and drags it away from Gloomlurker.",
        ["Writhing Agony"] = "HYJAL / OLD GLOOMLURKER: a living Horror damages the whole raid. Kill each Horror quickly.",
        ["Renewing Fog"] = "HYJAL / OLD GLOOMLURKER: heals a Horror by 10% each second while it stays near the boss. Drag it away before killing it.",
        ["Mournful Blow"] = "HYJAL / OLD GLOOMLURKER: knocks the tank back and wipes their threat. Off-tank be ready to taunt.",
        ["Gruesome Wail"] = "HYJAL / OLD GLOOMLURKER: hits players within 30 yards. Healers prepare for raid damage.",
        ["Foglurkers"] = "HYJAL / OLD GLOOMLURKER: smaller Foglurkers can be cleaved down or picked up by an off-tank.",
    },
    ["Sylvestris Dusksong"] = {
        ["Everlasting Bond"] = "HYJAL / SYLVESTRIS: Sylvestris and Stormwraith share all damage. Put a tank on each, keep them together, and cleave both.",
        ["Elune's Grace"] = "HYJAL / SYLVESTRIS: one target takes 99% less damage while the effect is up. Switch damage to the other target.",
        ["Ricochet"] = "HYJAL / SYLVESTRIS: arrow bounces among as many as 20 players. Expect repeated raid damage and heal through it.",
        ["Charged Shot"] = "HYJAL / SYLVESTRIS: 4-second cast on her current target. Tanks have a defensive ready.",
        ["Stormcharged"] = "HYJAL / SYLVESTRIS: Stormwraith charges a branch of Nordrassil to 3 stacks; the branch effect is unconfirmed.",
    },
    ["Time-Lost Battalion"] = {
        ["Battalion recap"] = "HYJAL / TIME-LOST BATTALION: use two tanks. The next commander joins when the active one reaches about 45%; the free tank picks them up immediately. Keep attacking the outgoing boss for about 12 seconds until they leave, then finish each returning boss in order. Troops continue to arrive.",
        ["Opening positions"] = "HYJAL / TIME-LOST BATTALION: tank the commanders where the Archers and Huntress stop, just inside the west gap. Face Vaelorian away from the raid with melee behind; ranged and healers stand about 25 yards east.",
        ["Chaos Brand"] = "HYJAL / VAELORIAN: burns his tank for 8 seconds and leaves Fel Fire wherever that tank walks. Swap tanks immediately; the new tank holds position while the branded tank walks north, laying the fire away from the raid. Fel Fire lasts about 30 seconds.",
        ["Fel Kindling"] = "HYJAL / VAELORIAN: applies a Magic debuff to 5 players. Dispel it.",
        ["Metamorphosis"] = "HYJAL / VAELORIAN: about 35 seconds into his turn, he transforms briefly. His attacks splash onto nearby players; spread loosely while the form is active.",
        ["Chaotic Attack"] = "HYJAL / VAELORIAN: during Metamorphosis, attacks hit several players and splash onto nearby allies. Spread loosely until the form ends.",
        ["Time-Lost Arrows"] = "HYJAL / VAELORIAN: Archers stay beside the boss and their arrows can hit anyone in the raid. Melee kill the Archers first without pulling the boss away; the off-tank holds the Huntress.",
        ["Glaive"] = "HYJAL / VAELORIAN: the Huntress's Glaive can bounce between up to 5 players. Keep the Huntress on the off-tank while the raid handles the Archers.",
        ["Commander handoff"] = "HYJAL / TIME-LOST BATTALION: about 45% health — the next commander joins. The free tank should pick them up at once; keep damage on the current commander until they withdraw.",
        ["Curse of the Mountain"] = "HYJAL / BASALTUS: decurse the rooted target and assign an off-tank to his Druid of the Claw and Treant Saplings.",
        ["Avalanche Wave"] = "HYJAL / BASALTUS: 4-second cast damages and launches the raid. Top everyone off before it lands; an off-tank gathers his adds.",
        ["Boulder Toss"] = "HYJAL / BASALTUS: rolls a boulder straight along the direction he faces. Quickly step across its path if close; otherwise stand far away and spread. Never line up behind another player.",
        ["Phasic Rend"] = "HYJAL / ASTRAEA: hits her current tank every 6–10 seconds. Healers watch the tank and be ready for repeated hits.",
        ["Arcane Bloom"] = "HYJAL / ASTRAEA: marks a player for 5 seconds; dispel it promptly. If it blooms, leave the ground effect, which lasts about a minute.",
        ["Prismatic Aegis"] = "HYJAL / ASTRAEA: a shield absorbs about 60,000 damage. After 5 seconds it strikes a player and nearby allies every 2 seconds until broken. Spread a few yards apart and burn the shield quickly to limit the hits.",
        ["Troops"] = "HYJAL / TIME-LOST BATTALION: troops keep arriving about once a minute. On Astraea's turn, a tank holds the Dryad and Treant Sapling near her while the raid kills them and the Archer. Cure the Dryad's Poison Spear slow.",
        ["Second turn"] = "HYJAL / TIME-LOST BATTALION: when Astraea reaches about 45%, Vaelorian returns with his remaining health. Pick him up immediately. After this, each commander returns only after the previous one dies; finish them one by one.",
        ["Two commanders"] = "HYJAL / TIME-LOST BATTALION: two tanks cover the overlapping handoff. The free tank picks up each new commander immediately while the raid finishes the departing one; keep an add tank ready as troops continue to spawn.",
    },
    ["Tracker Stillwind"] = {
        ["Freezing Arrow"] = "HYJAL / TRACKER STILLWIND: traps arm in 3 seconds, freeze for 6, and leave slow ice. Step out of small blue circles before they arm; keep a clear route around larger ice sheets at the edge.",
    },
    ["The Wild King"] = {
        ["Convoke the Spirits"] = "HYJAL / THE WILD KING: every 8 seconds a Wild Spirit targets a player, moves toward them and explodes. Move away from approaching spirits.",
        ["Assimilation"] = "HYJAL / THE WILD KING: green pools drain player health into him. Keep a clear route around the pools.",
        ["Wild Form"] = "HYJAL / THE WILD KING: 15-second cast changes his form (spider, bear, winged, or moonkin-like). Watch for the form change and prepare for its follow-up.",
        ["Dreadful Screech"] = "HYJAL / THE WILD KING: fears everyone within 30 yards. Keep fear protection ready; move beyond 30 yards if your position allows.",
        ["Dire Laceration"] = "HYJAL / THE WILD KING: 30-second bleed halves healing received. Tank use a defensive and healers prioritize the affected player.",
        ["Cosmic Wrath"] = "HYJAL / THE WILD KING: 2-second Nature bolt. Healers watch the target and be ready to recover the hit.",
        ["Dreamfall"] = "HYJAL / THE WILD KING: 3-second cast hits the whole raid with Nature damage. Healers prepare raid-wide healing.",
        ["Kingly Conviction"] = "HYJAL / THE WILD KING: makes him take no damage. Hold major offensive cooldowns until damage works again.",
        ["Royal Defiance"] = "HYJAL / THE WILD KING: increases his damage by 20% and haste by 10%. Tanks use mitigation and healers expect faster, heavier attacks.",
        ["Final burn"] = "HYJAL / THE WILD KING: keep the second tank ready for the final burn.",
    },
    ["Amethrax"] = {
        ["Crystal Breaker"] = "BARROW DEEPS / AMETHRAX: frontal knockback adds a 20-second wound that makes the next Breaker hit 50% harder. Tank with back to wall, raid behind him, and swap tanks after each Breaker.",
        ["Geode Pulse"] = "BARROW DEEPS / AMETHRAX: Arcane damage-over-time. Healers cover it; move out of the large crystal's pulsing area.",
        ["Amethyst Attunement"] = "BARROW DEEPS / AMETHRAX: phase changes attune him to nearby crystals as hazards build. Move around the arena edge to keep clear of them.",
        ["Amethyst Expulsion"] = "BARROW DEEPS / AMETHRAX: 3-second release of stored amethyst energy. Prepare for the burst; stay mobile along the clear edge.",
    },
    ["Chillhowl"] = {
        ["Rime Slam"] = "BARROW DEEPS / CHILLHOWL: each hit adds a permanent stack that makes later slams 2% stronger. Swap tanks to share stacks; a kill swapped at about 10.",
        ["Stalagmite Upheaval"] = "BARROW DEEPS / CHILLHOWL: bursts under a player and hits within 5 yards. Spread at least 5 yards apart.",
        ["Snowlder Toss"] = "BARROW DEEPS / CHILLHOWL: snowball lands at a player's spot. Sidestep the impact.",
        ["Frigid Squall"] = "BARROW DEEPS / CHILLHOWL: channel pulls the raid during Blizzard. Run against the pull.",
        ["Furious Smash"] = "BARROW DEEPS / CHILLHOWL: hits within 20 yards when he lands. Be beyond 20 yards at impact.",
        ["Snowdrift"] = "BARROW DEEPS / CHILLHOWL: leaves persistent ice. Start near a wall to preserve clear floor, and move him off the ice.",
    },
    ["Elder Tangleclaw"] = {
        ["Chain Lightning"] = "BARROW DEEPS / ELDER TANGLECLAW: hits up to five players after a 3-second cast. Ranged players spread out.",
        ["Flame Nova"] = "BARROW DEEPS / ELDER TANGLECLAW: Fire Totem pulses grow 20% stronger each time. Kill the Fire Totem first.",
        ["Furious Assault"] = "BARROW DEEPS / ELDER TANGLECLAW: Wind Totem gives his melee hits 10% more attack speed each. Kill the Wind Totem to stop the stacks.",
        ["Crushing Waters"] = "BARROW DEEPS / ELDER TANGLECLAW: Water Totem traps a player in a bubble. Break players out immediately, even while the totem is alive.",
        ["Call of the Earth"] = "BARROW DEEPS / ELDER TANGLECLAW: Earth Totem starts with four Rumblers and adds one every 5 seconds. Kill the totem to remove its adds.",
        ["Totemic Resurgence"] = "BARROW DEEPS / ELDER TANGLECLAW: brings back missing totems and heals survivors. Kill totems as they appear; save cooldowns for about 30%, when all four are up.",
    },
    ["Khalith the Dreadspinner"] = {
        ["Life Mate"] = "BARROW DEEPS / KHALITH: Khalith and Broodweaver Arrax share every point of damage. Watch both health bars and finish them together.",
        ["Fixate"] = "BARROW DEEPS / KHALITH: around every 20 seconds he fixates a player. Slow him and kite near the raid so cleave can hit him.",
        ["Coiled Gallows"] = "BARROW DEEPS / KHALITH: webs a player. Kill the web to free them.",
        ["Dreadful Pierce"] = "BARROW DEEPS / KHALITH: heavy tank hit about every 15–17 seconds. Use a defensive, especially when it overlaps the poison.",
        ["Ruinous Blight"] = "BARROW DEEPS / KHALITH: poison on the raid. Cure it.",
    },
    ["Well of Sorrow"] = {
        ["Power Overwhelming"] = "BARROW DEEPS / WELL OF SORROW: grants haste and free casts but damages players within 8 yards, more with each stack. Spread 8 yards and use the damage window.",
        ["Corrupted Tears"] = "BARROW DEEPS / WELL OF SORROW: kill each add wave; each wave leaves a green Fel Drenched pool.",
        ["Fel Drenched"] = "BARROW DEEPS / WELL OF SORROW: pools remove Power Overwhelming stacks. Keep pools apart and use one when your damage stacks get too high.",
        ["Merciless Flood"] = "BARROW DEEPS / WELL OF SORROW: 2-second cast hits the whole raid. Healers prepare for the Frost burst.",
        ["Hydraulic Press"] = "BARROW DEEPS / WELL OF SORROW: tank hit. Tank mitigate; healer watch the tank.",
        ["Violent Swell"] = "BARROW DEEPS / WELL OF SORROW: enrage arrives at about 4 minutes. Plan damage and healing to finish before it.",
    },
    ["Del'lynar Songwood"] = {
        ["Guide status"] = "BARROW DEEPS: the raid page lists Del'lynar behind Vord'anaar Prison but has no confirmed abilities or tactics yet.",
    },
    ["Ravus and Darlissa"] = {
        ["Guide status"] = "BARROW DEEPS: the raid page lists this encounter behind Vord'anaar Prison but has no confirmed abilities or tactics yet.",
    },
    ["Sonya Darkhallow"] = {
        ["Guide status"] = "BARROW DEEPS: the raid page lists Sonya behind Vord'anaar Prison but has no confirmed abilities or tactics yet.",
    },
    ["Umbrinoth"] = {
        ["Guide status"] = "BARROW DEEPS: the page mentions an optional ninth encounter outside the eight-boss achievement; how to summon it and its mechanics are unconfirmed.",
    },
}

-- Merge the standalone Classic raid pack without a dependency on DBM at runtime.
addonData.raidProfileInstances, addonData.standaloneSpellCallouts = {}, {}
if type(BeerAndPretzelsClassicRaidData) == "table" then
    for bossName, instanceName in pairs(BeerAndPretzelsClassicRaidData.instances or {}) do
        addonData.raidProfileInstances[bossName] = instanceName
    end
    for bossName, abilities in pairs(BeerAndPretzelsClassicRaidData.encounters or {}) do
        local profile = addonData.raidProfiles[bossName]
        if type(profile) ~= "table" then profile = {}; addonData.raidProfiles[bossName] = profile end
        for spellID, mechanic in pairs(abilities) do
            if type(mechanic) == "table" and isReadableString(mechanic.name) and isReadableString(mechanic.note) then
                profile[mechanic.name] = mechanic.note
                local spellEntries = addonData.standaloneSpellCallouts[spellID]
                if type(spellEntries) ~= "table" then spellEntries = {}; addonData.standaloneSpellCallouts[spellID] = spellEntries end
                spellEntries[bossName] = mechanic.note
            end
        end
    end
end

if type(BeerAndPretzelsPortedData) == "table" then
    for bossName, instanceName in pairs(BeerAndPretzelsPortedData.instances or {}) do
        if not addonData.raidProfileInstances[bossName] then addonData.raidProfileInstances[bossName] = instanceName end
    end
    for bossName, abilities in pairs(BeerAndPretzelsPortedData.encounters or {}) do
        if type(addonData.raidProfiles[bossName]) ~= "table" then addonData.raidProfiles[bossName] = {} end
        for spellID, mechanic in pairs(abilities) do
            if type(mechanic) == "table" and isReadableString(mechanic.note) then
                local spellEntries = addonData.standaloneSpellCallouts[spellID]
                if type(spellEntries) ~= "table" then spellEntries = {}; addonData.standaloneSpellCallouts[spellID] = spellEntries end
                if not spellEntries[bossName] then spellEntries[bossName] = mechanic.note end
            end
        end
    end
end
if type(BeerAndPretzelsDungeonData) == "table" then
    for bossName, instanceName in pairs(BeerAndPretzelsDungeonData.instances or {}) do
        if not addonData.raidProfileInstances[bossName] then addonData.raidProfileInstances[bossName] = instanceName end
    end
    for bossName, abilities in pairs(BeerAndPretzelsDungeonData.encounters or {}) do
        if type(addonData.raidProfiles[bossName]) ~= "table" then addonData.raidProfiles[bossName] = {} end
        for spellID, mechanic in pairs(abilities) do
            if type(mechanic) == "table" and isReadableString(mechanic.name) and isReadableString(mechanic.note) then
                local spellEntries = addonData.standaloneSpellCallouts[spellID]
                if type(spellEntries) ~= "table" then spellEntries = {}; addonData.standaloneSpellCallouts[spellID] = spellEntries end
                if not spellEntries[bossName] then spellEntries[bossName] = mechanic.note end
                if not addonData.raidProfiles[bossName][mechanic.name] then
                    addonData.raidProfiles[bossName][mechanic.name] = mechanic.note
                end
            end
        end
    end
end
addonData.raidBossAliases = {
    ["lord kri"] = "The Bug Trio",
    ["gri'lek"] = "Edge of Madness",
    ["hazza'rah"] = "Edge of Madness",
    ["renataki"] = "Edge of Madness",
    ["wushoolay"] = "Edge of Madness",
    ["high inquisitor whitemane"] = "Mograine & Whitemane",
    ["highlord mograine"] = "Mograine & Whitemane",
    ["vem"] = "The Bug Trio",
    ["princess yauj"] = "The Bug Trio",
    ["twin emperors"] = "The Twin Emperors",
    ["vaelorian the sightless"] = "Time-Lost Battalion",
    ["vaelorian"] = "Time-Lost Battalion",
    ["basaltus the colossus"] = "Time-Lost Battalion",
    ["basaltus"] = "Time-Lost Battalion",
    ["astraea, spritewing matriarch"] = "Time-Lost Battalion",
    ["astraea"] = "Time-Lost Battalion",
    ["stormwraith"] = "Sylvestris Dusksong",
    ["mave whisperwind"] = "Council of Thorns",
    ["elder sendariel"] = "Council of Thorns",
    ["lady starsong"] = "Council of Thorns",
    ["baelin ashleaf"] = "Council of Thorns",
    ["bandalar"] = "Bandalar, Summit Guardian",
    ["broodweaver arrax"] = "Khalith the Dreadspinner",
    ["kathris"] = "Kathris the Haunted",
}
addonData.chatPhraseAliases = {
    ["succumb to the winds"] = { "Elder Minderel", "Moving Whirlwind" },
}
----------------------------------------------------------------------
-- Themes, fonts and sounds
----------------------------------------------------------------------
addonData.themes = {
    midnight = { "Midnight", 0.03, 0.04, 0.09, 0.94, 0.55, 0.87, 1.00 },
    emerald = { "Emerald", 0.02, 0.11, 0.08, 0.94, 0.55, 1.00, 0.70 },
    ember = { "Ember", 0.15, 0.05, 0.02, 0.95, 1.00, 0.75, 0.40 },
    violet = { "Arcane Violet", 0.09, 0.04, 0.16, 0.94, 0.82, 0.64, 1.00 },
    gold = { "Black and Gold", 0.10, 0.08, 0.02, 0.95, 1.00, 0.84, 0.40 },
}
local function applyTheme()
    local theme = addonData.themes[MechanicBeaconDB.theme] or addonData.themes.midnight
    local colors = {
        theme = {theme[6], theme[7], theme[8]}, gold = {1, 0.82, 0.24}, white = {1, 1, 1},
        cyan = {0.35, 0.90, 1}, red = {1, 0.35, 0.30}, green = {0.40, 1, 0.48},
    }
    local color = colors[MechanicBeaconDB.textColor] or colors.theme
    message:SetTextColor(color[1], color[2], color[3], 1)
    if addonData.fontPreview then addonData.fontPreview:SetTextColor(color[1], color[2], color[3], 1) end
    local shadow = MechanicBeaconDB.fontShadow and 0.95 or 0
    message:SetShadowColor(0, 0, 0, shadow)
    message:SetShadowOffset(1.5, -1.5)
    if addonData.fontPreview then
        addonData.fontPreview:SetShadowColor(0, 0, 0, shadow)
        addonData.fontPreview:SetShadowOffset(1.5, -1.5)
    end
end
local function fontPathsMatch(actual, requested)
    actual = tostring(actual or ""):gsub("/", "\\"):lower()
    requested = tostring(requested or ""):gsub("/", "\\"):lower()
    return actual ~= "" and actual == requested
end
local function setFontSafely(region, path, size, outline, fallbackPath)
    local ok, result = pcall(region.SetFont, region, path, size, outline)
    local getOK, actualPath = pcall(region.GetFont, region)
    local applied = ok and result ~= false and getOK and fontPathsMatch(actualPath, path)
    if not applied then pcall(region.SetFont, region, fallbackPath, size, outline) end
    return applied
end
local function applyFont()
    local paths = { default = GameFontNormalHuge:GetFont(), arial = "Fonts\\ARIALN.TTF", morpheus = "Fonts\\MORPHEUS.ttf", skurri = "Fonts\\skurri.ttf" }
    local path = MechanicBeaconDB.fontChoice == "custom" and ("Interface\\AddOns\\BeerAndPretzels\\Media\\" .. MechanicBeaconDB.customFont) or paths[MechanicBeaconDB.fontChoice] or paths.default
    local outline = MechanicBeaconDB.fontBold and "THICKOUTLINE" or (MechanicBeaconDB.fontOutline and "OUTLINE" or "")
    local alertFontApplied = setFontSafely(message, path, MechanicBeaconDB.fontSize, outline, paths.default)
    local previewFontApplied = true
    if addonData.fontPreview then
        previewFontApplied = setFontSafely(addonData.fontPreview, path, MechanicBeaconDB.fontSize, outline, paths.default)
    end
    if addonData.fontStatus then
        if MechanicBeaconDB.fontChoice == "default" or (alertFontApplied and previewFontApplied) then
            addonData.fontStatus:SetText("Preview tracks the selected font.")
        else
            addonData.fontStatus:SetText("Font unavailable; preview uses the game default.")
        end
    end
end
local function playSoundKit(soundKit)
    if not soundKit or not PlaySound then return false end
    local ok, result = pcall(PlaySound, soundKit, "Master")
    return ok and result ~= false
end
local function playAlertSound()
    local selectedSoundKit
    if MechanicBeaconDB.soundChoice == "ready" then
        selectedSoundKit = SOUNDKIT and SOUNDKIT.READY_CHECK
    elseif MechanicBeaconDB.soundChoice == "level" then
        selectedSoundKit = SOUNDKIT and SOUNDKIT.LEVEL_UP
    elseif MechanicBeaconDB.soundChoice == "custom" then
        local filename = tostring(MechanicBeaconDB.customSound or "")
        if filename ~= "" and PlaySoundFile then
            local ok, result = pcall(PlaySoundFile, "Interface\\AddOns\\BeerAndPretzels\\Media\\" .. filename, "Master")
            if ok and result and result ~= false then return true end
        end
    else
        selectedSoundKit = SOUNDKIT and SOUNDKIT.RAID_WARNING
    end
    if playSoundKit(selectedSoundKit) then return true end
    local fallbackSoundKit = SOUNDKIT and SOUNDKIT.RAID_WARNING
    if fallbackSoundKit and fallbackSoundKit ~= selectedSoundKit and playSoundKit(fallbackSoundKit) then return true end
    if PlaySoundFile then
        local ok, result = pcall(PlaySoundFile, "Sound\\Interface\\RaidWarning.ogg", "Master")
        if ok and result and result ~= false then return true end
    end
    return false
end
addonData.getLocalTTSVoices = function()
    if type(C_VoiceChat) ~= "table" or type(C_VoiceChat.GetTtsVoices) ~= "function" then return {} end
    local ok, voices = pcall(C_VoiceChat.GetTtsVoices)
    return ok and type(voices) == "table" and voices or {}
end
addonData.getSelectedTTSVoiceID = function()
    local voices = addonData.getLocalTTSVoices()
    local selected = tonumber(MechanicBeaconDB.ttsVoiceID)
    for _, voice in ipairs(voices) do
        if type(voice) == "table" and isReadableValue(voice.voiceID) and tonumber(voice.voiceID) == selected then return selected end
    end
    if C_TTSSettings and type(C_TTSSettings.GetVoiceOptionID) == "function" and Enum and Enum.TtsVoiceType then
        local ok, voiceID = pcall(C_TTSSettings.GetVoiceOptionID, Enum.TtsVoiceType.Standard or 0)
        if ok and isReadableValue(voiceID) then
            for _, voice in ipairs(voices) do
                if type(voice) == "table" and tonumber(voice.voiceID) == tonumber(voiceID) then return tonumber(voiceID) end
            end
        end
    end
    for _, voice in ipairs(voices) do
        if type(voice) == "table" and isReadableValue(voice.voiceID) and tonumber(voice.voiceID) then return tonumber(voice.voiceID) end
    end
    return nil
end
addonData.sayText = function(text)
    if not isReadableString(text) or type(C_VoiceChat) ~= "table" or type(C_VoiceChat.SpeakText) ~= "function" then return false end
    local voiceID = addonData.getSelectedTTSVoiceID()
    if not voiceID then return false end
    -- Use normal speed and full TTS volume if the client does not expose settings.
    local rate = 0
    local volume = addonData.getSpeechVolume()
    if C_TTSSettings and type(C_TTSSettings.GetSpeechRate) == "function" then
        local ok, value = pcall(C_TTSSettings.GetSpeechRate)
        if ok and isReadableValue(value) and type(value) == "number" then rate = value end
    end
    if type(C_VoiceChat.StopSpeakingText) == "function" then pcall(C_VoiceChat.StopSpeakingText) end
    local ok = pcall(C_VoiceChat.SpeakText, voiceID, text, rate, volume, false)
    return ok
end
addonData.getSpeechVolume = function()
    if C_TTSSettings and type(C_TTSSettings.GetSpeechVolume) == "function" then
        local ok, volume = pcall(C_TTSSettings.GetSpeechVolume)
        if ok and isReadableValue(volume) and type(volume) == "number" then
            volume = math.max(0, math.min(100, volume))
            MechanicBeaconDB.ttsVolume = volume
            return volume
        end
    end
    return math.max(0, math.min(100, tonumber(MechanicBeaconDB.ttsVolume) or 100))
end
addonData.makeSpokenCallout = function(text)
    if not isReadableString(text) then return "" end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%c]", " "):gsub("%s+", " ")
    if text == "PULL!" then return "Pull!" end
    local pullSeconds = text:match("^Pull in (%d+)$")
    if pullSeconds then return "Pull in " .. pullSeconds .. "." end
    local boss, spell = text:match("^INTERRUPT NOW:%s*(.-)%s+—%s*(.-)%s*%([^)]*%)$")
    if not boss then boss, spell = text:match("^INTERRUPT NOW:%s*(.-)%s+—%s*(.+)$") end
    if boss and spell then
        return "Interrupt now."
    end
    if text:match("^TANK ALERT:") then
        return "Use a defensive now."
    end
    if text:match("^RAID ALERT:") then return "Your health is low. Use a defensive." end
    local estimateSeconds = text:match("may cast.-in about (%d+) seconds")
    if estimateSeconds then return "Prepare for the next cast in " .. estimateSeconds .. " seconds." end
    if text:find("no reliable position or counter", 1, true) then return "No confirmed response; watch the cast and follow the raid leader." end
    if text:find("branch effect is unconfirmed", 1, true) then return "Watch the branch stacks; response is unconfirmed." end
    if text:find("smaller Foglurkers", 1, true) then return "Kill them or have the off-tank pick them up." end
    local _, body = text:match("^([^:]+):%s*(.+)$")
    local starters = {
        "only the main tank", "if you are marked", "if it blooms", "assigned whelp tanks", "marked player", "the affected player",
        "the free tank", "the off-tank", "a tank", "main tank", "off-tank", "free tank", "physical attackers",
        "melee players", "everyone", "healers", "ranged", "melee", "tanks", "tank", "others", "if marked",
        "do not", "don't", "never", "follow", "take", "move", "run", "step", "sidestep", "walk", "spread",
        "stay", "stand", "keep", "leave", "turn", "face", "dispel", "decurse", "swap", "interrupt", "pick",
        "kill", "break", "switch", "avoid", "use", "save", "prepare", "watch", "expect", "gather", "assign",
        "focus", "top", "burn", "clear", "kite", "hold", "drag", "put", "quickly", "slow", "cure", "plan", "start",
        "be beyond", "be ready", "pull", "raid",
    }
    local chosen
    for sentence in (body or text):gmatch("[^%.!?]+") do
        for clause in sentence:gmatch("[^;,]+") do
            clause = clause:match("^%s*(.-)%s*$") or ""
            local lowered = clause:lower()
            for _, starter in ipairs(starters) do
                if lowered:sub(1, #starter) == starter then
                    local nextChar = lowered:sub(#starter + 1, #starter + 1)
                    if nextChar == "" or nextChar:match("[%s,:;%-]") then
                        chosen = clause
                        break
                    end
                end
            end
            if chosen then break end
        end
        if chosen then break end
    end
    if not chosen then return nil end
    chosen = chosen:gsub("%s*%([^)]*%)", ""):gsub("%s+", " "):match("^%s*(.-)%s*$") or chosen
    if #chosen > 150 then
        local shortened = chosen:sub(1, 147):match("^(.*)%s")
        chosen = (shortened or chosen:sub(1, 147)) .. "..."
    end
    return chosen
end
addonData.playVEMClip = function(text)
    if not isReadableString(text) or type(PlaySoundFile) ~= "function" then return false end
    local lower = text:lower()
    -- VEM has no clip that identifies both sides of a moving breath lane.
    -- Let Windows TTS speak the directional instruction instead of a vague clip.
    if lower:find("either side", 1, true) or lower:find("flank", 1, true) then return false end
    if lower:find("never stand behind", 1, true) or lower:find("do not stand behind", 1, true) then return false end
    local clip
    if lower:find("interrupt", 1, true) or lower:find("kick", 1, true) then clip = "kickcast"
    elseif lower:find("spread", 1, true) then clip = "scatter"
    elseif lower:find("edge", 1, true) then clip = "runtoedge"
    elseif lower:find("center", 1, true) then clip = "leavecenter"
    elseif lower:find("dispel", 1, true) then clip = "dispelnow"
    elseif lower:find("soak", 1, true) then clip = "helpsoak"
    elseif lower:find("swap", 1, true) or lower:find("tank change", 1, true) then clip = "changemt"
    elseif lower:find("defensive", 1, true) or lower:find("mitigate", 1, true) then clip = "defensive"
    elseif lower:find("frontal", 1, true) or lower:find("cone", 1, true) then return false
    elseif lower:find("stand behind", 1, true) or lower:find("move behind", 1, true) then clip = "behindboss"
    elseif lower:find("stack", 1, true) then clip = "stackhigh"
    elseif lower:find("targeting you", 1, true) or lower:find("target you", 1, true) then clip = "targetyou"
    elseif lower:find("fear protection", 1, true) or lower:find("fear ward", 1, true) or lower:find("tremor totem", 1, true) then return false
    elseif lower:find("heal all", 1, true) or lower:find("heal the raid", 1, true) then clip = "healall"
    elseif lower:find("run out", 1, true) or lower:find("move out", 1, true) or lower:find("step out", 1, true) then clip = "runout"
    elseif lower:find("run", 1, true) or lower:find("move", 1, true) or lower:find("leave", 1, true) or lower:find("step", 1, true) then clip = "runaway" end
    if not clip then return false end
    local path = "Interface\\AddOns\\DBM-VPVEM\\" .. clip .. ".ogg"
    local ok, willPlay = pcall(PlaySoundFile, path, "Master")
    return ok and willPlay == true
end
addonData.speakCallout = function(text)
    local concise = addonData.makeSpokenCallout(text)
    if not concise then return nil end
    if MechanicBeaconDB.vemVoiceEnabled and addonData.playVEMClip(concise) then return "VEM" end
    return addonData.sayText(concise) and "Windows" or nil
end
applyTheme()
applyFont()

local function currentContentName()
    local inside, instanceType = IsInInstance()
    if inside and (instanceType == "party" or instanceType == "raid") then
        local name = GetInstanceInfo()
        if name and name ~= "" then
            MechanicBeaconDB.knownInstances[name] = true
            return name
        end
    end
    for index = 1, 5 do
        local ok, sender = pcall(UnitName, "boss" .. index)
        if ok and isReadableString(sender) then
            local normalizedSender = string.lower(sender)
            for bossName, instanceName in pairs(addonData.raidProfileInstances) do
                if instanceName == "World Bosses" and normalizedSender:find(string.lower(bossName), 1, true) then
                    MechanicBeaconDB.knownInstances[instanceName] = true
                    return instanceName
                end
            end
        end
    end
    return nil
end
local function currentContentMuted()
    local name = currentContentName()
    return name and MechanicBeaconDB.mutedInstances[name] == true
end

local function hideAlert()
    if addon.hideTimer then
        addon.hideTimer:Cancel()
        addon.hideTimer = nil
    end
    addon:Hide()
    if addonData.stageCalloutButton then addonData.stageCalloutButton:Hide() end
end

local function alert(text, forcePreview, suppressDuplicateEffects)
    if not forcePreview and (not MechanicBeaconDB.enabled or currentContentMuted()) then return end
    message:SetText(text)
    addonData.lastAlertText = isReadableString(text) and text or nil
    addon:Show()
    if addonData.refreshStageCalloutButton then addonData.refreshStageCalloutButton() end
    if addon.hideTimer then addon.hideTimer:Cancel() end
    addon.hideTimer = C_Timer.NewTimer(MechanicBeaconDB.duration, function()
        addon.hideTimer = nil
        addon:Hide()
    end)
    if not suppressDuplicateEffects and MechanicBeaconDB.raidWarning and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo.RAID_WARNING)
    end
    if not suppressDuplicateEffects and (MechanicBeaconDB.sound or forcePreview) then
        playAlertSound()
    end
    if MechanicBeaconDB.voiceCallouts and addonData.speakCallout then addonData.speakCallout(text) end
end

local pullCountdownTimer
local pullCountdownSerial = 0
local function stopPullCountdown(showNotice)
    pullCountdownSerial = pullCountdownSerial + 1
    if pullCountdownTimer then pullCountdownTimer:Cancel(); pullCountdownTimer = nil end
    if showNotice then alert("Pull countdown cancelled") end
end
local function tickPullCountdown(serial, seconds)
    if serial ~= pullCountdownSerial then return end
    if seconds <= 0 then
        pullCountdownTimer = nil
        alert("PULL!")
        return
    end
    if seconds == 10 or seconds <= 5 then alert("Pull in " .. seconds) end
    pullCountdownTimer = C_Timer.NewTimer(1, function() tickPullCountdown(serial, seconds - 1) end)
end
local function startPullCountdown(seconds)
    stopPullCountdown(false)
    pullCountdownSerial = pullCountdownSerial + 1
    tickPullCountdown(pullCountdownSerial, seconds)
end
local function learnedScheduleCount()
    if type(MechanicBeaconDB.learned) ~= "table" then MechanicBeaconDB.learned = {} end
    local count = 0
    for _, schedule in pairs(MechanicBeaconDB.learned) do
        if type(schedule) == "table" and (tonumber(schedule.observations) or tonumber(schedule.samples) or 0) > 0 then count = count + 1 end
    end
    return count
end

local lastAutoLogAttempt = -100
addonData.tryAutoEnableCombatLog = function()
    if not MechanicBeaconDB.autoCombatLog then return end
    local inside, instanceType = IsInInstance()
    if not inside or (instanceType ~= "party" and instanceType ~= "raid") then return end
    local now = GetTime()
    if now - lastAutoLogAttempt < 12 then return end
    lastAutoLogAttempt = now
    local loggingState
    if C_ChatInfo and type(C_ChatInfo.IsLoggingCombat) == "function" then
        local ok, enabled = pcall(C_ChatInfo.IsLoggingCombat)
        if ok then loggingState = enabled end
    end
    if loggingState == true then
        if addonData.autoLogStatusText then addonData.autoLogStatusText:SetText("Combat logging is already enabled.") end
        return
    end
    if type(LoggingCombat) ~= "function" then
        if addonData.autoLogStatusText then addonData.autoLogStatusText:SetText("This client exposes no logging API. Type /combatlog before a fight.") end
        return
    end
    local ok, enabled = pcall(LoggingCombat, true)
    if ok and enabled == true then
        if addonData.autoLogStatusText then addonData.autoLogStatusText:SetText("Combat logging enabled for this session.") end
        alert("Combat logging enabled")
    elseif addonData.autoLogStatusText then
        addonData.autoLogStatusText:SetText("Logging status unavailable or rate-limited. Wait 10 seconds, then use /combatlog.")
    end
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
addon:RegisterEvent("PLAYER_ENTERING_WORLD")
addon:RegisterEvent("ZONE_CHANGED_NEW_AREA")

addon:RegisterEvent("ENCOUNTER_START")
addon:RegisterEvent("ENCOUNTER_END")
addon:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
addon:RegisterEvent("CHAT_MSG_MONSTER_YELL")
addon:RegisterEvent("CHAT_MSG_SYSTEM")
pcall(addon.RegisterEvent, addon, "ITEM_DATA_LOAD_RESULT")
pcall(addon.RegisterEvent, addon, "GET_ITEM_INFO_RECEIVED")
if not pcall(addon.RegisterEvent, addon, "ENCOUNTER_LOOT_RECEIVED") then
    pcall(addon.RegisterEvent, addon, "CHAT_MSG_LOOT")
end
addonData.castStopEvents = {
    UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true, UNIT_SPELLCAST_SUCCEEDED = true,
}
for _, eventName in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START" }) do
    pcall(addon.RegisterEvent, addon, eventName)
end
for eventName in pairs(addonData.castStopEvents) do
    pcall(addon.RegisterEvent, addon, eventName)
end
pcall(addon.RegisterUnitEvent, addon, "UNIT_HEALTH", "boss1", "boss2", "boss3", "boss4", "boss5")
pcall(addon.RegisterUnitEvent, addon, "UNIT_TARGET", "boss1", "boss2", "boss3", "boss4", "boss5")
addonData.chatMechanicCandidates = {}
do
    local nonSpellNoteNames = {
        ["Encounter plan"] = true, ["Guide status"] = true, ["Shared health"] = true,
        ["Marked tank"] = true, ["Two commanders"] = true, ["Final burn"] = true,
        ["Foglurkers"] = true, ["Battalion recap"] = true, ["Opening positions"] = true,
        ["Commander handoff"] = true, ["Troops"] = true, ["Second turn"] = true,
    }
    for bossName, abilities in pairs(addonData.raidProfiles) do
        for mechanicName, noteText in pairs(abilities) do
            if not nonSpellNoteNames[mechanicName] then
                table.insert(addonData.chatMechanicCandidates, {
                    boss = bossName,
                    mechanic = mechanicName,
                    normalized = string.lower(mechanicName),
                    note = noteText,
                })
            end
        end
    end
end
table.sort(addonData.chatMechanicCandidates, function(a, b) return #a.normalized > #b.normalized end)
local function bossProfileForSender(sender)
    if not isReadableString(sender) then return nil end
    local normalizedSender = sender:lower()
    if normalizedSender == "" then return nil end
    for alias, bossName in pairs(addonData.raidBossAliases) do
        if string.find(normalizedSender, alias, 1, true) then return bossName end
    end
    local bestName, bestLength
    for bossName in pairs(addonData.raidProfiles) do
        local normalizedBoss = string.lower(bossName)
        if string.find(normalizedSender, normalizedBoss, 1, true) and (not bestLength or #normalizedBoss > bestLength) then
            bestName, bestLength = bossName, #normalizedBoss
        end
    end
    return bestName
end
addonData.publishedChaseLoot = {
    ["Onyxia"] = "Black Court Bindings",
    ["Bandalar, Summit Guardian"] = "Starbreaker Gauntlets",
    ["Ancient of Decay"] = "Cord of Ancient Burden",
    ["Time-Lost Battalion"] = "Astraea's Promise",
    ["Sylvestris Dusksong"] = "Kindred Bands",
    ["Old Gloomlurker"] = "Boots of Hidden Tracks",
    ["Gharalis the Abyssal"] = "Gharalis' Nightmare",
    ["Kathris the Haunted"] = "Shackles of Lost Sisters",
    ["Anara Chillwind"] = "Convergence Plate",
    ["Elder Minderel"] = "Blackthorne Boots",
    ["Tracker Stillwind"] = "Stillwind's Bindings",
    ["Council of Thorns"] = "Ring of Root and Star",
    ["Nythus the Dreambound"] = "Dream Prison Shackles",
    ["The Wild King"] = "Thaloruun, Crown of the Wild King",
    ["Chillhowl"] = "Chillhowl's Dominion",
    ["Elder Tangleclaw"] = "Warbelt of the Wildlord",
    ["Khalith the Dreadspinner"] = "Broodweaver's Sabatons",
    ["Well of Sorrow"] = "Leggings of Overwhelming Power",
    ["Amethrax"] = "Vambraces of Echoing Stone",
}
addonData.activeLootItemsThisPull = {}
local function recordEncounterLoot(encounterID, itemID, itemLink, quantity)
    local lootHistory = ensureSavedTable("lootHistory")
    if not addonData.activeLootBoss or not isReadableValue(encounterID) or not isReadableValue(itemID) then return end
    if addonData.activeLootEncounterID and encounterID ~= addonData.activeLootEncounterID then return end
    if type(itemID) ~= "number" then return end
    local bossLog = lootHistory[addonData.activeLootBoss]
    if type(bossLog) ~= "table" then bossLog = { kills = 0, items = {} }; lootHistory[addonData.activeLootBoss] = bossLog end
    bossLog.items = type(bossLog.items) == "table" and bossLog.items or {}
    local itemKey = tostring(itemID)
    local item = bossLog.items[itemKey]
    if type(item) ~= "table" then item = { itemID = itemID, drops = 0 }; bossLog.items[itemKey] = item end
    item.itemID = itemID
    item.link = isReadableString(itemLink) and itemLink or item.link
    item.drops = (tonumber(item.drops) or 0) + (isReadableValue(quantity) and tonumber(quantity) or 1)
    addonData.activeLootItemsThisPull[itemKey] = true
end
addonData.lootRollSession = { active = false, item = "", rolls = {} }
local function mechanicNoteFromBossMessage(text, sender)
    local normalizedText = string.lower(tostring(text or ""))
    local senderBoss = bossProfileForSender(sender)
    for phrase, target in pairs(addonData.chatPhraseAliases) do
        if string.find(normalizedText, phrase, 1, true) and (not senderBoss or senderBoss == target[1]) then
            return addonData.raidProfiles[target[1]] and addonData.raidProfiles[target[1]][target[2]]
        end
    end
    local matches = {}
    for _, candidate in ipairs(addonData.chatMechanicCandidates) do
        if string.find(normalizedText, candidate.normalized, 1, true) then
            if senderBoss == candidate.boss then return candidate.note end
            if not senderBoss then table.insert(matches, candidate) end
        end
    end
    if #matches == 1 then return matches[1].note end
    return nil
end
local function readableSpellName(spellID)
    if not isReadableValue(spellID) or type(spellID) ~= "number" then return nil end
    if C_Spell and type(C_Spell.GetSpellName) == "function" then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and isReadableString(name) then return name end
    end
    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and isReadableString(name) then return name end
    end
    return nil
end
local function isDungeonInterruptUnit(unit)
    if not isReadableString(unit) then return false end
    if unit:match("^boss[1-5]$") then return true end
    local isNameplate = unit:match("^nameplate%d+$") ~= nil
    if not isNameplate and unit ~= "target" and unit ~= "focus" and unit ~= "mouseover" then return false end
    local inside, instanceType = IsInInstance()
    if not inside or (instanceType ~= "party" and instanceType ~= "raid") then return false end
    if type(UnitCanAttack) ~= "function" then return false end
    local ok, canAttack = pcall(UnitCanAttack, "player", unit)
    return ok and isReadableValue(canAttack) and canAttack == true
end
local function alertForEncounterCast(unit, spellID, event)
    if (not MechanicBeaconDB.castStarts and not MechanicBeaconDB.interruptAlerts) or not isReadableString(unit) then return end
    local isBossUnit = unit:match("^boss[1-5]$") ~= nil
    if not isBossUnit and (not MechanicBeaconDB.interruptAlerts or not isDungeonInterruptUnit(unit)) then return end
    local ok, sender = pcall(UnitName, unit)
    if not ok or not isReadableString(sender) then return end
    local spellName = readableSpellName(spellID)
    if MechanicBeaconDB.castStarts and isBossUnit then
        local spellEntries = isReadableValue(spellID) and type(spellID) == "number" and addonData.standaloneSpellCallouts[spellID]
        local senderBoss = bossProfileForSender(sender)
        local note = type(spellEntries) == "table" and senderBoss and spellEntries[senderBoss]
        if not note and spellName then note = mechanicNoteFromBossMessage(spellName, sender) end
        if note then
            addonData.lastStandaloneSpellAlerts = addonData.lastStandaloneSpellAlerts or {}
            local alertKey = string.lower(sender) .. ":" .. tostring(spellID)
            local now = GetTime()
            local previous = addonData.lastStandaloneSpellAlerts[alertKey]
            if not previous or now - previous > 2.5 then
                addonData.lastStandaloneSpellAlerts[alertKey] = now
                alert(note)
            end
        end
    end
    if not spellName then return end
    if MechanicBeaconDB.interruptAlerts then
        local interruptible
        local remainingSeconds
        if activeCastUnit == unit then interruptible = activeCastInterruptible end
        if activeCastUnit == unit and type(activeCastEnd) == "number" then
            remainingSeconds = math.max(0, activeCastEnd - GetTime())
        end
        if interruptible == nil then
            local isChannel = event == "UNIT_SPELLCAST_CHANNEL_START"
            local query = isChannel and UnitChannelInfo or UnitCastingInfo
            if type(query) ~= "function" then query = UnitChannelInfo end
            if type(query) == "function" then
                local ok, castName, castText, texture, startMS, endMS, isTradeSkill, castID, notInterruptible
                if query == UnitChannelInfo then
                    ok, castName, castText, texture, startMS, endMS, isTradeSkill, notInterruptible = pcall(query, unit)
                else
                    ok, castName, castText, texture, startMS, endMS, isTradeSkill, castID, notInterruptible = pcall(query, unit)
                end
                if ok and isReadableValue(notInterruptible) then interruptible = not notInterruptible end
                if ok and isReadableValue(endMS) and type(endMS) == "number" then
                    remainingSeconds = math.max(0, (endMS - GetTime() * 1000) / 1000)
                end
            end
        end
        if interruptible == true then
            addonData.lastInterruptAlerts = addonData.lastInterruptAlerts or {}
            local alertKey = string.lower(sender) .. ":" .. string.lower(spellName)
            local now = GetTime()
            local previous = addonData.lastInterruptAlerts[alertKey]
            if not previous or now - previous > 0.75 then
                addonData.lastInterruptAlerts[alertKey] = now
                local callout = "INTERRUPT NOW: " .. sender .. " — " .. spellName
                if type(remainingSeconds) == "number" then callout = callout .. string.format(" (%.1fs left)", remainingSeconds) end
                alert(callout)
            end
        end
    end
end
local function updateBossCastBar(unit, event)
    if not MechanicBeaconDB.enabled or currentContentMuted() or not MechanicBeaconDB.castBar or not isReadableString(unit) or not unit:match("^boss[1-5]$") then return end
    if event ~= "UNIT_SPELLCAST_START" and event ~= "UNIT_SPELLCAST_CHANNEL_START" then
        if activeCastUnit == unit then
            clearActiveCast()
        end
        return
    end
    local query = event == "UNIT_SPELLCAST_CHANNEL_START" and UnitChannelInfo or UnitCastingInfo
    if type(query) ~= "function" then return end
    local ok, name, _, _, startMS, endMS, _, notInterruptible
    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        ok, name, _, _, startMS, endMS, _, notInterruptible = pcall(query, unit)
    else
        ok, name, _, _, startMS, endMS, _, _, notInterruptible = pcall(query, unit)
    end
    if not ok or not isReadableString(name)
        or not isReadableValue(startMS) or type(startMS) ~= "number"
        or not isReadableValue(endMS) or type(endMS) ~= "number" then
        return
    end
    local duration = (endMS - startMS) / 1000
    if duration <= 0 or duration > 120 then return end
    activeCastUnit, activeCastDuration, activeCastEnd = unit, duration, endMS / 1000
    activeCastInterruptible = isReadableValue(notInterruptible) and not notInterruptible
    local okName, bossName = pcall(UnitName, unit)
    castBarText:SetText((okName and isReadableString(bossName) and bossName or "Boss") .. "  ·  " .. name .. (activeCastInterruptible and "  ·  INTERRUPTIBLE" or ""))
    castBar:SetValue(1 - math.max(0, activeCastEnd - GetTime()) / duration)
    castBarTimer:SetText(string.format("%.1f", math.max(0, activeCastEnd - GetTime())))
    castBarWrap:Show()
end
addonData.lastObservedCastAt, addonData.predictionTimers = {}, {}
addonData.encounterSerial = 0
local function clearPredictionTimers()
    for key, timer in pairs(addonData.predictionTimers) do
        if timer then timer:Cancel() end
        addonData.predictionTimers[key] = nil
    end
end
local function learnCastTiming(bossName, spellID, spellName)
    if type(MechanicBeaconDB.learned) ~= "table" then MechanicBeaconDB.learned = {} end
    if not bossName or not isReadableValue(spellID) or type(spellID) ~= "number" then return end
    local now = GetTime()
    local key = bossName .. ":" .. tostring(spellID)
    local previous = addonData.lastObservedCastAt[key]
    addonData.lastObservedCastAt[key] = now
    local profile = MechanicBeaconDB.learned[key]
    if type(profile) ~= "table" then
        profile = { boss = bossName, spell = spellName, spellID = spellID, observations = 0, samples = 0, average = 0 }
        MechanicBeaconDB.learned[key] = profile
    end
    profile.boss, profile.spell, profile.spellID = bossName, spellName, spellID
    profile.observations = math.min((tonumber(profile.observations) or 0) + 1, 10000)
    profile.lastSeen = type(time) == "function" and time() or nil
    if addonData.addLearnedBossChoice then addonData.addLearnedBossChoice(bossName) end
    if addonData.refreshLearnedNotebook then addonData.refreshLearnedNotebook() end
    local priorSamples, priorAverage = tonumber(profile.samples) or 0, tonumber(profile.average) or 0
    if previous then
        local interval = now - previous
        if interval >= 4 and interval <= 300 and (priorSamples == 0 or (interval >= priorAverage * 0.6 and interval <= priorAverage * 1.6)) then
            profile.samples = math.min(priorSamples + 1, 100)
            profile.average = priorSamples == 0 and interval or (priorAverage + (interval - priorAverage) / profile.samples)
        end
    end
    local samples, average = tonumber(profile.samples) or 0, tonumber(profile.average) or 0
    if not MechanicBeaconDB.predict or samples < 2 or average < 4 then return end
    if addonData.predictionTimers[key] then addonData.predictionTimers[key]:Cancel(); addonData.predictionTimers[key] = nil end
    local delay = math.max(0, average - math.max(0, tonumber(MechanicBeaconDB.lead) or 5))
    local serial = addonData.encounterSerial
    addonData.predictionTimers[key] = C_Timer.NewTimer(delay, function()
        addonData.predictionTimers[key] = nil
        if not MechanicBeaconDB.predict or serial ~= addonData.encounterSerial then return end
        local confidence = samples >= 8 and "high" or (samples >= 4 and "medium" or "low")
        local seconds = math.floor(math.min(average, math.max(1, tonumber(MechanicBeaconDB.lead) or 5)) + 0.5)
        alert(string.format(
            "ESTIMATE (%s confidence): %s may cast %s in about %d seconds; based on %d observed intervals.",
            confidence, bossName, spellName or ("spell " .. spellID), seconds, samples))
    end)
end
addonData.bossHealthTriggers = {
    ["Time-Lost Battalion"] = {
        { percent = 45, text = "TIME-LOST BATTALION: about 45% — the next commander is joining. Free tank, pick them up now; keep attacking the current commander until they withdraw." },
    },
    ["Onyxia"] = {
        { percent = 65, text = "ONYXIA: 65% — phase 2 begins. Move out of the center and watch for Deep Breath." },
        { percent = 40, text = "ONYXIA: 40% — phase 3 begins. Spread for the fear and stay clear of floor cracks." },
    },
    ["Elder Tangleclaw"] = {
        { percent = 30, text = "BARROW DEEPS — ELDER TANGLECLAW: 30% — Totemic Resurgence. Prepare for the totems to return together; switch to them quickly." },
    },
    ["The Wild King"] = {
        { percent = 60, text = "HYJAL SUMMIT — THE WILD KING: 60% — phase 2. Wild Spirits begin spawning; handle and kite them away from the group." },
        { percent = 45, text = "HYJAL SUMMIT — THE WILD KING: 45% — Wild Form. Expect overlapping effects from his forms through the rest of the fight." },
    },
}
addonData.thresholdCurves = {}
local function isBelowHealthThreshold(unit, percent)
    if type(UnitHealthPercent) ~= "function" or not C_CurveUtil or not Enum or not Enum.LuaCurveType then return nil end
    local curve = addonData.thresholdCurves[percent]
    if not curve then
        local ok, created = pcall(C_CurveUtil.CreateCurve)
        if not ok or not created then return nil end
        curve = created
        local setupOK = pcall(function()
            curve:SetType(Enum.LuaCurveType.Linear)
            local threshold = percent / 100
            curve:AddPoint(0, 1)
            curve:AddPoint(threshold, 1)
            curve:AddPoint(math.min(threshold + 0.001, 1), 0)
            curve:AddPoint(1, 0)
        end)
        if not setupOK then return nil end
        addonData.thresholdCurves[percent] = curve
    end
    local ok, result = pcall(UnitHealthPercent, unit, true, curve)
    if not ok or not isReadableValue(result) or type(result) ~= "number" then return nil end
    return result > 0.5
end
addonData.healthThresholdsSeen = {}
addonData.bossTargetState = {}
addonData.lastDBMBridgeMessage, addonData.lastDBMBridgeAt = nil, 0
addonData.playerIsAssignedTank = function()
    if type(GetPartyAssignment) == "function" then
        local ok, assigned = pcall(GetPartyAssignment, "MAINTANK", "player")
        if ok and isReadableValue(assigned) and assigned == true then return true end
    end
    if type(UnitGroupRolesAssigned) == "function" then
        local ok, role = pcall(UnitGroupRolesAssigned, "player")
        if ok and isReadableString(role) and role == "TANK" then return true end
    end
    return false
end
addonData.alertForBossTarget = function(unit)
    if not MechanicBeaconDB.enabled or currentContentMuted() or not MechanicBeaconDB.bossTargetAlerts
        or not isReadableString(unit) or not unit:match("^boss[1-5]$") then return end
    local ok, targeted = pcall(UnitIsUnit, unit .. "target", "player")
    if not ok or not isReadableValue(targeted) or type(targeted) ~= "boolean" then return end
    if targeted and addonData.bossTargetState[unit] ~= true then
        addonData.bossTargetState[unit] = true
        -- A tank already knows the boss selected them; avoid a redundant visual and speech alert.
        if addonData.playerIsAssignedTank() then return end
        local nameOK, bossName = pcall(UnitName, unit)
        alert("TANK ALERT: " .. (nameOK and isReadableString(bossName) and bossName or "Boss") .. " is targeting you — prepare to mitigate or move.")
    elseif not targeted then
        addonData.bossTargetState[unit] = false
    end
end
local function resetEncounterState()
    addonData.encounterSerial = addonData.encounterSerial + 1
    clearPredictionTimers()
    addonData.lastObservedCastAt = {}
    addonData.healthThresholdsSeen = {}
    addonData.bossTargetState = {}
    hideAlert()
end
local function alertForBossHealth(unit)
    if (not MechanicBeaconDB.bossHPAlerts and not MechanicBeaconDB.genericBossHPAlerts) or not isReadableString(unit) then return end
    local ok, sender = pcall(UnitName, unit)
    if not ok or not isReadableString(sender) then return end
    if MechanicBeaconDB.genericBossHPAlerts then
        local percent = math.max(10, math.min(90, tonumber(MechanicBeaconDB.genericBossHPPercent) or 20))
        local genericKey = "generic:" .. sender .. ":" .. percent
        if isBelowHealthThreshold(unit, percent) and not addonData.healthThresholdsSeen[genericKey] then
            addonData.healthThresholdsSeen[genericKey] = true
            alert(string.format("RAID ALERT: %s crossed your ~%d%% health threshold.", sender, percent))
        end
    end
    if MechanicBeaconDB.bossHPAlerts then
        local bossName = bossProfileForSender(sender)
        local triggers = bossName and addonData.bossHealthTriggers[bossName]
        for _, trigger in ipairs(triggers or {}) do
            local key = bossName == "Time-Lost Battalion" and (bossName .. ":" .. sender .. ":" .. trigger.percent) or (bossName .. ":" .. trigger.percent)
            local below = isBelowHealthThreshold(unit, trigger.percent)
            if below and not addonData.healthThresholdsSeen[key] then
                addonData.healthThresholdsSeen[key] = true
                alert(trigger.text)
            end
        end
    end
end
addon:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        currentContentName()
        addonData.tryAutoEnableCombatLog()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        addonData.tryAutoEnableCombatLog()
    elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
        local itemID, success = ...
        if isReadableValue(itemID) and addonData.journalItemRequests and addonData.journalItemRequests[itemID] and isReadableValue(success) and success and type(addonData.refreshLootView) == "function" then
            addonData.journalItemRequests[itemID] = true
            addonData.refreshLootView()
        end
    elseif event == "ENCOUNTER_START" then
        local encounterID, encounterName = ...
        addonData.activeLootBoss = bossProfileForSender(encounterName)
        addonData.activeLootEncounterID = isReadableValue(encounterID) and encounterID or nil
        addonData.activeLootItemsThisPull = {}
        resetEncounterState()
        if MechanicBeaconDB.raidPlanAutoStart and addonData.startRaidPlanSchedule then
            addonData.startRaidPlanSchedule(bossProfileForSender(encounterName) or encounterName)
        end
        if MechanicBeaconDB.bossTargetAlerts then
            for index = 1, 5 do addonData.alertForBossTarget("boss" .. index) end
        end
        if MechanicBeaconDB.encounterNotices then alert("Encounter started") end
    elseif event == "ENCOUNTER_END" then
        local encounterID, encounterName, _, _, success = ...
        local lootBoss = addonData.activeLootBoss or bossProfileForSender(encounterName)
        if lootBoss and isReadableValue(success) and success == 1 then
            local lootHistory = ensureSavedTable("lootHistory")
            local bossLog = lootHistory[lootBoss]
            if type(bossLog) ~= "table" then bossLog = { kills = 0, items = {} }; lootHistory[lootBoss] = bossLog end
            bossLog.kills = (tonumber(bossLog.kills) or 0) + 1
            bossLog.items = type(bossLog.items) == "table" and bossLog.items or {}
            for itemKey in pairs(addonData.activeLootItemsThisPull) do
                local item = bossLog.items[itemKey]
                if item then item.pulls = (tonumber(item.pulls) or 0) + 1 end
            end
        end
        if addonData.activeLootEncounterID == encounterID then addonData.activeLootEncounterID = nil end
        if addonData.refreshLootView then addonData.refreshLootView() end
        if MechanicBeaconDB.encounterNotices then
            local resultText = isReadableValue(success) and success == 1 and "defeated" or "ended"
            alert((isReadableString(encounterName) and encounterName or "Encounter") .. " " .. resultText)
        end
        resetEncounterState()
    elseif event == "CHAT_MSG_RAID_BOSS_EMOTE" then
        local text, sender = ...
        if MechanicBeaconDB.emotes then
            local note = mechanicNoteFromBossMessage(text, sender)
            if note then alert(note) end
        end
    elseif event == "CHAT_MSG_MONSTER_YELL" then
        local text, sender = ...
        if MechanicBeaconDB.yells then
            local note = mechanicNoteFromBossMessage(text, sender)
            if note then alert(note) end
        end
    elseif event == "ENCOUNTER_LOOT_RECEIVED" then
        local encounterID, itemID, itemLink, quantity = ...
        recordEncounterLoot(encounterID, itemID, itemLink, quantity)
        if addonData.refreshLootView then addonData.refreshLootView() end
    elseif event == "CHAT_MSG_LOOT" then
        local text = ...
        if isReadableString(text) then
            local itemLink = text:match("(|Hitem:%d+.-|h%[.-%]|h)")
            local itemID = itemLink and tonumber(itemLink:match("|Hitem:(%d+)"))
            if itemID and addonData.activeLootBoss then
                recordEncounterLoot(addonData.activeLootEncounterID, itemID, itemLink, 1)
                if addonData.refreshLootView then addonData.refreshLootView() end
            end
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        if addonData.lootRollSession.active then
            local text = ...
            if isReadableString(text) then
                local playerName, rollValue, rollMin, rollMax = text:match("^(.+) rolls (%d+) %((%d+)%-(%d+)%)$")
                rollValue, rollMin, rollMax = tonumber(rollValue), tonumber(rollMin), tonumber(rollMax)
                if playerName and rollValue and rollMin and rollMax then
                    local prior = addonData.lootRollSession.rolls[playerName]
                    addonData.lootRollSession.rolls[playerName] = { value = rollValue, min = rollMin, max = rollMax, attempts = (prior and prior.attempts or 0) + 1 }
                end
                if addonData.refreshRollView then addonData.refreshRollView() end
            end
        end
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        local unit, _, spellID = ...
        updateBossCastBar(unit, event)
        if isReadableString(unit) and unit:match("^boss[1-5]$") then
            local ok, sender = pcall(UnitName, unit)
            if ok and isReadableString(sender) then
                local bossName = bossProfileForSender(sender) or sender
                local spellName = readableSpellName(spellID)
                learnCastTiming(bossName, spellID, spellName)
            end
        end
        alertForEncounterCast(unit, spellID, event)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        updateBossCastBar(unit, event)
        alertForEncounterCast(unit, spellID, event)
    elseif addonData.castStopEvents[event] then
        local unit = ...
        updateBossCastBar(unit, event)
    elseif event == "UNIT_HEALTH" then
        local unit = ...
        alertForBossHealth(unit)
    elseif event == "UNIT_TARGET" then
        local unit = ...
        addonData.alertForBossTarget(unit)
    end
end)
----------------------------------------------------------------------
-- Settings window
----------------------------------------------------------------------
local function addCheckbox(parent, labelText, x, y, key, onChange, disabled)
    local checkbox = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    checkbox:SetPoint("TOPLEFT", x, y)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", checkbox, "RIGHT", 4, 0)
    label:SetText(labelText)
    checkbox:SetScript("OnShow", function(self) self:SetChecked(MechanicBeaconDB[key]) end)
    checkbox:SetScript("OnClick", function(self)
        MechanicBeaconDB[key] = self:GetChecked() and true or false
        if key == "locked" then addon:EnableMouse(not MechanicBeaconDB.locked) end
        if onChange then onChange(MechanicBeaconDB[key]) end
    end)
    if disabled then
        checkbox:Disable()
        label:SetTextColor(0.58, 0.60, 0.65)
    end
    return checkbox
end

local function addSlider(parent, labelText, x, y, minValue, maxValue, step, key, formatText, onChange, sliderWidth)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(labelText .. ": " .. formatText(MechanicBeaconDB[key]))
    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", x, y - 25)
    slider:SetMinMaxValues(minValue, maxValue)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetWidth(sliderWidth or 220)
    slider.Low:SetText(tostring(minValue))
    slider.High:SetText(tostring(maxValue))
    slider:SetScript("OnShow", function(self)
        local value = tonumber(MechanicBeaconDB[key])
        if not value then value = minValue end
        value = math.max(minValue, math.min(maxValue, value))
        MechanicBeaconDB[key] = value
        self:SetValue(value)
    end)
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        MechanicBeaconDB[key] = value
        label:SetText(labelText .. ": " .. formatText(value))
        if onChange then onChange(value) end
    end)
    return slider
end

local options = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
options.name = "Beer And Pretzels"
options:SetSize(620, 760)
options:SetPoint("CENTER")
options:SetScale(MechanicBeaconDB.settingsScale)
options:SetClampedToScreen(true)
options:SetFrameStrata("DIALOG")
options:SetBackdrop(tooltipBackdrop(14))
options:SetBackdropColor(0.065, 0.034, 0.016, 0.99)
options:SetBackdropBorderColor(0.78, 0.43, 0.14, 1)
local pretzelWatermark = options:CreateTexture(nil, "BACKGROUND")
pretzelWatermark:SetTexture("Interface\\AddOns\\BeerAndPretzels\\PretzelWatermark")
pretzelWatermark:SetSize(430, 430)
pretzelWatermark:SetPoint("CENTER", options, "CENTER", 0, -18)
pretzelWatermark:SetAlpha(MechanicBeaconDB.watermarkOpacity / 100)
if not MechanicBeaconDB.watermarkEnabled then pretzelWatermark:Hide() end
options:SetMovable(true)
options:EnableMouse(true)
options:RegisterForDrag("LeftButton")
options:SetScript("OnDragStart", function(self) self:StartMoving() end)
options:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
local closeOptionsButton = CreateFrame("Button", nil, options, "UIPanelCloseButton")
closeOptionsButton:SetPoint("TOPRIGHT", options, "TOPRIGHT", -4, -4)
local title = options:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
options.brandMark = options:CreateTexture(nil, "ARTWORK")
options.brandMark:SetTexture("Interface\\AddOns\\BeerAndPretzels\\PretzelWatermark")
options.brandMark:SetSize(40, 40)
options.brandMark:SetPoint("TOPLEFT", 18, -10)
options.brandMark:SetAlpha(0.88)
title:SetPoint("TOPLEFT", options.brandMark, "TOPRIGHT", 6, -3)
title:SetText("BEER AND PRETZELS")
title:SetTextColor(1, 0.72, 0.34)
options.titleText = title
local intro = options:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
intro:SetText("TAVERN-GRADE RAID TOOLS  ·  NOTES, CALLOUTS, LOOT & ROLLS")
intro:SetWidth(580)
intro:SetTextColor(0.92, 0.82, 0.66)
options.headerRule = options:CreateTexture(nil, "ARTWORK")
options.headerRule:SetTexture("Interface\\Buttons\\WHITE8X8")
options.headerRule:SetVertexColor(0.62, 0.37, 0.13, 0.88)
options.headerRule:SetPoint("TOPLEFT", 18, -87)
options.headerRule:SetPoint("TOPRIGHT", -18, -87)
options.headerRule:SetHeight(1)

local alertPanel = CreateFrame("Frame", nil, options, "BackdropTemplate")
alertPanel:SetPoint("TOPLEFT", 18, -90)
alertPanel:SetSize(270, 358)
alertPanel:SetBackdrop(tooltipBackdrop(12))
alertPanel:SetBackdropColor(0.14, 0.082, 0.035, 0.84)
alertPanel:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
alertPanel.tavernCard = true
local alertTitle = alertPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
alertTitle:SetPoint("TOPLEFT", 16, -14)
alertTitle:SetText("ALERTS")
alertTitle:SetTextColor(1, 0.72, 0.34)
addonData.addTavernHeader(alertPanel, alertTitle)
addCheckbox(alertPanel, "Enable alerts", 10, -40, "enabled")
addCheckbox(alertPanel, "Play alert sound", 10, -69, "sound")
addCheckbox(alertPanel, "Boss yell callouts", 10, -98, "yells")
addCheckbox(alertPanel, "Boss emote callouts", 10, -127, "emotes")
addCheckbox(alertPanel, "Show raid notice", 10, -156, "raidWarning")
addCheckbox(alertPanel, "Readable boss cast alerts", 10, -185, "castStarts")
addCheckbox(alertPanel, "Boss HP threshold alerts", 10, -214, "bossHPAlerts")
local companionInfo = alertPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
companionInfo:SetPoint("TOPLEFT", 16, -252)
companionInfo:SetWidth(245)
companionInfo:SetJustifyH("LEFT")
companionInfo:SetWordWrap(true)
companionInfo:SetText("Fixed thresholds: Onyxia 65/40%, Elder Tangleclaw 30%, The Wild King 60/45%.")
local pullTimerLabel = alertPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
pullTimerLabel:SetPoint("TOPLEFT", 16, -292)
pullTimerLabel:SetText("LOCAL PULL TIMER")
local pullTenButton = CreateFrame("Button", nil, alertPanel, "UIPanelButtonTemplate")
pullTenButton:SetSize(76, 24)
pullTenButton:SetPoint("TOPLEFT", 16, -314)
pullTenButton:SetText("Pull 10")
pullTenButton:SetScript("OnClick", function() startPullCountdown(10) end)
local pullFiveButton = CreateFrame("Button", nil, alertPanel, "UIPanelButtonTemplate")
pullFiveButton:SetSize(70, 24)
pullFiveButton:SetPoint("LEFT", pullTenButton, "RIGHT", 5, 0)
pullFiveButton:SetText("Pull 5")
pullFiveButton:SetScript("OnClick", function() startPullCountdown(5) end)
local pullCancelButton = CreateFrame("Button", nil, alertPanel, "UIPanelButtonTemplate")
pullCancelButton:SetSize(72, 24)
pullCancelButton:SetPoint("LEFT", pullFiveButton, "RIGHT", 5, 0)
pullCancelButton:SetText("Cancel")
pullCancelButton:SetScript("OnClick", function() stopPullCountdown(true) end)

local visualPanel = CreateFrame("Frame", nil, options, "BackdropTemplate")
visualPanel:SetPoint("TOPLEFT", alertPanel, "TOPRIGHT", 12, 0)
visualPanel:SetSize(270, 358)
visualPanel:SetBackdrop(tooltipBackdrop(12))
visualPanel:SetBackdropColor(0.14, 0.082, 0.035, 0.84)
visualPanel:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
visualPanel.tavernCard = true
local visualTitle = visualPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
visualTitle:SetPoint("TOPLEFT", 16, -14)
visualTitle:SetText("DISPLAY")
visualTitle:SetTextColor(1, 0.72, 0.34)
addonData.addTavernHeader(visualPanel, visualTitle)
addSlider(visualPanel, "Alert duration (sec)", 16, -48, 2, 12, 1, "duration", function(v) return tostring(v) end)
addSlider(visualPanel, "Forecast lead (sec)", 16, -116, 2, 15, 1, "lead", function(v) return tostring(v) end)
addSlider(visualPanel, "Text size", 16, -184, 14, 36, 1, "fontSize", function(v) return tostring(v) end, function(v)
    MechanicBeaconDB.fontSize = v; applyFont()
end)
local castBarPreviewButton = CreateFrame("Button", nil, visualPanel, "UIPanelButtonTemplate")
castBarPreviewButton:SetSize(220, 28)
castBarPreviewButton:SetPoint("TOPLEFT", 16, -252)
castBarPreviewButton:SetText("Preview boss cast bar")
castBarPreviewButton:SetScript("OnClick", function()
    activeCastUnit = "preview"
    activeCastDuration = 4
    activeCastEnd = GetTime() + activeCastDuration
    activeCastInterruptible = true
    castBarText:SetText("PREVIEW  ·  Example Boss  ·  Example Cast  ·  INTERRUPTIBLE")
    castBar:SetStatusBarColor(0.95, 0.62, 0.12, 1)
    castBar:SetValue(0)
    castBarTimer:SetText("4.0")
    castBarWrap:Show()
end)
addCheckbox(visualPanel, "Lock cast bar position", 12, -292, "castBarLocked", function(locked)
    castBarWrap:SetMovable(not locked)
    castBarWrap:EnableMouse(not locked)
end)

local controlsPanel = CreateFrame("Frame", nil, options, "BackdropTemplate")
controlsPanel:SetPoint("TOPLEFT", 18, -462)
controlsPanel:SetSize(564, 240)
controlsPanel:SetBackdrop(tooltipBackdrop(12))
controlsPanel:SetBackdropColor(0.14, 0.082, 0.035, 0.84)
controlsPanel:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
controlsPanel.tavernCard = true
local controlsTitle = controlsPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
controlsTitle:SetPoint("TOPLEFT", 16, -12)
controlsTitle:SetText("ALERT PANEL & LEARNING")
controlsTitle:SetTextColor(1, 0.72, 0.34)
addonData.addTavernHeader(controlsPanel, controlsTitle)
addSlider(controlsPanel, "Alert width", 16, -38, 320, 600, 20, "alertWidth", function(v) return tostring(v) end, function() applyAlertDimensions() end, 220)
addSlider(controlsPanel, "Alert height", 16, -108, 70, 200, 10, "alertHeight", function(v) return tostring(v) end, function() applyAlertDimensions() end, 220)

local testButton = CreateFrame("Button", nil, controlsPanel, "UIPanelButtonTemplate")
testButton:SetSize(122, 26)
testButton:SetPoint("TOPLEFT", 286, -34)
testButton:SetText("Preview alert")
testButton:SetScript("OnClick", function()
	alert("PREVIEW — spread away from the marked player", true)
end)
local resetButton = CreateFrame("Button", nil, controlsPanel, "UIPanelButtonTemplate")
resetButton:SetSize(126, 26)
resetButton:SetPoint("LEFT", testButton, "RIGHT", 12, 0)
resetButton:SetText("Reset positions")
resetButton:SetScript("OnClick", function()
    MechanicBeaconDB.anchorX, MechanicBeaconDB.anchorY = 0, -150
    addon:ClearAllPoints()
    addon:SetPoint("TOP", UIParent, "TOP", 0, -150)
    MechanicBeaconDB.castBarX, MechanicBeaconDB.castBarY = defaultCastBarX, defaultCastBarY
    castBarWrap:ClearAllPoints()
    castBarWrap:SetPoint("CENTER", UIParent, "CENTER", defaultCastBarX, defaultCastBarY)
    if addonData.raidMarkBar and not (InCombatLockdown and InCombatLockdown()) then
        MechanicBeaconDB.raidMarkBarX, MechanicBeaconDB.raidMarkBarY = 0, -170
        addonData.raidMarkBar:ClearAllPoints()
        addonData.raidMarkBar:SetPoint("TOP", UIParent, "TOP", 0, -170)
    end
end)
addCheckbox(controlsPanel, "Show boss cast bar", 286, -68, "castBar", function(enabled)
    if not enabled then
        clearActiveCast()
    end
end)
addCheckbox(controlsPanel, "Click alert to stage raid chat", 286, -96, "stageRaidChat", function()
    addonData.refreshStageCalloutButton()
end)
addonData.quickVoiceCheck = addCheckbox(controlsPanel, "Speak callouts aloud", 286, -124, "voiceCallouts")
local alertSoundPreview = CreateFrame("Button", nil, controlsPanel, "UIPanelButtonTemplate")
alertSoundPreview:SetSize(122, 26)
alertSoundPreview:SetPoint("TOPLEFT", 16, -166)
alertSoundPreview:SetText("Preview sound")
local alertSoundPreviewStatus = controlsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
alertSoundPreviewStatus:SetPoint("LEFT", alertSoundPreview, "RIGHT", 10, 0)
alertSoundPreviewStatus:SetWidth(128)
alertSoundPreviewStatus:SetJustifyH("LEFT")
alertSoundPreviewStatus:SetText("Test the selected alert sound")
alertSoundPreview:SetScript("OnClick", function()
    local played = playAlertSound()
    alertSoundPreviewStatus:SetText(played and "Selected sound played" or "Sound unavailable; check sound settings")
end)
local timingDataLabel = controlsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
timingDataLabel:SetPoint("TOPLEFT", 16, -198)
timingDataLabel:SetWidth(258)
timingDataLabel:SetWordWrap(true)
timingDataLabel:SetText("Saved cast profiles: " .. learnedScheduleCount() .. " — repeats build estimates")
timingDataLabel:SetTextColor(0.62, 0.64, 0.68)
timingDataLabel:SetScript("OnShow", function(self)
    self:SetText("Saved cast profiles: " .. learnedScheduleCount() .. " — repeats build estimates")
end)
do
local companionCard = CreateFrame("Frame", nil, controlsPanel, "BackdropTemplate")
companionCard:SetPoint("TOPLEFT", 286, -158)
companionCard:SetSize(262, 82)
companionCard:SetBackdrop(tooltipBackdrop(8))
companionCard:SetBackdropColor(0.075, 0.12, 0.105, 0.92)
companionCard:SetBackdropBorderColor(0.24, 0.58, 0.43, 0.95)
companionCard.tavernCard = true
local companionTitle = companionCard:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
companionTitle:SetPoint("TOPLEFT", 10, -8)
companionTitle:SetText("MIT LICENSED  ·  ADDON + COMPANION")
companionTitle:SetTextColor(0.52, 0.94, 0.76)
local companionDetails = companionCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
companionDetails:SetPoint("TOPLEFT", 10, -24)
companionDetails:SetWidth(242)
companionDetails:SetJustifyH("LEFT")
companionDetails:SetWordWrap(true)
companionDetails:SetText("More combat-log alerts, voice and fight summaries.\nOptional OCR and DBM/BigWigs support.")
local companionLinkButton = CreateFrame("Button", nil, companionCard, "UIPanelButtonTemplate")
companionLinkButton:SetSize(238, 20)
companionLinkButton:SetPoint("BOTTOM", companionCard, "BOTTOM", 0, 4)
companionLinkButton:SetFrameLevel(companionCard:GetFrameLevel() + 2)
companionLinkButton:SetText("OPEN COMPANION GITHUB")
local companionLinkPopup = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
companionLinkPopup:SetSize(430, 142)
companionLinkPopup:SetPoint("CENTER")
companionLinkPopup:SetFrameStrata("DIALOG")
companionLinkPopup:SetFrameLevel(options:GetFrameLevel() + 100)
companionLinkPopup:SetBackdrop(tooltipBackdrop(12))
companionLinkPopup:SetBackdropColor(0.055, 0.032, 0.018, 0.99)
companionLinkPopup:SetBackdropBorderColor(0.78, 0.43, 0.14, 1)
companionLinkPopup:EnableMouse(true)
companionLinkPopup:SetMovable(true)
companionLinkPopup:RegisterForDrag("LeftButton")
companionLinkPopup:SetScript("OnDragStart", function(self) self:StartMoving() end)
companionLinkPopup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
local companionPopupTitle = companionLinkPopup:CreateFontString(nil, "ARTWORK", "GameFontNormal")
companionPopupTitle:SetPoint("TOPLEFT", 16, -14)
companionPopupTitle:SetText("COMPANION ON GITHUB")
companionPopupTitle:SetTextColor(1, 0.72, 0.34)
local companionPopupHelp = companionLinkPopup:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
companionPopupHelp:SetPoint("TOPLEFT", 16, -39)
companionPopupHelp:SetText("Copy this link with Ctrl+C, then open it in your browser:")
local companionURLBox = CreateFrame("EditBox", nil, companionLinkPopup, "InputBoxTemplate")
companionURLBox:SetSize(390, 24)
companionURLBox:SetPoint("TOPLEFT", 18, -58)
companionURLBox:SetAutoFocus(false)
companionURLBox:SetMaxLetters(240)
companionURLBox:SetText("https://github.com/ProtPingu/Beer-N-Pretzels-/tree/main/MechanicBeaconOverlay")
companionURLBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
companionURLBox:SetScript("OnEscapePressed", function(self) self:ClearFocus(); companionLinkPopup:Hide() end)
local companionPopupClose = CreateFrame("Button", nil, companionLinkPopup, "UIPanelButtonTemplate")
companionPopupClose:SetSize(90, 24)
companionPopupClose:SetPoint("BOTTOMRIGHT", -16, 12)
companionPopupClose:SetText("Close")
companionPopupClose:SetScript("OnClick", function() companionURLBox:ClearFocus(); companionLinkPopup:Hide() end)
companionLinkPopup:Hide()
companionLinkButton:SetScript("OnClick", function()
    companionLinkPopup:Show()
    companionURLBox:SetFocus()
    companionURLBox:HighlightText()
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffd9a24aBeer And Pretzels GitHub:|r |Hurl:https://github.com/ProtPingu/Beer-N-Pretzels-/tree/main/MechanicBeaconOverlay|h|cff6fe0c0Open the companion source and BAT launcher|h")
    end
end)
end
do
local contentOptions = CreateFrame("Frame")
contentOptions.name = "Beer And Pretzels: Content Filters"
contentOptions:SetSize(620, 560)
local contentHeader = contentOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
contentHeader:SetPoint("TOPLEFT", 20, -18)
contentHeader:SetText("CONTENT FILTERS")
contentHeader:SetTextColor(1, 0.72, 0.34)
contentOptions.titleText = contentHeader
local contentIntro = contentOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
contentIntro:SetPoint("TOPLEFT", contentHeader, "BOTTOMLEFT", 0, -8)
contentIntro:SetText("Choose which raids and dungeons can show callouts.")
local contentPanel = CreateFrame("Frame", nil, contentOptions, "BackdropTemplate")
contentPanel:SetPoint("TOPLEFT", 16, -62)
contentPanel:SetSize(570, 430)
contentPanel:SetBackdrop(tooltipBackdrop(12))
contentPanel:SetBackdropColor(0.14, 0.082, 0.035, 0.84)
contentPanel:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
contentPanel.tavernCard = true
local contentHelp = contentPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
contentHelp:SetPoint("TOPLEFT", 14, -14)
contentHelp:SetWidth(300)
contentHelp:SetText("Checked locations have callouts enabled.")
local contentSearchLabel = contentPanel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
contentSearchLabel:SetPoint("TOPLEFT", 330, -14)
contentSearchLabel:SetText("Find")
local contentSearch = CreateFrame("EditBox", nil, contentPanel, "InputBoxTemplate")
contentSearch:SetSize(188, 24)
contentSearch:SetPoint("TOPLEFT", 356, -8)
contentSearch:SetAutoFocus(false)
contentSearch:SetMaxLetters(64)
local contentEmpty = contentPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
contentEmpty:SetPoint("CENTER", contentPanel, "CENTER", 0, -10)
contentEmpty:SetWidth(460)
contentEmpty:SetJustifyH("CENTER")
local contentScroll = CreateFrame("ScrollFrame", nil, contentPanel, "UIPanelScrollFrameTemplate")
contentScroll:SetPoint("TOPLEFT", 12, -42)
contentScroll:SetPoint("BOTTOMRIGHT", -30, 12)
local contentChild = CreateFrame("Frame", nil, contentScroll)
contentChild:SetSize(500, 1)
contentChild:SetPoint("TOPLEFT", contentScroll, "TOPLEFT", 0, 0)
contentScroll:SetScrollChild(contentChild)
addonData.contentChoices = {
    "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj", "Zul'Gurub", "Naxxramas", "World Bosses",
    "Molten Core", "Blackwing Lair", "The Deadmines", "Scarlet Monastery", "The Stockade", "Stormwind Stockade",
    "Dire Maul", "Blackrock Depths",
    "Ragefire Chasm", "Hall of Thanes", "Ruins of Lordaeron", "Wailing Caverns", "Deadmines", "Shadowfang Keep",
    "Blackfathom Deeps", "Stormwind Stockades", "Excavation Site: Wetlands", "City of Dalaran", "Gnomeregan", "Razorfen Kraul",
    "Scarlet Monastery - Graveyard", "Scarlet Monastery - Library", "The Drowned City", "Scarlet Monastery - Armory",
    "Razorfen Downs", "Scarlet Monastery - Cathedral", "Krol'dok Stronghold", "Uldaman", "Zul'Farrak", "Maraudon",
    "Alcaz Prison", "Sunken Temple", "Blackrock Depths", "Dire Maul (East)", "Blackmaw Hold", "Lower Blackrock Spire",
    "Dire Maul (West)", "Dire Maul (North)", "Scholomance", "Shaper's Terrace", "Stratholme (Live)",
    "Stratholme (Undead)", "Upper Blackrock Spire", "Onyxia's Lair", "Barrow Deeps", "Hyjal Summit",
}
for _, instanceName in pairs(addonData.raidProfileInstances) do
    local found = false
    for _, name in ipairs(addonData.contentChoices) do
        if name == instanceName then found = true; break end
    end
    if not found then table.insert(addonData.contentChoices, instanceName) end
end
local contentRows = {}
local function refreshContentFilters()
    if type(MechanicBeaconDB.knownInstances) ~= "table" then MechanicBeaconDB.knownInstances = {} end
    if type(MechanicBeaconDB.mutedInstances) ~= "table" then MechanicBeaconDB.mutedInstances = {} end
    local currentOk, current = pcall(currentContentName)
    if not currentOk then current = nil end
    local text = contentSearch and contentSearch:GetText() or ""
    local query = (type(text) == "string" and text or ""):lower():match("^%s*(.-)%s*$")
    local choices = {}
    for _, name in ipairs(addonData.contentChoices) do choices[name] = true end
    for name in pairs(MechanicBeaconDB.knownInstances) do
        if type(name) == "string" then choices[name] = true end
    end
    local names = {}
    for name in pairs(choices) do
        if query == "" or name:lower():find(query, 1, true) then table.insert(names, name) end
    end
    table.sort(names)
    contentChild:SetSize(500, math.max(1, #names * 34))
    contentScroll:SetScrollChild(contentChild)
    if contentScroll.UpdateScrollChildRect then pcall(contentScroll.UpdateScrollChildRect, contentScroll) end
    if contentScroll.SetVerticalScroll then pcall(contentScroll.SetVerticalScroll, contentScroll, 0) end
    contentHelp:SetText("Checked locations have callouts enabled. " .. #names .. " shown")
    contentEmpty:SetText(query ~= "" and "No locations match. Clear the search to show all dungeons and raids." or "No locations are available yet. Visit a dungeon or raid, then reopen this tab.")
    if #names == 0 then contentEmpty:Show() else contentEmpty:Hide() end
    contentScroll:Show()
    contentChild:Show()
    for index, name in ipairs(names) do
        local row = contentRows[index]
        if not row then
            row = { button = CreateFrame("CheckButton", nil, contentChild, "UICheckButtonTemplate") }
            row.label = contentChild:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.label:SetWidth(450)
            row.label:SetJustifyH("LEFT")
            contentRows[index] = row
        end
        row.button:ClearAllPoints()
        row.button:SetSize(26, 26)
        row.button:SetPoint("TOPLEFT", 4, -(index - 1) * 34)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row.button, "RIGHT", 6, 0)
        row.label:SetText(name .. (name == current and " (current)" or ""))
        row.button:SetChecked(MechanicBeaconDB.mutedInstances[name] ~= true)
        local instanceName = name
        row.button:SetScript("OnClick", function(self)
            if type(MechanicBeaconDB.mutedInstances) ~= "table" then MechanicBeaconDB.mutedInstances = {} end
            if self:GetChecked() then
                MechanicBeaconDB.mutedInstances[instanceName] = nil
            else
                MechanicBeaconDB.mutedInstances[instanceName] = true
                if instanceName == current then
                    hideAlert()
                    clearActiveCast()
                end
            end
        end)
        row.button:Show()
        row.label:Show()
    end
    for index = #names + 1, #contentRows do contentRows[index].button:Hide(); contentRows[index].label:Hide() end
end
contentPanel:SetScript("OnShow", refreshContentFilters)
contentOptions:SetScript("OnShow", refreshContentFilters)
contentSearch:SetScript("OnTextChanged", refreshContentFilters)
refreshContentFilters()
addonData.contentOptions = contentOptions
addonData.contentHeader = contentHeader
addonData.refreshContentFilters = refreshContentFilters
end
local appearanceOptions = CreateFrame("Frame")
appearanceOptions.name = "Beer And Pretzels: Look and Sound"
appearanceOptions:SetSize(620, 664)
local appearanceTitle = appearanceOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
appearanceTitle:SetPoint("TOPLEFT", 20, -20)
appearanceTitle:SetText("LOOK AND SOUND")
appearanceTitle:SetTextColor(1, 0.72, 0.34)
appearanceOptions.titleText = appearanceTitle
local appearanceNote = appearanceOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
appearanceNote:SetPoint("TOPLEFT", appearanceTitle, "BOTTOMLEFT", 0, -8)
appearanceNote:SetWidth(570)
appearanceNote:SetWordWrap(true)
appearanceNote:SetText("Set alert colors, fonts, and sound; the sample updates as you make changes.")

local function makeSettingsCard(parent, titleText, x, y, width, height)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", x, y)
    panel:SetSize(width, height)
    panel:SetBackdrop(tooltipBackdrop(12))
    panel:SetBackdropColor(0.14, 0.082, 0.035, 0.84)
    panel:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
    panel.tavernCard = true
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText(titleText)
    panel.titleText = title
    addonData.addTavernHeader(panel, title)
    return panel
end
local stylePanel = makeSettingsCard(appearanceOptions, "COLOR AND TYPOGRAPHY", 16, -60, 282, 440)
local soundPanel = makeSettingsCard(appearanceOptions, "SOUND", 312, -60, 292, 600)

local function addChoice(parent, labelText, x, y, choices, current, onSelect, width, groupByCategory)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y + 8)
    label:SetText(labelText)
    local menu = CreateFrame("Frame", nil, parent, "UIDropDownMenuTemplate")
    menu:SetPoint("TOPLEFT", x - 16, y - 18)
    UIDropDownMenu_SetWidth(menu, width or 220)
    UIDropDownMenu_Initialize(menu, function(self, level, menuList)
        if groupByCategory and level == 1 then
            local categories = {}
            for _, choice in ipairs(choices) do categories[choice[3] or "Other encounters"] = true end
            local ordered = {}
            for category in pairs(categories) do ordered[#ordered + 1] = category end
            table.sort(ordered)
            for _, category in ipairs(ordered) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = category
                info.hasArrow = true
                info.menuList = category
                info.notCheckable = true
                UIDropDownMenu_AddButton(info, level)
            end
            return
        end
        local activeCategory = groupByCategory and (menuList or UIDROPDOWNMENU_MENU_VALUE)
        for _, choice in ipairs(choices) do
            if not groupByCategory or choice[3] == activeCategory then
                local choiceLabel, choiceValue = choice[1], choice[2]
                local info = UIDropDownMenu_CreateInfo()
                info.text = choiceLabel
                info.value = choiceValue
                info.checked = choiceValue == current()
                info.func = function()
                    onSelect(choiceValue)
                    UIDropDownMenu_SetSelectedValue(menu, choiceValue)
                    UIDropDownMenu_SetText(menu, choiceLabel)
                    if CloseDropDownMenus then CloseDropDownMenus() end
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end
    end)
    local value = current()
    UIDropDownMenu_SetSelectedValue(menu, value)
    for _, choice in ipairs(choices) do
        if choice[2] == value then UIDropDownMenu_SetText(menu, choice[1]); break end
    end
    return menu
end

addChoice(stylePanel, "Color theme", 20, -42, {
    {"Midnight", "midnight"}, {"Emerald", "emerald"}, {"Ember", "ember"},
    {"Arcane Violet", "violet"}, {"Black and Gold", "gold"},
}, function() return MechanicBeaconDB.theme end, function(value)
    MechanicBeaconDB.theme = value
    applyTheme()
end, 100)
local fontChoiceMenu = addChoice(stylePanel, "Alert font", 20, -100, {
    {"Game default", "default"}, {"Arial", "arial"}, {"Morpheus", "morpheus"},
    {"Skurri", "skurri"}, {"Custom font file", "custom"},
}, function() return MechanicBeaconDB.fontChoice end, function(value)
    MechanicBeaconDB.fontChoice = value
    applyFont()
end, 220)
addChoice(stylePanel, "Alignment", 166, -42, {
    {"Left", "LEFT"}, {"Center", "CENTER"}, {"Right", "RIGHT"},
}, function() return MechanicBeaconDB.textAlign end, function(value)
    MechanicBeaconDB.textAlign = value
    message:SetJustifyH(value)
    if addonData.fontPreview then addonData.fontPreview:SetJustifyH(value) end
end, 80)
addChoice(stylePanel, "Text color", 166, -158, {
    {"Theme", "theme"}, {"Gold", "gold"}, {"White", "white"}, {"Cyan", "cyan"}, {"Red", "red"}, {"Green", "green"},
}, function() return MechanicBeaconDB.textColor end, function(value)
    MechanicBeaconDB.textColor = value
    applyTheme()
end, 90)
addSlider(stylePanel, "Text size", 20, -158, 14, 36, 1, "fontSize", function(value) return tostring(value) end, function()
    applyFont()
end, 124)
addCheckbox(stylePanel, "Bold text", 20, -214, "fontBold", function() applyFont() end)
addCheckbox(stylePanel, "Outline text", 160, -214, "fontOutline", function() applyFont() end)
addCheckbox(stylePanel, "Text shadow", 20, -246, "fontShadow", function() applyTheme() end)
local function addMediaEntry(parent, labelText, value, x, y, onApply)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(labelText)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(170, 26)
    box:SetPoint("TOPLEFT", x, y - 24)
    box:SetAutoFocus(false)
    box:SetText(value)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(70, 24)
    button:SetPoint("LEFT", box, "RIGHT", 8, 0)
    button:SetText("Apply")
    button:SetScript("OnClick", function() onApply(box:GetText()) end)
    return box
end
addMediaEntry(stylePanel, "Custom font filename", MechanicBeaconDB.customFont, 20, -282, function(value)
    MechanicBeaconDB.customFont = value
    MechanicBeaconDB.fontChoice = "custom"
    UIDropDownMenu_SetSelectedValue(fontChoiceMenu, "custom")
    UIDropDownMenu_SetText(fontChoiceMenu, "Custom font file")
    applyFont()
end)

local previewLabel = stylePanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
previewLabel:SetPoint("TOPLEFT", 20, -344)
previewLabel:SetText("FONT PREVIEW")
local fontPreviewPanel = CreateFrame("Frame", nil, stylePanel, "BackdropTemplate")
fontPreviewPanel:SetPoint("TOPLEFT", 16, -362)
fontPreviewPanel:SetSize(246, 52)
fontPreviewPanel:SetBackdrop(tooltipBackdrop(12))
fontPreviewPanel:SetBackdropColor(0.085, 0.047, 0.02, 0.96)
fontPreviewPanel:SetBackdropBorderColor(0.72, 0.4, 0.13, 1)
fontPreviewPanel.tavernCard = true
addonData.fontPreview = fontPreviewPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
addonData.fontPreview:SetPoint("CENTER", fontPreviewPanel, "CENTER")
addonData.fontPreview:SetWidth(220)
addonData.fontPreview:SetJustifyH(MechanicBeaconDB.textAlign)
addonData.fontPreview:SetText("ALERT 123")
applyFont()
applyTheme()
local fontPreviewButton = CreateFrame("Button", nil, stylePanel, "UIPanelButtonTemplate")
fontPreviewButton:SetSize(190, 26)
fontPreviewButton:SetPoint("TOPLEFT", 20, -422)
fontPreviewButton:SetText("Show on alert panel")
fontPreviewButton:SetScript("OnClick", function()
    hideAlert()
    message:SetText("ALERT PREVIEW 123")
    addon:Show()
    addon.hideTimer = C_Timer.NewTimer(4, function()
        addon.hideTimer = nil
        addon:Hide()
    end)
end)
addonData.fontStatus = stylePanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
addonData.fontStatus:SetPoint("TOPLEFT", 20, -454)
addonData.fontStatus:SetWidth(244)
addonData.fontStatus:SetJustifyH("LEFT")
applyFont()

local soundHelp
local soundChoiceMenu = addChoice(soundPanel, "Alert sound", 20, -42, {
    {"Raid warning", "raid"}, {"Ready check", "ready"}, {"Level up", "level"}, {"Custom sound file", "custom"},
}, function() return MechanicBeaconDB.soundChoice end, function(value)
    MechanicBeaconDB.soundChoice = value
    if value == "custom" then
        if soundHelp then soundHelp:SetText("Custom sound selected. Use Preview to test the file.") end
    else
        local played = playAlertSound()
        if soundHelp then
            soundHelp:SetText(played and "Selected sound previewed. Click Preview to replay it." or "Selected sound unavailable; the default sound was tried.")
        end
    end
end, 225)
local soundPreview = CreateFrame("Button", nil, soundPanel, "UIPanelButtonTemplate")
soundPreview:SetSize(190, 30)
soundPreview:SetPoint("TOPLEFT", 22, -112)
soundPreview:SetText("Preview selected sound")
soundHelp = soundPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
soundHelp:SetPoint("TOPLEFT", 22, -152)
soundHelp:SetWidth(245)
soundHelp:SetJustifyH("LEFT")
soundHelp:SetText("Built-in choices preview on selection. Custom sounds play when you click Preview.")
soundPreview:SetScript("OnClick", function()
    local played = playAlertSound()
    soundHelp:SetText(played and "Selected sound previewed." or "Selected sound unavailable; the default sound was tried.")
end)
addMediaEntry(soundPanel, "Custom sound filename", MechanicBeaconDB.customSound, 20, -218, function(value)
    MechanicBeaconDB.customSound = value
    MechanicBeaconDB.soundChoice = "custom"
    UIDropDownMenu_SetSelectedValue(soundChoiceMenu, "custom")
    UIDropDownMenu_SetText(soundChoiceMenu, "Custom sound file")
    local played = playAlertSound()
    soundHelp:SetText(played and "Custom sound previewed." or "Custom file unavailable; the default sound was tried.")
end)
local mediaCard = CreateFrame("Frame", nil, soundPanel, "BackdropTemplate")
mediaCard:SetPoint("TOPLEFT", 14, -270)
mediaCard:SetSize(264, 60)
mediaCard:SetBackdrop(tooltipBackdrop(12))
mediaCard:SetBackdropColor(0.085, 0.047, 0.02, 0.92)
mediaCard:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
mediaCard.tavernCard = true
local mediaTitle = mediaCard:CreateFontString(nil, "ARTWORK", "GameFontNormal")
mediaTitle:SetPoint("TOPLEFT", 14, -10)
mediaTitle:SetText("CUSTOM FILES")
mediaTitle:SetTextColor(1, 0.72, 0.34)
mediaCard.titleText = mediaTitle
local mediaHelp = mediaCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
mediaHelp:SetPoint("TOPLEFT", 14, -30)
mediaHelp:SetWidth(232)
mediaHelp:SetJustifyH("LEFT")
mediaHelp:SetText("Add a .ogg or .mp3 file to Media, then enter its filename above.")
addonData.spokenCalloutPanel = makeSettingsCard(soundPanel, "SPOKEN CALLOUTS", 14, -330, 264, 270)
addonData.ttsChoices = {}
addonData.ttsVoiceList = addonData.getLocalTTSVoices()
addonData.ttsVoiceFound = false
for _, voice in ipairs(addonData.ttsVoiceList) do
    if type(voice) == "table" and isReadableValue(voice.voiceID) and isReadableString(voice.name) then
        table.insert(addonData.ttsChoices, { voice.name, tonumber(voice.voiceID) })
        if tonumber(voice.voiceID) == tonumber(MechanicBeaconDB.ttsVoiceID) then addonData.ttsVoiceFound = true end
    end
end
if #addonData.ttsChoices == 0 then table.insert(addonData.ttsChoices, { "No game voice found", -1 }) end
if not addonData.ttsVoiceFound then MechanicBeaconDB.ttsVoiceID = addonData.getSelectedTTSVoiceID() end
addonData.voiceEnabledCheck = addCheckbox(addonData.spokenCalloutPanel, "Speak alerts aloud", 12, -40, "voiceCallouts")
addonData.vemVoiceCheck = addCheckbox(addonData.spokenCalloutPanel, "VEM clips", 162, -40, "vemVoiceEnabled", function(enabled)
    if addonData.voiceHelp then
        addonData.voiceHelp:SetText(enabled and "VEM plays matching action clips; unmatched callouts use Windows TTS." or "Windows TTS reads short action-only callouts. VEM clips are optional.")
    end
end)
addonData.ttsVoiceMenu = addChoice(addonData.spokenCalloutPanel, "Voice", 12, -80, addonData.ttsChoices,
    function() return tonumber(MechanicBeaconDB.ttsVoiceID) or -1 end,
    function(value)
        if value >= 0 then MechanicBeaconDB.ttsVoiceID = value end
        if addonData.voiceHelp then addonData.voiceHelp:SetText("Voice saved. Speech plays locally and is never sent to chat.") end
    end, 190)
MechanicBeaconDB.ttsVolume = addonData.getSpeechVolume()
addonData.ttsVolumeSlider = addSlider(addonData.spokenCalloutPanel, "TTS volume", 14, -130, 0, 100, 5, "ttsVolume", function(value)
    return tostring(value) .. "%"
end, function(value)
    if C_TTSSettings and type(C_TTSSettings.SetSpeechVolume) == "function" then
        pcall(C_TTSSettings.SetSpeechVolume, value)
    end
    local actualVolume = addonData.getSpeechVolume()
    if addonData.voiceHelp then addonData.voiceHelp:SetText("Speech volume set to " .. math.floor(actualVolume + 0.5) .. "%.") end
end, 210)
addonData.voiceHelp = addonData.spokenCalloutPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
addonData.voiceHelp:SetPoint("TOPLEFT", 14, -176)
addonData.voiceHelp:SetWidth(236)
addonData.voiceHelp:SetHeight(30)
addonData.voiceHelp:SetWordWrap(true)
addonData.voiceHelp:SetText(MechanicBeaconDB.vemVoiceEnabled and "VEM plays matching action clips; unmatched callouts use Windows TTS." or "Windows TTS reads short action-only callouts. VEM clips are optional.")
addonData.voicePreviewButton = CreateFrame("Button", nil, addonData.spokenCalloutPanel, "UIPanelButtonTemplate")
addonData.voicePreviewButton:SetSize(190, 26)
addonData.voicePreviewButton:SetPoint("TOPLEFT", 14, -208)
addonData.voicePreviewButton:SetText("Preview spoken callout")
addonData.voicePreviewButton:SetScript("OnClick", function()
    local playback = addonData.speakCallout("Interrupt now.")
    if playback == "VEM" then
        addonData.voiceHelp:SetText("VEM interrupt clip played. VEM clips use the Master sound volume.")
    elseif playback == "Windows" then
        addonData.voiceHelp:SetText("Windows TTS request sent. Check Dialog audio if it fails.")
    else
        addonData.voiceHelp:SetText("Speech unavailable. Enable Dialog audio or install the VEM pack.")
    end
end)
local refreshVoicesButton = CreateFrame("Button", nil, addonData.spokenCalloutPanel, "UIPanelButtonTemplate")
refreshVoicesButton:SetSize(112, 24)
refreshVoicesButton:SetPoint("TOPLEFT", 14, -240)
refreshVoicesButton:SetText("Refresh voices")
refreshVoicesButton:SetScript("OnClick", function()
    if C_TTSSettings and type(C_TTSSettings.RefreshVoices) == "function" then
        pcall(C_TTSSettings.RefreshVoices)
    end
    addonData.ttsVoiceList = addonData.getLocalTTSVoices()
    wipe(addonData.ttsChoices)
    addonData.ttsVoiceFound = false
    for _, voice in ipairs(addonData.ttsVoiceList) do
        if type(voice) == "table" and isReadableValue(voice.voiceID) and isReadableString(voice.name) and tonumber(voice.voiceID) then
            table.insert(addonData.ttsChoices, { voice.name, tonumber(voice.voiceID) })
            if tonumber(voice.voiceID) == tonumber(MechanicBeaconDB.ttsVoiceID) then addonData.ttsVoiceFound = true end
        end
    end
    if #addonData.ttsChoices == 0 then table.insert(addonData.ttsChoices, { "No game voice found", -1 }) end
    if not addonData.ttsVoiceFound then MechanicBeaconDB.ttsVoiceID = addonData.getSelectedTTSVoiceID() end
    UIDropDownMenu_SetSelectedValue(addonData.ttsVoiceMenu, tonumber(MechanicBeaconDB.ttsVoiceID) or -1)
    for _, choice in ipairs(addonData.ttsChoices) do
        if choice[2] == (tonumber(MechanicBeaconDB.ttsVoiceID) or -1) then
            UIDropDownMenu_SetText(addonData.ttsVoiceMenu, choice[1])
            break
        end
    end
    UIDropDownMenu_Initialize(addonData.ttsVoiceMenu, function(self, level)
        for _, choice in ipairs(addonData.ttsChoices) do
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.value = choice[1], choice[2]
            info.checked = choice[2] == tonumber(MechanicBeaconDB.ttsVoiceID)
            info.func = function()
                if choice[2] >= 0 then MechanicBeaconDB.ttsVoiceID = choice[2] end
                UIDropDownMenu_SetSelectedValue(addonData.ttsVoiceMenu, choice[2])
                UIDropDownMenu_SetText(addonData.ttsVoiceMenu, choice[1])
                addonData.voiceHelp:SetText("Voice saved.")
                if CloseDropDownMenus then CloseDropDownMenus() end
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    if #addonData.ttsVoiceList > 0 then
        addonData.voicePreviewButton:Enable()
        addonData.voiceEnabledCheck:Enable()
        if addonData.quickVoiceCheck then addonData.quickVoiceCheck:Enable() end
        addonData.voiceHelp:SetText("Found " .. #addonData.ttsVoiceList .. " installed voice(s). Restarting the client may be needed after installing voices.")
    else
        addonData.voicePreviewButton:Enable()
        addonData.voiceEnabledCheck:Enable()
        if addonData.quickVoiceCheck then addonData.quickVoiceCheck:Enable() end
        addonData.voiceHelp:SetText("No Windows voice found. Install one or enable VEM clips for recorded actions.")
    end
end)
local enableDialogButton = CreateFrame("Button", nil, addonData.spokenCalloutPanel, "UIPanelButtonTemplate")
enableDialogButton:SetSize(112, 24)
enableDialogButton:SetPoint("TOPLEFT", 134, -240)
enableDialogButton:SetText("Enable Dialog")
enableDialogButton:SetScript("OnClick", function()
    if type(SetCVar) == "function" then pcall(SetCVar, "Sound_EnableDialog", "1") end
    local enabled = type(GetCVar) == "function" and GetCVar("Sound_EnableDialog") ~= "0"
    addonData.voiceHelp:SetText(enabled and "Dialog audio enabled. Try the spoken preview." or "Could not enable Dialog audio. Turn it on in Options > Audio.")
end)

do
local voiceErrorFrame = CreateFrame("Frame")
voiceErrorFrame:RegisterEvent("VOICE_CHAT_TTS_PLAYBACK_FAILED")
voiceErrorFrame:SetScript("OnEvent", function(_, _, status)
    if addonData.voiceHelp then
        local statusText = tostring(status or "unknown error")
        if statusText == "13" or statusText == "InternalError" then
            addonData.voiceHelp:SetText("TTS error 13: Dialog audio is off. Enable it in Options > Audio.")
        else
            addonData.voiceHelp:SetText("Speech playback failed (" .. statusText .. "). Check Dialog audio and selected voice.")
        end
    end
end)

-- Full customization page for window scale, alert layout, and the tavern UI palette.
addonData.customizeOptions = CreateFrame("Frame")
addonData.customizeOptions.name = "Beer And Pretzels: Customize"
addonData.customizeOptions:SetSize(620, 620)
local customizeTitle = addonData.customizeOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
addonData.customizeTitle = customizeTitle
customizeTitle:SetPoint("TOPLEFT", 20, -20)
customizeTitle:SetText("CUSTOMIZE YOUR TAVERN")
customizeTitle:SetTextColor(1, 0.72, 0.34)
addonData.customizeOptions.titleText = customizeTitle
local customizeIntro = addonData.customizeOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
customizeIntro:SetPoint("TOPLEFT", customizeTitle, "BOTTOMLEFT", 0, -8)
customizeIntro:SetWidth(570)
customizeIntro:SetWordWrap(true)
customizeIntro:SetText("Set window size, alert layout, colors, and background art. Alert fonts and sounds are under Look & Sound.")
local layoutPanel = makeSettingsCard(addonData.customizeOptions, "LAYOUT & ALERT PANEL", 16, -90, 282, 492)
local palettePanel = makeSettingsCard(addonData.customizeOptions, "COLORS & BACKGROUND", 312, -90, 292, 492)
local maxSettingsScale = 1.25

local function applySettingsWindowScale(value)
    value = math.floor((tonumber(value) or 1) / 0.05 + 0.5) * 0.05
    value = math.max(0.75, math.min(maxSettingsScale, value))
    MechanicBeaconDB.settingsScale = value
    options:SetScale(value)
    if applyUITheme then applyUITheme(options) end
end
local settingsScaleSlider = addSlider(layoutPanel, "Settings window scale", 18, -46, 0.75, maxSettingsScale, 0.05, "settingsScale", function(value)
    return tostring(math.floor(value * 100 + 0.5)) .. "%"
end, function(value)
    -- Rescaling the parent while the mouse is dragging its child slider shifts
    -- the track under the cursor and makes it jump toward an endpoint.
    if type(IsMouseButtonDown) ~= "function" or not IsMouseButtonDown("LeftButton") then
        applySettingsWindowScale(value)
    end
end, 224)
settingsScaleSlider.Low:SetText("75%")
settingsScaleSlider.High:SetText(tostring(math.floor(maxSettingsScale * 100 + 0.5)) .. "%")
settingsScaleSlider:HookScript("OnMouseUp", function(self)
    applySettingsWindowScale(self:GetValue())
end)
local settingsTextScaleSlider = addSlider(layoutPanel, "Settings text size", 18, -106, 85, 115, 5, "settingsTextScale", function(value)
    return tostring(value) .. "%"
end, function()
    if applyUITheme then applyUITheme(options) end
end, 224)
local alertWidthSlider = addSlider(layoutPanel, "Alert panel width", 18, -166, 320, 600, 20, "alertWidth", function(value)
    return tostring(value) .. " px"
end, function() applyAlertDimensions() end, 224)
local alertHeightSlider = addSlider(layoutPanel, "Alert panel height", 18, -226, 70, 200, 10, "alertHeight", function(value)
    return tostring(value) .. " px"
end, function() applyAlertDimensions() end, 224)
local customizeTextSizeSlider = addSlider(layoutPanel, "Alert text size", 18, -286, 14, 36, 1, "fontSize", function(value)
    return tostring(value)
end, function() applyFont() end, 224)
local watermarkOpacitySlider = addSlider(layoutPanel, "Pretzel watermark strength", 18, -346, 0, 50, 5, "watermarkOpacity", function(value)
    return tostring(value) .. "%"
end, function(value)
    pretzelWatermark:SetAlpha(value / 100)
end, 224)
local alertLockCheck = addCheckbox(layoutPanel, "Lock alert panel in place", 18, -410, "locked", function(locked)
    addon:EnableMouse(not locked)
end)
local watermarkCheck = addCheckbox(layoutPanel, "Show pretzel watermark", 18, -450, "watermarkEnabled", function(enabled)
    if enabled then pretzelWatermark:Show() else pretzelWatermark:Hide() end
end)

local paletteMenu = addChoice(palettePanel, "Interface palette", 18, -46, {
    { "Tavern Amber", "tavern" }, { "Midnight Stout", "stout" }, { "Copper Kettle", "copper" },
    { "Forest Ale", "forest" }, { "Arcane Reserve", "violet" },
}, function() return MechanicBeaconDB.uiPalette end, function(value)
    MechanicBeaconDB.uiPalette = value
    if applyUITheme then applyUITheme(options) end
    if addonData.refreshSettingsTab then addonData.refreshSettingsTab() end
end, 205)
local cardOpacitySlider = addSlider(palettePanel, "Card background opacity", 18, -116, 35, 100, 5, "uiCardOpacity", function(value)
    return tostring(value) .. "%"
end, function()
    if applyUITheme then applyUITheme(options) end
    if addonData.refreshSettingsTab then addonData.refreshSettingsTab() end
end, 224)
local paletteHelp = palettePanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
paletteHelp:SetPoint("TOPLEFT", 18, -190)
paletteHelp:SetWidth(252)
paletteHelp:SetWordWrap(true)
paletteHelp:SetJustifyH("LEFT")
paletteHelp:SetText("Palette colors update the settings background, cards, borders, buttons, and headings. The alert panel theme and text color are chosen separately under Look & Sound.")
local resetCustomizeButton = CreateFrame("Button", nil, palettePanel, "UIPanelButtonTemplate")
resetCustomizeButton:SetSize(220, 30)
resetCustomizeButton:SetPoint("TOPLEFT", 18, -298)
resetCustomizeButton:SetText("Reset layout & colors")
resetCustomizeButton:SetScript("OnClick", function()
    MechanicBeaconDB.settingsScale = addonData.getSettingsFitScale()
    MechanicBeaconDB.settingsTextScale = 100
    MechanicBeaconDB.alertWidth, MechanicBeaconDB.alertHeight = 440, 100
    MechanicBeaconDB.uiPalette, MechanicBeaconDB.uiCardOpacity = "tavern", 96
    MechanicBeaconDB.watermarkEnabled, MechanicBeaconDB.watermarkOpacity = true, 24
    MechanicBeaconDB.locked = false
    settingsScaleSlider:SetValue(MechanicBeaconDB.settingsScale)
    settingsTextScaleSlider:SetValue(100)
    alertWidthSlider:SetValue(440)
    alertHeightSlider:SetValue(100)
    cardOpacitySlider:SetValue(96)
    watermarkOpacitySlider:SetValue(24)
    customizeTextSizeSlider:SetValue(MechanicBeaconDB.fontSize)
    alertLockCheck:SetChecked(false)
    watermarkCheck:SetChecked(true)
    UIDropDownMenu_SetSelectedValue(paletteMenu, "tavern")
    UIDropDownMenu_SetText(paletteMenu, "Tavern Amber")
    options:SetScale(MechanicBeaconDB.settingsScale)
    addon:EnableMouse(true)
    pretzelWatermark:SetAlpha(0.24)
    pretzelWatermark:Show()
    applyAlertDimensions()
    if applyUITheme then applyUITheme(options) end
    if addonData.refreshSettingsTab then addonData.refreshSettingsTab() end
end)
local customizeResetNote = palettePanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
customizeResetNote:SetPoint("TOPLEFT", 18, -342)
customizeResetNote:SetWidth(252)
customizeResetNote:SetWordWrap(true)
customizeResetNote:SetText("Reset returns this page's layout, watermark, and colors to their Beer & Pretzels defaults.")

end

-- Raid route marker
addonData.raidRoutePresets = {
    hyjal = {
        label = "Hyjal Summit boss roster",
        order = "Bandalar, Ancient of Decay, Anara Chillwind, Council of Thorns, Elder Minderel, Gharalis the Abyssal, "
            .. "Kathris the Haunted, Nythus the Dreambound, Old Gloomlurker, Sylvestris Dusksong, "
            .. "Time-Lost Battalion, Tracker Stillwind, The Wild King",
    },
    barrow = {
        label = "Barrow Deeps boss roster",
        order = "Chillhowl, Elder Tangleclaw, Khalith the Dreadspinner, Well of Sorrow, Amethrax, "
            .. "Del'lynar Songwood, Ravus and Darlissa, Sonya Darkhallow, Umbrinoth",
    },
    onyxia = { label = "Onyxia's Lair", order = "Onyxia" },
    custom = { label = "Custom route", order = "" },
}
addonData.raidRoute = MechanicBeaconDB.raidRoute
do
    local raidRouteDefaults = {
        enabled = false, preset = "hyjal", order = addonData.raidRoutePresets.hyjal.order, step = 1, autoAdvance = false,
        color = "gold", arrowShape = "chevron", arrowSize = 42, glow = true,
        locked = false, x = 0, y = -42,
    }
    for key, value in pairs(raidRouteDefaults) do
        if addonData.raidRoute[key] == nil then addonData.raidRoute[key] = value end
    end
end
if not addonData.raidRoute.markerVisibilityMigration then
    addonData.raidRoute.enabled = false
    addonData.raidRoute.markerVisibilityMigration = true
end
-- Keep route actions unavailable until the planned route guidance is released.
addonData.raidRoute.enabled = false
addonData.raidRoute.autoAdvance = false
if addonData.raidRoute.order == "Vaelorian, Basaltus, Astraea" then addonData.raidRoute.order = addonData.raidRoutePresets.hyjal.order end
addonData.arrowColors = {
    gold = { "Gold", 1.00, 0.75, 0.18 },
    cyan = { "Glacier", 0.35, 0.88, 1.00 },
    violet = { "Arcane", 0.78, 0.50, 1.00 },
    ember = { "Ember", 1.00, 0.38, 0.16 },
}
addonData.arrowShapes = {
    -- Use ASCII glyphs so these render in the legacy game fonts on this client.
    chevron = { "Beveled arrow", "=>" },
    double = { "Double chevron", ">>" },
    triangle = { "Triangle", ">" },
    diamond = { "Diamond", "<>" },
}
do
addonData.routeOptions = CreateFrame("Frame")
addonData.routeOptions.name = "Beer And Pretzels: Raid Routes"
addonData.routeOptions:SetSize(620, 560)
local routeTitle = addonData.routeOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
addonData.routeTitle = routeTitle
routeTitle:SetPoint("TOPLEFT", 20, -20)
routeTitle:SetText("RAID ROUTE PLANNER")
routeTitle:SetTextColor(1, 0.72, 0.34)
addonData.routeOptions.titleText = routeTitle
local routeReleaseRibbon = CreateFrame("Frame", nil, addonData.routeOptions, "BackdropTemplate")
routeReleaseRibbon:SetSize(238, 28)
routeReleaseRibbon:SetPoint("TOPRIGHT", addonData.routeOptions, "TOPRIGHT", -18, -14)
routeReleaseRibbon:SetBackdrop(tooltipBackdrop(6))
routeReleaseRibbon:SetBackdropColor(0.48, 0.035, 0.025, 0.98)
routeReleaseRibbon:SetBackdropBorderColor(1, 0.24, 0.12, 1)
local routeReleaseText = routeReleaseRibbon:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
routeReleaseText:SetPoint("CENTER", routeReleaseRibbon, "CENTER", 0, 0)
routeReleaseText:SetText("WILL BE RELEASED SOON")
routeReleaseText:SetTextColor(1, 0.88, 0.80)
local routeIntro = addonData.routeOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
routeIntro:SetPoint("TOPLEFT", routeTitle, "BOTTOMLEFT", 0, -8)
routeIntro:SetWidth(570)
routeIntro:SetWordWrap(true)
routeIntro:SetText("Choose a roster or custom order. Advance manually, or enable auto-advance for matching confirmed boss kills. The marker is not a compass.")
local routePlanPanel = makeSettingsCard(addonData.routeOptions, "BOSS ORDER", 16, -90, 282, 435)
local routeStylePanel = makeSettingsCard(addonData.routeOptions, "ARROW STYLE", 312, -90, 292, 435)

local routeOrderLabel = routePlanPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
routeOrderLabel:SetPoint("TOPLEFT", 18, -42)
routeOrderLabel:SetText("Bosses in order, separated by commas")
local routeOrderBox = CreateFrame("EditBox", nil, routePlanPanel, "InputBoxTemplate")
routeOrderBox:SetSize(242, 28)
routeOrderBox:SetPoint("TOPLEFT", 18, -64)
routeOrderBox:SetAutoFocus(false)
routeOrderBox:SetMaxLetters(255)
routeOrderBox:SetText(addonData.raidRoute.order)
routeOrderBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

addonData.routeSteps = {}
local routeWidget = CreateFrame("Frame", "BeerAndPretzelsRouteMarker", UIParent, "BackdropTemplate")
routeWidget:Hide()
routeWidget:SetSize(430, 76)
routeWidget:SetPoint("TOP", UIParent, "TOP", addonData.raidRoute.x, addonData.raidRoute.y)
routeWidget:SetBackdrop(tooltipBackdrop(12))
routeWidget:SetBackdropColor(0.02, 0.025, 0.045, 0.94)
routeWidget:SetFrameStrata("HIGH")
routeWidget:SetMovable(true)
routeWidget:RegisterForDrag("LeftButton")
routeWidget:EnableMouse(not addonData.raidRoute.locked)
routeWidget:SetScript("OnDragStart", function(self) if not addonData.raidRoute.locked then self:StartMoving() end end)
routeWidget:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local _, _, _, x, y = self:GetPoint()
    addonData.raidRoute.x, addonData.raidRoute.y = x, y
end)
local routeAccent = routeWidget:CreateTexture(nil, "BORDER")
routeAccent:SetPoint("TOPLEFT", 5, -5)
routeAccent:SetPoint("BOTTOMLEFT", 5, 5)
routeAccent:SetWidth(3)
routeAccent:SetColorTexture(1.00, 0.75, 0.18, 0.95)
local routeArrowShadow = routeWidget:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
routeArrowShadow:SetPoint("LEFT", routeWidget, "LEFT", 24, -5)
routeArrowShadow:SetText("=>")
routeArrowShadow:SetTextColor(0.02, 0.02, 0.03, 1)
local routeArrowDepth = routeWidget:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
routeArrowDepth:SetPoint("LEFT", routeWidget, "LEFT", 21, -2)
routeArrowDepth:SetText("=>")
local routeArrowHighlight = routeWidget:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
routeArrowHighlight:SetPoint("LEFT", routeWidget, "LEFT", 16, 3)
routeArrowHighlight:SetText("=>")
routeArrowHighlight:SetTextColor(1, 1, 1, 0.45)
local routeArrow = routeWidget:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
routeArrow:SetPoint("LEFT", routeWidget, "LEFT", 19, 0)
local routeKicker = routeWidget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
routeKicker:SetPoint("TOPLEFT", routeWidget, "TOPLEFT", 88, -14)
routeKicker:SetText("RAID ROUTE")
local routeTarget = routeWidget:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
routeTarget:SetPoint("TOPLEFT", routeWidget, "TOPLEFT", 88, -34)
routeTarget:SetWidth(320)
routeTarget:SetJustifyH("LEFT")

local function parseRouteOrder(text)
    local names = {}
    for name in tostring(text or ""):gmatch("[^,;>]+") do
        name = name:gsub("^%s+", ""):gsub("%s+$", "")
        if name ~= "" then table.insert(names, name) end
    end
    return names
end
local function applyRouteArrowStyle()
    local color = addonData.arrowColors[addonData.raidRoute.color] or addonData.arrowColors.gold
    local shape = addonData.arrowShapes[addonData.raidRoute.arrowShape] or addonData.arrowShapes.chevron
    local fontPath = GameFontNormalHuge:GetFont()
    for _, layer in ipairs({ routeArrow, routeArrowShadow, routeArrowDepth, routeArrowHighlight }) do
        layer:SetFont(fontPath, addonData.raidRoute.arrowSize, "THICKOUTLINE")
        layer:SetText(shape[2])
    end
    routeArrow:SetTextColor(color[2], color[3], color[4], 1)
    routeArrowShadow:SetTextColor(0.02, 0.02, 0.03, 1)
    routeArrowDepth:SetTextColor(color[2] * 0.28, color[3] * 0.28, color[4] * 0.28, 1)
    routeArrowHighlight:SetTextColor(1, 1, 1, addonData.raidRoute.glow and 0.50 or 0.18)
    routeAccent:SetColorTexture(color[2], color[3], color[4], 0.95)
    routeWidget:SetBackdropColor(0.02, 0.025, 0.045, addonData.raidRoute.glow and 0.96 or 0.88)
end
addonData.refreshRouteWidget = function()
    addonData.routeSteps = parseRouteOrder(addonData.raidRoute.order)
    if #addonData.routeSteps == 0 then
        routeWidget:Hide()
        return
    end
    addonData.raidRoute.step = math.max(1, math.min(tonumber(addonData.raidRoute.step) or 1, #addonData.routeSteps))
    routeKicker:SetText("RAID ROUTE  ·  STEP " .. addonData.raidRoute.step .. "/" .. #addonData.routeSteps)
    routeTarget:SetText("Next boss: " .. addonData.routeSteps[addonData.raidRoute.step])
    routeWidget:EnableMouse(not addonData.raidRoute.locked)
    if addonData.raidRoute.enabled then routeWidget:Show() else routeWidget:Hide() end
    applyRouteArrowStyle()
end

local routePresetChoices = {
    { "Hyjal Summit boss roster", "hyjal" },
    { "Barrow Deeps boss roster", "barrow" },
    { "Onyxia's Lair", "onyxia" },
    { "Custom route", "custom" },
}
addChoice(routePlanPanel, "Route preset", 18, -112, routePresetChoices, function() return addonData.raidRoute.preset end, function(value)
    addonData.raidRoute.preset = value
    if value ~= "custom" then addonData.raidRoute.order = addonData.raidRoutePresets[value].order end
    addonData.raidRoute.step = 1
    routeOrderBox:SetText(addonData.raidRoute.order or "")
    addonData.refreshRouteWidget()
end, 240)
local applyRouteButton = CreateFrame("Button", nil, routePlanPanel, "UIPanelButtonTemplate")
applyRouteButton:SetSize(120, 28)
applyRouteButton:SetPoint("TOPLEFT", 18, -162)
applyRouteButton:SetText("Apply boss order")
applyRouteButton:SetScript("OnClick", function()
    addonData.raidRoute.preset = "custom"
    addonData.raidRoute.order = routeOrderBox:GetText() or ""
    addonData.raidRoute.step = 1
    addonData.refreshRouteWidget()
end)
local routeOrderHelp = routePlanPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
routeOrderHelp:SetPoint("TOPLEFT", 18, -198)
routeOrderHelp:SetWidth(245)
routeOrderHelp:SetJustifyH("LEFT")
routeOrderHelp:SetText("The marker can advance manually or on a matching confirmed boss kill. It never reads player position.")
local previousBossButton = CreateFrame("Button", nil, routePlanPanel, "UIPanelButtonTemplate")
previousBossButton:SetSize(108, 28)
previousBossButton:SetPoint("TOPLEFT", 18, -254)
previousBossButton:SetText("Previous")
previousBossButton:SetScript("OnClick", function()
    addonData.raidRoute.step = math.max(1, (tonumber(addonData.raidRoute.step) or 1) - 1)
    addonData.refreshRouteWidget()
end)
local nextBossButton = CreateFrame("Button", nil, routePlanPanel, "UIPanelButtonTemplate")
nextBossButton:SetSize(108, 28)
nextBossButton:SetPoint("LEFT", previousBossButton, "RIGHT", 10, 0)
nextBossButton:SetText("Next boss")
nextBossButton:SetScript("OnClick", function()
    addonData.raidRoute.step = math.min(#addonData.routeSteps, (tonumber(addonData.raidRoute.step) or 1) + 1)
    addonData.refreshRouteWidget()
end)
local routeStepLabel = routePlanPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
routeStepLabel:SetPoint("TOPLEFT", 18, -300)
routeStepLabel:SetWidth(245)
routeStepLabel:SetJustifyH("LEFT")
routeStepLabel:SetText("The route marker is a step indicator, not a directional compass.")

local function addRouteCheckbox(parent, labelText, x, y, key, onChange)
    local checkbox = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    checkbox:SetPoint("TOPLEFT", x, y)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", checkbox, "RIGHT", 4, 0)
    label:SetText(labelText)
    checkbox:SetChecked(addonData.raidRoute[key])
    checkbox:SetScript("OnClick", function(self)
        addonData.raidRoute[key] = self:GetChecked() and true or false
        if onChange then onChange() end
        addonData.refreshRouteWidget()
    end)
    return checkbox
end
addRouteCheckbox(routePlanPanel, "Auto-advance on matching boss kill", 18, -344, "autoAdvance")
addRouteCheckbox(routeStylePanel, "Show route marker", 12, -42, "enabled")
addChoice(routeStylePanel, "Arrow color", 18, -92, {
    { "Gold", "gold" }, { "Glacier", "cyan" }, { "Arcane", "violet" }, { "Ember", "ember" },
}, function() return addonData.raidRoute.color end, function(value) addonData.raidRoute.color = value; addonData.refreshRouteWidget() end, 225)
addChoice(routeStylePanel, "Arrow shape", 18, -158, {
    { "Beveled arrow", "chevron" }, { "Double chevron", "double" }, { "Triangle", "triangle" }, { "Diamond", "diamond" },
}, function() return addonData.raidRoute.arrowShape end, function(value) addonData.raidRoute.arrowShape = value; addonData.refreshRouteWidget() end, 225)
local routeSizeLabel = routeStylePanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
routeSizeLabel:SetPoint("TOPLEFT", 20, -222)
routeSizeLabel:SetText("Arrow size: " .. addonData.raidRoute.arrowSize)
local routeSizeSlider = CreateFrame("Slider", nil, routeStylePanel, "OptionsSliderTemplate")
routeSizeSlider:SetPoint("TOPLEFT", 20, -246)
routeSizeSlider:SetMinMaxValues(30, 58)
routeSizeSlider:SetValueStep(2)
routeSizeSlider:SetObeyStepOnDrag(true)
routeSizeSlider:SetWidth(220)
routeSizeSlider.Low:SetText("30")
routeSizeSlider.High:SetText("58")
routeSizeSlider:SetScript("OnShow", function(self) self:SetValue(addonData.raidRoute.arrowSize) end)
routeSizeSlider:SetScript("OnValueChanged", function(_, value)
    addonData.raidRoute.arrowSize = math.floor(value / 2 + 0.5) * 2
    routeSizeLabel:SetText("Arrow size: " .. addonData.raidRoute.arrowSize)
    addonData.refreshRouteWidget()
end)
addRouteCheckbox(routeStylePanel, "Raised highlight effect", 12, -292, "glow")
addRouteCheckbox(routeStylePanel, "Lock marker position", 12, -326, "locked", function() routeWidget:EnableMouse(not addonData.raidRoute.locked) end)
local routeDragHelp = routeStylePanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
routeDragHelp:SetPoint("TOPLEFT", 20, -366)
routeDragHelp:SetWidth(245)
routeDragHelp:SetJustifyH("LEFT")
routeDragHelp:SetText("Drag the marker from its edge to move it along the top of the screen. The layered glyph gives it a raised, 3D-style look.")
local routeDisabledOverlay = CreateFrame("Frame", nil, addonData.routeOptions, "BackdropTemplate")
routeDisabledOverlay:SetPoint("TOPLEFT", addonData.routeOptions, "TOPLEFT", 12, -84)
routeDisabledOverlay:SetPoint("BOTTOMRIGHT", addonData.routeOptions, "BOTTOMRIGHT", -12, 12)
routeDisabledOverlay:SetFrameLevel(addonData.routeOptions:GetFrameLevel() + 20)
routeDisabledOverlay:EnableMouse(true)
routeDisabledOverlay:EnableMouseWheel(true)
routeDisabledOverlay:SetBackdrop(tooltipBackdrop(10))
routeDisabledOverlay:SetBackdropColor(0.015, 0.008, 0.008, 0.78)
routeDisabledOverlay:SetBackdropBorderColor(0.72, 0.11, 0.08, 1)
routeDisabledOverlay:SetScript("OnMouseDown", function() end)
routeDisabledOverlay:SetScript("OnMouseWheel", function() end)
local routeDisabledText = routeDisabledOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
routeDisabledText:SetPoint("CENTER", routeDisabledOverlay, "CENTER", 0, 0)
routeDisabledText:SetWidth(500)
routeDisabledText:SetJustifyH("CENTER")
routeDisabledText:SetText("ROUTE PLANNER IS TEMPORARILY DISABLED")
routeDisabledText:SetTextColor(1, 0.75, 0.68)
addonData.refreshRouteWidget()

end

do
local notesOptions = CreateFrame("Frame")
addonData.notesOptions = notesOptions
notesOptions.name = "Beer And Pretzels: Mechanic Notes"
notesOptions:SetSize(620, 610)
local notesTitle = notesOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
addonData.notesTitle = notesTitle
notesTitle:SetPoint("TOPLEFT", 20, -20)
notesTitle:SetText("MECHANIC NOTES")
notesTitle:SetTextColor(1, 0.72, 0.34)
notesOptions.titleText = notesTitle
local notesIntro = notesOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
notesIntro:SetPoint("TOPLEFT", notesTitle, "BOTTOMLEFT", 0, -8)
notesIntro:SetWidth(570)
notesIntro:SetWordWrap(true)
notesIntro:SetText("Choose a boss and mechanic to review its response. Recognized yells, emotes, and readable casts can trigger local notes; player position is not tracked.")
local notesPanel = makeSettingsCard(notesOptions, "POSITION AND RESPONSE", 16, -88, 570, 340)
local bossChoices = {}
for bossName in pairs(addonData.raidProfiles) do
    table.insert(bossChoices, { bossName, bossName, addonData.raidProfileInstances[bossName] or "Other encounters" })
end
table.sort(bossChoices, function(a, b)
    if a[3] ~= b[3] then return a[3] < b[3] end
    return a[1] < b[1]
end)
local selectedBoss = addonData.raidProfiles.Onyxia and "Onyxia" or (bossChoices[1] and bossChoices[1][2])
addonData.selectedBoss = selectedBoss
local selectedMechanic
local refreshLearnedNotebook
local noteBodyScroll = CreateFrame("ScrollFrame", nil, notesPanel, "UIPanelScrollFrameTemplate")
noteBodyScroll:SetPoint("TOPLEFT", 18, -184)
noteBodyScroll:SetPoint("BOTTOMRIGHT", -28, 72)
noteBodyScroll:EnableMouseWheel(true)
local noteBodyChild = CreateFrame("Frame", nil, noteBodyScroll)
noteBodyChild:SetSize(500, 84)
noteBodyScroll:SetScrollChild(noteBodyChild)
noteBodyScroll:SetScript("OnMouseWheel", function(self, delta)
    local maximum = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(maximum, (self:GetVerticalScroll() or 0) - delta * 28)))
end)
local noteBody = noteBodyChild:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
noteBody:SetPoint("TOPLEFT", 0, 0)
noteBody:SetWidth(500)
noteBody:SetJustifyH("LEFT")
noteBody:SetJustifyV("TOP")
noteBody:SetWordWrap(true)
local function setMechanicNoteBody(text)
    noteBody:SetText(text or "")
    noteBodyChild:SetHeight(math.max(84, (noteBody:GetStringHeight() or 1) + 4))
    noteBodyScroll:SetVerticalScroll(0)
end
local mechanicLabel = notesPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
mechanicLabel:SetPoint("TOPLEFT", 18, -112)
mechanicLabel:SetText("Mechanic")
local mechanicMenu = CreateFrame("Frame", nil, notesPanel, "UIDropDownMenuTemplate")
mechanicMenu:SetPoint("TOPLEFT", 2, -138)
UIDropDownMenu_SetWidth(mechanicMenu, 500)
local function refreshMechanicMenu()
    local abilities = addonData.raidProfiles[selectedBoss] or {}
    local choices = {}
    for mechanicName in pairs(abilities) do table.insert(choices, mechanicName) end
    table.sort(choices)
    selectedMechanic = choices[1]
    UIDropDownMenu_Initialize(mechanicMenu, function(self, level)
        for _, mechanicName in ipairs(choices) do
            local choiceMechanic = mechanicName
            local info = UIDropDownMenu_CreateInfo()
            info.text = choiceMechanic
            info.value = choiceMechanic
            info.checked = choiceMechanic == selectedMechanic
            info.func = function()
                selectedMechanic = choiceMechanic
                UIDropDownMenu_SetSelectedValue(mechanicMenu, choiceMechanic)
                UIDropDownMenu_SetText(mechanicMenu, choiceMechanic)
                setMechanicNoteBody(abilities[choiceMechanic] or "No note available.")
                if CloseDropDownMenus then CloseDropDownMenus() end
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    UIDropDownMenu_SetSelectedValue(mechanicMenu, selectedMechanic)
    UIDropDownMenu_SetText(mechanicMenu, selectedMechanic or "No mechanics listed")
    setMechanicNoteBody(selectedMechanic and abilities[selectedMechanic] or "No confirmed mechanics are listed for this encounter.")
end
addChoice(notesPanel, "Encounter", 18, -58, bossChoices, function() return selectedBoss end, function(bossName)
    selectedBoss = bossName
    addonData.selectedBoss = bossName
    refreshMechanicMenu()
    if refreshLearnedNotebook then refreshLearnedNotebook() end
end, 500, true)
refreshMechanicMenu()
addonData.addLearnedBossChoice = function(bossName)
    if not isReadableString(bossName) then return end
    for _, choice in ipairs(bossChoices) do if choice[2] == bossName then return end end
    table.insert(bossChoices, { bossName, bossName, "Other encounters" })
    table.sort(bossChoices, function(a, b)
        if a[3] ~= b[3] then return a[3] < b[3] end
        return a[1] < b[1]
    end)
end
local showNoteButton = CreateFrame("Button", nil, notesPanel, "UIPanelButtonTemplate")
showNoteButton:SetSize(190, 30)
showNoteButton:SetPoint("BOTTOMLEFT", 18, 18)
showNoteButton:SetText("Show note on alert panel")
showNoteButton:SetScript("OnClick", function()
    local abilities = addonData.raidProfiles[selectedBoss] or {}
    if selectedMechanic and abilities[selectedMechanic] then alert(abilities[selectedMechanic]) end
end)

local learnedPanel = makeSettingsCard(notesOptions, "LOCAL RAID NOTEBOOK", 16, -444, 570, 108)
local learnedBody = learnedPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
learnedBody:SetPoint("TOPLEFT", 16, -42)
learnedBody:SetWidth(530)
learnedBody:SetJustifyH("LEFT")
learnedBody:SetWordWrap(true)
refreshLearnedNotebook = function()
    local entries = {}
    for _, profile in pairs(type(MechanicBeaconDB.learned) == "table" and MechanicBeaconDB.learned or {}) do
        if type(profile) == "table" and profile.boss == selectedBoss and (tonumber(profile.observations) or tonumber(profile.samples) or 0) > 0 then
            local line = string.format("%s — %d observed", tostring(profile.spell or ("Spell " .. tostring(profile.spellID or "?"))), tonumber(profile.observations) or tonumber(profile.samples) or 0)
            if (tonumber(profile.samples) or 0) > 0 then line = line .. string.format("; avg. %.0fs", tonumber(profile.average) or 0) end
            table.insert(entries, line)
        end
    end
    table.sort(entries)
    local shown = {}
    for i = 1, math.min(#entries, 3) do shown[i] = entries[i] end
    local summary = #entries == 0 and "No readable boss casts saved for this boss yet. Observations save to this character's SavedVariables." or table.concat(shown, "\n")
    if #entries > 3 then summary = summary .. "\n… and " .. (#entries - 3) .. " more saved casts" end
    learnedBody:SetText(summary)
end
addonData.refreshLearnedNotebook = refreshLearnedNotebook
refreshLearnedNotebook()
local notesReminder = notesOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
notesReminder:SetWidth(560)
notesReminder:SetJustifyH("LEFT")
notesReminder:SetPoint("TOPLEFT", 24, -564)
notesReminder:SetText("Readable boss cast starts are saved locally for future reference. Timing estimates need repeated observations and can be wrong; no combat-log access or mechanics are inferred.")
notesOptions:SetScript("OnShow", function() refreshLearnedNotebook() end)
end

do
-- Raid planning tools: local schedules, assignments, readiness, and manual raid controls.
addonData.raidPlanOptions = CreateFrame("Frame")
addonData.raidPlanOptions.name = "Beer And Pretzels: Raid Plan"
addonData.raidPlanOptions:SetSize(620, 640)
local raidPlanTitle = addonData.raidPlanOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
addonData.raidPlanTitle = raidPlanTitle
raidPlanTitle:SetPoint("TOPLEFT", 20, -18)
raidPlanTitle:SetText("RAID PLAN & READINESS")
raidPlanTitle:SetTextColor(1, 0.72, 0.34)
addonData.raidPlanOptions.titleText = raidPlanTitle
local raidPlanIntro = addonData.raidPlanOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
raidPlanIntro:SetPoint("TOPLEFT", raidPlanTitle, "BOTTOMLEFT", 0, -6)
raidPlanIntro:SetWidth(570)
raidPlanIntro:SetWordWrap(true)
raidPlanIntro:SetText("Plan cooldown rotations and assignments per boss. Timers are local reminders; abilities, dispels, and interrupts are never cast or assigned automatically.")
local raidPlanScroll = CreateFrame("ScrollFrame", nil, addonData.raidPlanOptions, "UIPanelScrollFrameTemplate")
raidPlanScroll:SetPoint("TOPLEFT", 14, -70)
raidPlanScroll:SetPoint("BOTTOMRIGHT", -28, 12)
raidPlanScroll:EnableMouseWheel(true)
local raidPlanChild = CreateFrame("Frame", nil, raidPlanScroll)
raidPlanChild:SetSize(560, 910)
raidPlanScroll:SetScrollChild(raidPlanChild)
raidPlanScroll:SetScript("OnMouseWheel", function(self, delta)
    local maximum = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(maximum, (self:GetVerticalScroll() or 0) - delta * 32)))
end)

local function addPlanMultiLine(parent, x, y, width, height, value)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(width, height)
    scroll:EnableMouseWheel(true)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetWidth(width - 22)
    edit:SetHeight(height)
    edit:SetMaxLetters(3000)
    edit:SetTextInsets(8, 6, 6, 6)
    edit:SetText(value or "")
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", function(self)
        local lineCount = 1
        for _ in (self:GetText() or ""):gmatch("\n") do lineCount = lineCount + 1 end
        self:SetHeight(math.max(height, lineCount * 18 + 14))
    end)
    scroll:SetScrollChild(edit)
    return edit
end
local function makeRaidPlanRecord(bossName)
    local plans = ensureSavedTable("raidPlans")
    if type(plans[bossName]) ~= "table" then plans[bossName] = {} end
    local plan = plans[bossName]
    if type(plan.schedule) ~= "string" then plan.schedule = "" end
    if type(plan.assignments) ~= "string" then plan.assignments = "" end
    if type(plan.notes) ~= "string" then plan.notes = "" end
    return plan
end
local planBoss = MechanicBeaconDB.raidPlanBoss
if type(planBoss) ~= "string" or not addonData.raidProfiles[planBoss] then planBoss = addonData.selectedBoss end
local planScheduleBox, planAssignmentsBox, planNotesBox
local planScheduleStatus, readinessStatus, autoLogStatus
local function saveRaidPlanEditors()
    if not planBoss or not planScheduleBox then return end
    local plan = makeRaidPlanRecord(planBoss)
    plan.schedule = planScheduleBox:GetText() or ""
    plan.assignments = planAssignmentsBox:GetText() or ""
    plan.notes = planNotesBox:GetText() or ""
    MechanicBeaconDB.raidPlanBoss = planBoss
end
local function loadRaidPlanEditors(bossName)
    planBoss = bossName
    MechanicBeaconDB.raidPlanBoss = bossName
    local plan = makeRaidPlanRecord(bossName)
    planScheduleBox:SetText(plan.schedule)
    planAssignmentsBox:SetText(plan.assignments)
    planNotesBox:SetText(plan.notes)
    if planScheduleStatus then planScheduleStatus:SetText("Saved plan: " .. bossName) end
end

local schedulePanel = makeSettingsCard(raidPlanChild, "COOLDOWN ROTATION & REMINDERS", 8, -2, 270, 364)
local planBossChoices = {}
for _, choice in ipairs(bossChoices) do table.insert(planBossChoices, { choice[1], choice[2], choice[3] }) end
addChoice(schedulePanel, "Encounter plan", 12, -50, planBossChoices, function() return planBoss end, function(value)
    saveRaidPlanEditors()
    loadRaidPlanEditors(value)
end, 225, true)
local scheduleHint = schedulePanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
scheduleHint:SetPoint("TOPLEFT", 16, -94)
scheduleHint:SetWidth(232)
scheduleHint:SetWordWrap(true)
scheduleHint:SetText("One reminder per line: MM:SS | player | cooldown or mechanic. Time starts when you start the schedule.")
planScheduleBox = addPlanMultiLine(schedulePanel, 12, -140, 244, 112, "")
local scheduleStartButton = CreateFrame("Button", nil, schedulePanel, "UIPanelButtonTemplate")
scheduleStartButton:SetSize(112, 26)
scheduleStartButton:SetPoint("TOPLEFT", 14, -264)
scheduleStartButton:SetText("Start schedule")
local scheduleStopButton = CreateFrame("Button", nil, schedulePanel, "UIPanelButtonTemplate")
scheduleStopButton:SetSize(98, 26)
scheduleStopButton:SetPoint("LEFT", scheduleStartButton, "RIGHT", 8, 0)
scheduleStopButton:SetText("Stop / reset")
planScheduleStatus = schedulePanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
planScheduleStatus:SetPoint("TOPLEFT", 16, -298)
planScheduleStatus:SetWidth(236)
planScheduleStatus:SetWordWrap(true)

local assignmentPanel = makeSettingsCard(raidPlanChild, "DISPEL & INTERRUPT ASSIGNMENTS", 8, -370, 270, 206)
local assignmentHint = assignmentPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
assignmentHint:SetPoint("TOPLEFT", 16, -38)
assignmentHint:SetWidth(232)
assignmentHint:SetWordWrap(true)
assignmentHint:SetText("Write one plan per line, e.g. Frost Nova | Dispel: Alex | Interrupt: Sam. These are notes, not live assignment detection.")
planAssignmentsBox = addPlanMultiLine(assignmentPanel, 12, -78, 244, 112, "")

local customNotesPanel = makeSettingsCard(raidPlanChild, "BOSS NOTES & CUSTOM WARNINGS", 8, -588, 270, 190)
local planNotesHint = customNotesPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
planNotesHint:SetPoint("TOPLEFT", 16, -38)
planNotesHint:SetWidth(232)
planNotesHint:SetText("Save a local note for this encounter, then show it on the alert panel when needed.")
planNotesBox = addPlanMultiLine(customNotesPanel, 12, -70, 244, 78, "")
local showPlanNoteButton = CreateFrame("Button", nil, customNotesPanel, "UIPanelButtonTemplate")
showPlanNoteButton:SetSize(154, 24)
showPlanNoteButton:SetPoint("BOTTOMLEFT", 14, 10)
showPlanNoteButton:SetText("Show saved note")
showPlanNoteButton:SetScript("OnClick", function()
    saveRaidPlanEditors()
    local note = makeRaidPlanRecord(planBoss).notes
    if note ~= "" then alert(note) else alert("No custom note saved for " .. planBoss) end
end)

local readinessPanel = makeSettingsCard(raidPlanChild, "BUFF & COOLDOWN READINESS", 290, -2, 270, 266)
local buffNamesLabel = readinessPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
buffNamesLabel:SetPoint("TOPLEFT", 14, -38)
buffNamesLabel:SetText("Expected buffs (comma separated)")
local buffNamesBox = CreateFrame("EditBox", nil, readinessPanel, "InputBoxTemplate")
buffNamesBox:SetSize(236, 24)
buffNamesBox:SetPoint("TOPLEFT", 16, -54)
buffNamesBox:SetAutoFocus(false)
buffNamesBox:SetMaxLetters(500)
buffNamesBox:SetText(MechanicBeaconDB.raidPlanBuffNames or "")
buffNamesBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
local cooldownNamesLabel = readinessPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
cooldownNamesLabel:SetPoint("TOPLEFT", 14, -88)
cooldownNamesLabel:SetText("Cooldown spells or IDs (comma separated)")
local cooldownNamesBox = CreateFrame("EditBox", nil, readinessPanel, "InputBoxTemplate")
cooldownNamesBox:SetSize(236, 24)
cooldownNamesBox:SetPoint("TOPLEFT", 16, -104)
cooldownNamesBox:SetAutoFocus(false)
cooldownNamesBox:SetMaxLetters(500)
cooldownNamesBox:SetText(MechanicBeaconDB.raidPlanCooldownNames or "")
cooldownNamesBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
local function splitPlanNames(value)
    local names = {}
    for name in tostring(value or ""):gmatch("[^,;\r\n]+") do
        name = name:gsub("^%s+", ""):gsub("%s+$", "")
        if name ~= "" then table.insert(names, name) end
    end
    return names
end
local function normalizePlanName(value)
    return tostring(value or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
end
local function readPlayerBuffNames()
    local found = {}
    if C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function" then
        for index = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", index)
            if not ok or not aura then break end
            local name = aura.name
            if isReadableString(name) then found[normalizePlanName(name)] = true end
        end
    elseif type(UnitBuff) == "function" then
        for index = 1, 40 do
            local ok, name = pcall(UnitBuff, "player", index)
            if not ok or not isReadableString(name) then break end
            found[normalizePlanName(name)] = true
        end
    end
    return found
end
local function getCooldownState(spellName)
    local spellKey = tonumber(spellName) or spellName
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellKey)
        if ok and type(info) == "table" then
            local startTime, duration = tonumber(info.startTime), tonumber(info.duration)
            if startTime and duration then
                if duration <= 0 or startTime <= 0 or startTime + duration <= GetTime() then return "ready" end
                return "cooling", math.max(0, math.ceil(startTime + duration - GetTime()))
            end
        end
    elseif type(GetSpellCooldown) == "function" then
        local ok, startTime, duration, enabled = pcall(GetSpellCooldown, spellKey)
        if ok and tonumber(startTime) and tonumber(duration) then
            if enabled == 0 then return "active" end
            if duration <= 0 or startTime <= 0 or startTime + duration <= GetTime() then return "ready" end
            return "cooling", math.max(0, math.ceil(startTime + duration - GetTime()))
        end
    end
    return "unknown"
end
local checkReadinessButton = CreateFrame("Button", nil, readinessPanel, "UIPanelButtonTemplate")
checkReadinessButton:SetSize(154, 26)
checkReadinessButton:SetPoint("TOPLEFT", 14, -136)
checkReadinessButton:SetText("Check readiness")
readinessStatus = readinessPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
readinessStatus:SetPoint("TOPLEFT", 16, -170)
readinessStatus:SetWidth(236)
readinessStatus:SetHeight(78)
readinessStatus:SetWordWrap(true)
checkReadinessButton:SetScript("OnClick", function()
    MechanicBeaconDB.raidPlanBuffNames = buffNamesBox:GetText() or ""
    MechanicBeaconDB.raidPlanCooldownNames = cooldownNamesBox:GetText() or ""
    local activeBuffs = readPlayerBuffNames()
    local expectedBuffs, missingBuffs = splitPlanNames(MechanicBeaconDB.raidPlanBuffNames), {}
    for _, name in ipairs(expectedBuffs) do
        if not activeBuffs[normalizePlanName(name)] then table.insert(missingBuffs, name) end
    end
    local cooldownNames, ready, cooling, unknown = splitPlanNames(MechanicBeaconDB.raidPlanCooldownNames), {}, {}, {}
    for _, spell in ipairs(cooldownNames) do
        local state, remaining = getCooldownState(spell)
        if state == "ready" then table.insert(ready, spell)
        elseif state == "cooling" then table.insert(cooling, spell .. " (" .. remaining .. "s)")
        elseif state == "active" then table.insert(cooling, spell .. " (active)")
        else table.insert(unknown, spell) end
    end
    local lines = { "Buffs: " .. (#expectedBuffs - #missingBuffs) .. "/" .. #expectedBuffs .. " present." }
    if #missingBuffs > 0 then table.insert(lines, "Missing: " .. table.concat(missingBuffs, ", ")) end
    if #cooldownNames > 0 then table.insert(lines, "Cooldowns: " .. #ready .. "/" .. #cooldownNames .. " ready.") end
    if #cooling > 0 then table.insert(lines, "On cooldown: " .. table.concat(cooling, ", ")) end
    if #unknown > 0 then table.insert(lines, "Not found: " .. table.concat(unknown, ", ")) end
    if #expectedBuffs == 0 and #cooldownNames == 0 then table.insert(lines, "Add buff and spell names above to build your checklist.") end
    readinessStatus:SetText(table.concat(lines, "\n"))
end)

local raidToolsPanel = makeSettingsCard(raidPlanChild, "GROUP TOOLS & COMBAT LOG", 290, -278, 270, 264)
local inviteHint = raidToolsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
inviteHint:SetPoint("TOPLEFT", 16, -38)
inviteHint:SetWidth(236)
inviteHint:SetText("Invite one player by name. The invite is sent only when you click the button.")
local inviteNameBox = CreateFrame("EditBox", nil, raidToolsPanel, "InputBoxTemplate")
inviteNameBox:SetSize(150, 24)
inviteNameBox:SetPoint("TOPLEFT", 16, -68)
inviteNameBox:SetAutoFocus(false)
inviteNameBox:SetMaxLetters(64)
inviteNameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
local inviteButton = CreateFrame("Button", nil, raidToolsPanel, "UIPanelButtonTemplate")
inviteButton:SetSize(76, 24)
inviteButton:SetPoint("LEFT", inviteNameBox, "RIGHT", 8, 0)
inviteButton:SetText("Invite")
local inviteStatus = raidToolsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
inviteStatus:SetPoint("TOPLEFT", 16, -98)
inviteStatus:SetWidth(236)
inviteStatus:SetWordWrap(true)
inviteButton:SetScript("OnClick", function()
    local name = (inviteNameBox:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or not name:match("^[%w%-]+$") then
        inviteStatus:SetText("Enter one character name (letters, numbers, or hyphens).")
        return
    end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if type(invite) ~= "function" then inviteStatus:SetText("This client does not expose an invite API."); return end
    local ok = pcall(invite, name)
    inviteStatus:SetText(ok and ("Invite requested for " .. name .. ".") or "Invite failed. Check group permissions and the name.")
end)
local autoLogCheck = addCheckbox(raidToolsPanel, "Enable combat logging when entering an instance", 10, -136, "autoCombatLog", function(enabled)
    if enabled then addonData.tryAutoEnableCombatLog() end
end)
autoLogCheck:SetHitRectInsets(0, -10, 0, 0)
autoLogStatus = raidToolsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
addonData.autoLogStatusText = autoLogStatus
autoLogStatus:SetPoint("TOPLEFT", 16, -174)
autoLogStatus:SetWidth(236)
autoLogStatus:SetWordWrap(true)
autoLogStatus:SetText("Off by default. When enabled, logging starts only on instance entry; it is never uploaded.")

local markerOptionsPanel = makeSettingsCard(raidPlanChild, "RAID MARKER BAR", 290, -588, 270, 286)
addCheckbox(markerOptionsPanel, "Show the floating marker bar", 10, -36, "raidMarkBarVisible", function(show)
    MechanicBeaconDB.raidMarkBarVisible = show and true or false
    if InCombatLockdown and InCombatLockdown() then
        if readinessStatus then readinessStatus:SetText("Marker bar visibility will update when combat ends.") end
    elseif addonData.raidMarkBar then
        if show then addonData.raidMarkBar:Show() else addonData.raidMarkBar:Hide() end
    end
end)
local markerHelp = markerOptionsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
markerHelp:SetPoint("TOPLEFT", 16, -66)
markerHelp:SetWidth(236)
markerHelp:SetWordWrap(true)
    markerHelp:SetText("Click a marker for mouseover or target. Press R for target Skull (replaces turn right). Group permissions apply.")
do
    local markerHotkeyOwner = CreateFrame("Frame", nil, UIParent)
    local markerHotkeyLabel = markerOptionsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    markerHotkeyLabel:SetPoint("TOPLEFT", 16, -108)
    markerHotkeyLabel:SetText("Shortcuts: click a slot, then press a modifier + key.")
    local markerHotkeyStatus = markerOptionsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    markerHotkeyStatus:SetPoint("TOPLEFT", 16, -238)
    markerHotkeyStatus:SetWidth(236)
    markerHotkeyStatus:SetWordWrap(true)

    local function applyMarkerHotkeys()
        if InCombatLockdown and InCombatLockdown() then return end
        if type(ClearOverrideBindings) ~= "function" or type(SetOverrideBindingClick) ~= "function" then
            markerHotkeyStatus:SetText("This game client does not support marker shortcuts.")
            return
        end
        ClearOverrideBindings(markerHotkeyOwner)
        for index = 1, 8 do
            local key = MechanicBeaconDB.raidMarkHotkeys[index]
            if key and key ~= "" then
                SetOverrideBindingClick(markerHotkeyOwner, true, key,
                    "BeerAndPretzelsRaidMarkButton" .. index, "LeftButton")
            end
        end
        SetOverrideBindingClick(markerHotkeyOwner, true, "R", "BeerAndPretzelsRaidMarkButton8", "LeftButton")
        markerHotkeyStatus:SetText("R clicks the visible Skull marker for your current target and replaces turn right. Other shortcuts override their keys while loaded.")
    end
    addonData.applyMarkerHotkeys = applyMarkerHotkeys
    markerHotkeyOwner:RegisterEvent("PLAYER_REGEN_ENABLED")
    markerHotkeyOwner:SetScript("OnEvent", applyMarkerHotkeys)

    local function displayKey(key)
        if not key or key == "" then return "Unbound" end
        local label = key:gsub("CTRL%-", "Ctrl+"):gsub("ALT%-", "Alt+"):gsub("SHIFT%-", "Shift+")
        return label
    end
    local modifierKeys = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
    for index = 1, 8 do
        local markerIndex = index
        local column = (index - 1) % 2
        local row = math.floor((index - 1) / 2)
        local keyButton = CreateFrame("Button", nil, markerOptionsPanel, "UIPanelButtonTemplate")
        keyButton:SetSize(108, 22)
        keyButton:SetNormalFontObject("GameFontNormalSmall")
        keyButton:SetPoint("TOPLEFT", 12 + column * 116, -126 - row * 28)
        keyButton:SetText(index .. ": " .. displayKey(MechanicBeaconDB.raidMarkHotkeys[index]))
        keyButton:SetScript("OnClick", function(self)
            if InCombatLockdown and InCombatLockdown() then
                markerHotkeyStatus:SetText("Change marker shortcuts out of combat.")
                return
            end
            self.waitingForKey = true
            self:SetText("Press key")
            self:EnableKeyboard(true)
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
        end)
        keyButton:SetScript("OnKeyDown", function(self, key)
            if not self.waitingForKey then return end
            if key == "ESCAPE" then
                self.waitingForKey = false
                self:EnableKeyboard(false)
                self:SetText(markerIndex .. ": " .. displayKey(MechanicBeaconDB.raidMarkHotkeys[markerIndex]))
                return
            end
            if modifierKeys[key] then return end
            local parts = {}
            if IsAltKeyDown and IsAltKeyDown() then table.insert(parts, "ALT") end
            if IsControlKeyDown and IsControlKeyDown() then table.insert(parts, "CTRL") end
            if IsShiftKeyDown and IsShiftKeyDown() then table.insert(parts, "SHIFT") end
            if #parts == 0 then
                markerHotkeyStatus:SetText("Use Ctrl, Alt, or Shift with the key to avoid replacing an unmodified keybind.")
                return
            end
            table.insert(parts, key)
            local binding = table.concat(parts, "-")
            for otherIndex = 1, 8 do
                if otherIndex ~= markerIndex and MechanicBeaconDB.raidMarkHotkeys[otherIndex] == binding then
                    markerHotkeyStatus:SetText("That shortcut is already assigned to marker " .. otherIndex .. ".")
                    return
                end
            end
            MechanicBeaconDB.raidMarkHotkeys[markerIndex] = binding
            self.waitingForKey = false
            self:EnableKeyboard(false)
            self:SetText(markerIndex .. ": " .. displayKey(binding))
            markerHotkeyStatus:SetText("Marker " .. markerIndex .. " shortcut set to " .. displayKey(binding) .. ".")
            applyMarkerHotkeys()
        end)
    end
end

local raidMarkBar = CreateFrame("Frame", "BeerAndPretzelsRaidMarkBar", UIParent, "BackdropTemplate")
addonData.raidMarkBar = raidMarkBar
raidMarkBar:SetSize(496, 54)
raidMarkBar:SetPoint("TOP", UIParent, "TOP", tonumber(MechanicBeaconDB.raidMarkBarX) or 0, tonumber(MechanicBeaconDB.raidMarkBarY) or -170)
raidMarkBar:SetClampedToScreen(true)
raidMarkBar:SetFrameStrata("FULLSCREEN_DIALOG")
raidMarkBar:SetFrameLevel(100)
raidMarkBar:SetMovable(true)
raidMarkBar:RegisterForDrag("LeftButton")
raidMarkBar:EnableMouse(true)
raidMarkBar:SetBackdrop(tooltipBackdrop(8))
raidMarkBar:SetBackdropColor(0.12, 0.075, 0.035, 0.42)
raidMarkBar:SetBackdropBorderColor(0.68, 0.38, 0.14, 1)
raidMarkBar:SetScript("OnDragStart", function(self) self:StartMoving() end)
raidMarkBar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local _, _, _, x, y = self:GetPoint()
    MechanicBeaconDB.raidMarkBarX, MechanicBeaconDB.raidMarkBarY = x, y
end)
local markLabels = { "STAR", "CIRCLE", "DIAMOND", "TRIANGLE", "MOON", "SQUARE", "CROSS", "SKULL" }
for index, label in ipairs(markLabels) do
    local markerLabel = label
    local markButtonTemplate = BackdropTemplateMixin and "SecureActionButtonTemplate,BackdropTemplate" or "SecureActionButtonTemplate"
    local markButton = CreateFrame("Button", "BeerAndPretzelsRaidMarkButton" .. index, raidMarkBar, markButtonTemplate)
    markButton:SetSize(40, 40)
    if markButton.SetBackdrop then
        markButton:SetBackdrop(tooltipBackdrop(5))
        markButton:SetBackdropColor(0.11, 0.075, 0.035, 0.88)
        markButton:SetBackdropBorderColor(0.72, 0.43, 0.16, 1)
    end
    markButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local markIcon = markButton:CreateTexture(nil, "OVERLAY")
    markIcon:SetSize(28, 28)
    markIcon:SetPoint("CENTER", markButton, "CENTER", 0, 0)
    markIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index)
    markButton:SetPoint("LEFT", raidMarkBar, "LEFT", 11 + (index - 1) * 42, 0)
    markButton:SetAttribute("type", "macro")
    markButton:SetAttribute("macrotext", index == 8 and "/tm 8" or ("/tm [@mouseover,exists][] " .. index))
    markButton:RegisterForClicks("AnyUp", "AnyDown")
    markButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(index == 8 and "Mark current target with Skull" or ("Mark mouseover or current target: " .. markerLabel))
        GameTooltip:Show()
    end)
    markButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local readyCheckTemplate = BackdropTemplateMixin and "SecureActionButtonTemplate,BackdropTemplate" or "SecureActionButtonTemplate"
local readyCheckButton = CreateFrame("Button", nil, raidMarkBar, readyCheckTemplate)
readyCheckButton:SetSize(132, 40)
if readyCheckButton.SetBackdrop then
    readyCheckButton:SetBackdrop(tooltipBackdrop(6))
    readyCheckButton:SetBackdropColor(0.18, 0.11, 0.045, 0.92)
    readyCheckButton:SetBackdropBorderColor(0.82, 0.50, 0.18, 1)
end
readyCheckButton:SetHighlightTexture("Interface\\Buttons\\WHITE8X8", "ADD")
local readyCheckText = readyCheckButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
readyCheckText:SetPoint("CENTER")
readyCheckText:SetText("Ready check")
readyCheckText:SetTextColor(1, 0.82, 0.39)
readyCheckButton:SetPoint("RIGHT", raidMarkBar, "RIGHT", -11, 0)

readyCheckButton:SetAttribute("type", "macro")
readyCheckButton:SetAttribute("macrotext", "/readycheck")
readyCheckButton:RegisterForClicks("AnyUp", "AnyDown")
readyCheckButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Send the game's standard group ready check")
    GameTooltip:Show()
end)
readyCheckButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
if addonData.applyMarkerHotkeys then addonData.applyMarkerHotkeys() end
if MechanicBeaconDB.raidMarkBarVisible == nil then MechanicBeaconDB.raidMarkBarVisible = true end
if MechanicBeaconDB.raidMarkBarVisible then raidMarkBar:Show() else raidMarkBar:Hide() end

local markBarVisibility = CreateFrame("Frame")
markBarVisibility:RegisterEvent("PLAYER_REGEN_ENABLED")
markBarVisibility:SetScript("OnEvent", function()
    if MechanicBeaconDB.raidMarkBarVisible then raidMarkBar:Show() else raidMarkBar:Hide() end
end)
local function parsePlanTime(value)
    local minutes, seconds = tostring(value or ""):match("^(%d+):(%d%d)$")
    if minutes and seconds then return tonumber(minutes) * 60 + tonumber(seconds) end
    local hours, mins, secs = tostring(value or ""):match("^(%d+):(%d%d):(%d%d)$")
    if hours and mins and secs then return tonumber(hours) * 3600 + tonumber(mins) * 60 + tonumber(secs) end
    return tonumber(value)
end
local function parseRaidPlanSchedule(text)
    local items = {}
    for line in tostring(text or ""):gmatch("[^\r\n]+") do
        local stamp, player, action = line:match("^%s*(.-)%s*|%s*(.-)%s*|%s*(.-)%s*$")
        local at = parsePlanTime(stamp)
        if at and at >= 0 and isReadableString(action) then
            table.insert(items, { at = at, player = player or "", action = action })
        end
    end
    table.sort(items, function(a, b) return a.at < b.at end)
    return items
end
local planTimerStart, planTimerItems, planTimerIndex
local planTimerFrame = CreateFrame("Frame")
planTimerFrame:SetScript("OnUpdate", function()
    if not planTimerStart or not planTimerItems then return end
    local item = planTimerItems[planTimerIndex]
    if not item then planTimerStart = nil; return end
    if GetTime() - planTimerStart < item.at then return end
    local prefix = item.player ~= "" and (item.player .. " — ") or ""
    alert("RAID PLAN: " .. prefix .. item.action)
    planTimerIndex = planTimerIndex + 1
    if not planTimerItems[planTimerIndex] then
        planTimerStart = nil
        if planScheduleStatus then planScheduleStatus:SetText("Schedule complete.") end
    end
end)
local function startRaidPlanSchedule(bossName)
    bossName = bossName or planBoss
    local plan = makeRaidPlanRecord(bossName)
    local items = parseRaidPlanSchedule(plan.schedule)
    if #items == 0 then
        if planScheduleStatus then planScheduleStatus:SetText("No valid schedule lines. Use MM:SS | player | cooldown or reminder.") end
        return false
    end
    planTimerItems, planTimerIndex, planTimerStart = items, 1, GetTime()
    if planScheduleStatus then planScheduleStatus:SetText("Running " .. #items .. " reminders for " .. bossName .. ".") end
    alert("Raid plan timer started for " .. bossName)
    return true
end
addonData.startRaidPlanSchedule = startRaidPlanSchedule
scheduleStartButton:SetScript("OnClick", function() saveRaidPlanEditors(); startRaidPlanSchedule(planBoss) end)
scheduleStopButton:SetScript("OnClick", function()
    planTimerStart, planTimerItems, planTimerIndex = nil, nil, nil
    if planScheduleStatus then planScheduleStatus:SetText("Schedule stopped.") end
end)
local autoStartPlanCheck = addCheckbox(schedulePanel, "Auto-start on encounter start", 10, -326, "raidPlanAutoStart")
autoStartPlanCheck:SetHitRectInsets(0, -14, 0, 0)

local inviteChanged = function(self)
    local text = self:GetText() or ""
    local clean = text:gsub("[^%w%-]", "")
    if clean ~= text then
        self:SetText(clean)
        self:SetCursorPosition(#clean)
    end
end
inviteNameBox:SetScript("OnTextChanged", inviteChanged)
loadRaidPlanEditors(planBoss)

addonData.raidPlanOptions:SetScript("OnShow", function()
    saveRaidPlanEditors()
    planScheduleStatus:SetText("Saved plan: " .. planBoss)
end)

end

-- Dedicated consumables page keeps the recommendations readable and within the settings window.
addonData.consumablesOptions = CreateFrame("Frame")
addonData.consumablesOptions.name = "Beer And Pretzels: Consumables"
addonData.consumablesOptions:SetSize(620, 640)
addonData.consumablesTitle = addonData.consumablesOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
addonData.consumablesTitle:SetPoint("TOPLEFT", 20, -20)
addonData.consumablesTitle:SetText("RAID CONSUMABLES")
addonData.consumablesTitle:SetTextColor(1, 0.72, 0.34)
addonData.consumablesOptions.titleText = addonData.consumablesTitle
addonData.consumablesIntro = addonData.consumablesOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
addonData.consumablesIntro:SetPoint("TOPLEFT", addonData.consumablesTitle, "BOTTOMLEFT", 0, -8)
addonData.consumablesIntro:SetWidth(570)
addonData.consumablesIntro:SetText("Class-aware raid prep, with role and boss selections. Recommendations are suggestions; follow your raid leader's assignments.")
addonData.consumablesPanel = makeSettingsCard(addonData.consumablesOptions, "YOUR RAID KIT", 16, -90, 570, 440)
addonData.consumableClassLabel = addonData.consumablesPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
addonData.consumableClassLabel:SetPoint("TOPLEFT", 18, -48)
addonData.consumableClassLabel:SetText("Class: " .. (select(1, UnitClass("player")) or "Unknown") .. " (detected)")
addonData.playerClassToken = select(2, UnitClass("player"))
addonData.consumableBoss = MechanicBeaconDB.consumableBoss or "Onyxia"
if not addonData.raidProfiles[addonData.consumableBoss] then addonData.consumableBoss = "Onyxia" end
addonData.consumableBody = addonData.consumablesPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
addonData.consumableBody:SetPoint("TOPLEFT", 18, -156)
addonData.consumableBody:SetWidth(530)
addonData.consumableBody:SetJustifyH("LEFT")
addonData.consumableBody:SetJustifyV("TOP")
addonData.consumableBody:SetWordWrap(true)
addonData.consumableFontPath, addonData.consumableFontSize = addonData.consumableBody:GetFont()
addonData.consumableBody:SetFont(addonData.consumableFontPath, math.max(14, addonData.consumableFontSize + 2), "")
if addonData.consumableBody.SetSpacing then addonData.consumableBody:SetSpacing(2) end
addonData.consumableItems = {
    WARRIOR = { tank = "Elixir of the Phalanx; Greater Stoneshield Potion; Savory Turtle Stew.", melee = "Elixir of the Grizzly; Distilled Firewater; damage potion; Smoked Desert Dumplings; sharpening stone." },
    PALADIN = { tank = "Tank flask/elixirs; Greater Stoneshield Potion; Savory Turtle Stew.", healer = "Flask of Distilled Wisdom; Greater Cleric's Elixir and Greater Mageblood; Major Mana Potion; Dark Rune; Sage's Tea; Wizard Oil.", melee = "Elixir of the Grizzly; damage potion; Smoked Desert Dumplings; sharpening stone." },
    HUNTER = { ranged = "Elixir of the Mongoose; damage or mana potion as needed; Swiftstrike Steak; carry the correct shot or arrow for your weapon." },
    ROGUE = { melee = "Elixir of the Mongoose; Distilled Firewater; Major Frenzy Potion; Swiftstrike Steak; sharpening stone." },
    PRIEST = { healer = "Flask of Distilled Wisdom; Greater Cleric's Elixir and Greater Mageblood; Major Mana Potion; Dark Rune; Sage's Tea; Wizard Oil.", ranged = "Shadow: Flask of Supreme Power; Greater Arcane and Shadow Power Elixirs; Major Spellblasting Potion; Lobster Stew; Wizard Oil." },
    SHAMAN = { healer = "Flask of Distilled Wisdom; Greater Cleric's Elixir and Greater Mageblood; Major Mana Potion; Dark Rune; Sage's Tea; Wizard Oil.", ranged = "Elemental: Flask of Supreme Power; Greater Arcane and Nature Power Elixirs; Major Spellblasting Potion; Lobster Stew; Wizard Oil.", melee = "Enhancement: Elixir of the Grizzly; damage potion; Smoked Desert Dumplings; sharpening stone." },
    MAGE = { ranged = "Flask of Supreme Power; Greater Arcane Elixir; Elixir of the Owl; Major Mana and Spellblasting Potions; Baked Salmon; Brilliant Wizard Oil." },
    WARLOCK = { ranged = "Flask of Supreme Power; Greater Arcane and Shadow Power Elixirs; Major Mana and Spellblasting Potions; Lobster Stew; Wizard Oil." },
    DRUID = { tank = "Bear: Flask of the Titans; Elixir of the Phalanx; Greater Stoneshield Potion; Savory Turtle Stew.", healer = "Flask of Distilled Wisdom; Greater Cleric's Elixir and Greater Mageblood; Major Mana Potion; Dark Rune; Sage's Tea; Wizard Oil.", melee = "Feral: Elixir of the Mongoose; Major Frenzy Potion; Swiftstrike Steak.", ranged = "Balance: Flask of Supreme Power; Greater Arcane Elixir; Major Mana and Spellblasting Potions; Lobster Stew; Wizard Oil." },
}
addonData.consumableRoleChoices = {
    { "Tank", "tank" }, { "Healer", "healer" }, { "Melee DPS", "melee" }, { "Ranged DPS", "ranged" },
}
if type(MechanicBeaconDB.consumableRole) ~= "string" then
    local assignedRole = type(UnitGroupRolesAssigned) == "function" and UnitGroupRolesAssigned("player") or nil
    local classDefault = (addonData.playerClassToken == "HUNTER" or addonData.playerClassToken == "MAGE" or addonData.playerClassToken == "WARLOCK") and "ranged"
        or (addonData.playerClassToken == "ROGUE") and "melee"
        or (addonData.playerClassToken == "WARRIOR") and "tank"
        or "healer"
    MechanicBeaconDB.consumableRole = assignedRole == "TANK" and "tank" or (assignedRole == "HEALER" and "healer" or classDefault)
end
addonData.currentConsumableRaid = function()
    local knownInstance = addonData.raidProfileInstances[addonData.consumableBoss]
    if knownInstance then return knownInstance end
    if addonData.consumableBoss == "Onyxia" then return "Onyxia's Lair" end
    local barrowNames = { "Chillhowl", "Khalith the Dreadspinner", "Amethrax", "Elder Tangleclaw", "Well of Sorrow", "Ravus and Darlissa", "Del'lynar Songwood", "Sonya Darkhallow", "Trash Drops" }
    for _, name in ipairs(barrowNames) do if addonData.consumableBoss == name then return "Barrow Deeps" end end
    if addonData.raidProfiles[addonData.consumableBoss] then return "Hyjal Summit" end
    return "Unknown raid"
end
addonData.refreshConsumables = function()
    local classData = addonData.consumableItems[addonData.playerClassToken] or {}
    local advice = classData[MechanicBeaconDB.consumableRole]
    if not advice and addonData.playerClassToken == "WARRIOR" then advice = classData.melee end
    if not advice and (addonData.playerClassToken == "MAGE" or addonData.playerClassToken == "WARLOCK") then advice = classData.ranged end
    if not advice and (addonData.playerClassToken == "HUNTER" or addonData.playerClassToken == "ROGUE") then advice = classData.melee or classData.ranged end
    if not advice then advice = "Choose food, a suitable flask/elixir, role-appropriate potions, and your class's weapon buff if applicable." end
    local raid = addonData.currentConsumableRaid()
    local encounter = raid == "Onyxia's Lair" and "Onyxia: Greater Fire Protection Potion is situational; it shares the 2-minute potion cooldown with mana/damage potions. Tanks take the most fire." or "No verified boss-specific protection potion is listed for this encounter. Follow your raid leader's assignments."
    local zoneFlask = raid == "Onyxia's Lair" and "For Onyxia, use a non-Natural flask suited to your build; Natural flask bonus stats only work in Hyjal/Barrow."
        or (raid == "Molten Core" and "Natural flask bonuses do not apply in Molten Core.")
        or (raid == "Unknown raid" and "Raid-specific flask effects are unknown for this observed boss.")
        or "Natural Accuracy/Aggression/Precision/Swiftness flasks gain their secondary bonus in Hyjal Summit and Barrow Deeps."
    addonData.consumableBody:SetText("Suggested kit for " .. tostring(addonData.consumableBoss) .. " (" .. raid .. "):\n" .. advice .. "\n\n" .. zoneFlask .. "\n\n" .. encounter .. "\n\nPotions share one cooldown; Dark Rune and Healthstone use a separate cooldown.")
end
addChoice(addonData.consumablesPanel, "Raid role", 348, -38, addonData.consumableRoleChoices, function() return MechanicBeaconDB.consumableRole end, function(role)
    MechanicBeaconDB.consumableRole = role
    addonData.refreshConsumables()
end, 160)
addChoice(addonData.consumablesPanel, "Encounter", 18, -92, bossChoices, function() return addonData.consumableBoss end, function(bossName)
    addonData.consumableBoss = bossName
    MechanicBeaconDB.consumableBoss = bossName
    addonData.refreshConsumables()
end, 500, true)
addonData.refreshConsumables()
addonData.consumablesOptions:SetScript("OnShow", addonData.refreshConsumables)
addonData.consumablesRulesPanel = makeSettingsCard(addonData.consumablesOptions, "QUICK RULES", 16, -546, 570, 64)
addonData.consumablesRules = addonData.consumablesRulesPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
addonData.consumablesRules:SetPoint("TOPLEFT", 16, -40)
addonData.consumablesRules:SetWidth(530)
addonData.consumablesRules:SetWordWrap(true)
addonData.consumablesRules:SetText("Food buffs last 15 minutes; elixirs 1 hour; flasks 2 hours. Check cooldowns and current client updates before a raid.")
addonData.consumablesRulesFont, addonData.consumablesRulesSize = addonData.consumablesRules:GetFont()
addonData.consumablesRules:SetFont(addonData.consumablesRulesFont, math.max(13, addonData.consumablesRulesSize + 1), "")

local lootOptions = CreateFrame("Frame")
lootOptions.name = "Beer And Pretzels: Dungeon Journal & Rolls"
lootOptions:SetSize(620, 560)
local lootTitle = lootOptions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
lootTitle:SetPoint("TOPLEFT", 20, -18)
lootTitle:SetText("DUNGEON JOURNAL & ROLLS")
lootTitle:SetTextColor(1, 0.72, 0.34)
lootOptions.titleText = lootTitle
local lootIntro = lootOptions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
lootIntro:SetPoint("TOPLEFT", lootTitle, "BOTTOMLEFT", 0, -8)
lootIntro:SetWidth(570)
lootIntro:SetWordWrap(true)
lootIntro:SetText("Select an instance and boss to browse drops and published chances.")
local lootPanel = makeSettingsCard(lootOptions, "INSTANCE / BOSS / DROPS", 16, -100, 570, 390)
local function buildDungeonJournal(parent)
    local data = type(MechanicBeaconLootData) == "table" and type(MechanicBeaconLootData.instances) == "table" and MechanicBeaconLootData.instances or {}
    local selectedInstance = 1
    local selectedBoss = 1
    addonData.journalItemRequests = addonData.journalItemRequests or {}
    local requestedItemData = addonData.journalItemRequests
    local instanceRows, bossRows, itemRows = {}, {}, {}
    local function makeJournalScroll(left, width, top, bottom, step)
        local scroll = CreateFrame("ScrollFrame", nil, parent)
        scroll:SetPoint("TOPLEFT", left, top)
        scroll:SetPoint("BOTTOMLEFT", left, bottom)
        scroll:SetWidth(width)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(width, 1)
        scroll:SetScrollChild(child)
        local bar = CreateFrame("Slider", nil, parent, "UIPanelScrollBarTemplate")
        bar:SetScript("OnValueChanged", nil)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 2, -16)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 2, 16)
        bar:SetWidth(16)
        bar:SetMinMaxValues(0, 0)
        bar:SetValueStep(step)
        bar:SetValue(0)
        bar:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value or 0) end)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(_, delta)
            local minimum, maximum = bar:GetMinMaxValues()
            bar:SetValue(math.max(minimum, math.min(maximum, bar:GetValue() - delta * step)))
        end)
        scroll.UpdateRange = function(contentHeight)
            local maximum = math.max(0, (tonumber(contentHeight) or child:GetHeight()) - scroll:GetHeight())
            bar:SetMinMaxValues(0, maximum)
            bar:SetValue(math.min(bar:GetValue(), maximum))
            bar:SetShown(maximum > 0)
        end
        return scroll, child
    end
    local instanceScroll, instanceChild = makeJournalScroll(8, 126, -62, 38, 25)
    local bossScroll, bossChild = makeJournalScroll(164, 128, -62, 38, 25)
    local itemScroll, itemChild = makeJournalScroll(328, 214, -96, 38, 48)
    local instanceHeading = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    instanceHeading:SetPoint("TOPLEFT", 14, -42)
    instanceHeading:SetText("INSTANCES")
    instanceHeading:SetTextColor(1, 0.72, 0.34)
    local bossHeading = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    bossHeading:SetPoint("TOPLEFT", 170, -42)
    bossHeading:SetText("BOSSES")
    bossHeading:SetTextColor(1, 0.72, 0.34)
    local itemHeading = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    itemHeading:SetPoint("TOPLEFT", 334, -42)
    itemHeading:SetText("DROPS")
    itemHeading:SetTextColor(1, 0.72, 0.34)
    local itemSubheading = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    itemSubheading:SetPoint("TOPLEFT", itemHeading, "BOTTOMLEFT", 0, -5)
    itemSubheading:SetWidth(205)
    itemSubheading:SetJustifyH("LEFT")
    itemSubheading:SetWordWrap(true)
    local sourceLine = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sourceLine:SetPoint("BOTTOMLEFT", 12, 10)
    sourceLine:SetWidth(540)
    sourceLine:SetJustifyH("LEFT")
    sourceLine:SetText("WowTBC.GG: Onyxia, Hyjal, Barrow. Rates not listed by source: TBD.")

    local function setShortLabel(fontString, fullText, width)
        local text = tostring(fullText or "")
        fontString:SetText(text)
        while fontString:GetStringWidth() > width and #text > 5 do
            text = text:sub(1, -2)
            fontString:SetText(text .. "...")
        end
    end
    local function fallbackIconForSlot(slot)
        local value = tostring(slot or ""):lower()
        if value:find("head", 1, true) then return "Interface\\Icons\\INV_Helmet_03" end
        if value:find("shoulder", 1, true) then return "Interface\\Icons\\INV_Shoulder_05" end
        if value:find("back", 1, true) then return "Interface\\Icons\\INV_Misc_Cape_02" end
        if value:find("neck", 1, true) or value:find("amulet", 1, true) then return "Interface\\Icons\\INV_Jewelry_Necklace_06" end
        if value:find("finger", 1, true) or value:find("ring", 1, true) then return "Interface\\Icons\\INV_Jewelry_Ring_03" end
        if value:find("chest", 1, true) then return "Interface\\Icons\\INV_Chest_Cloth_21" end
        if value:find("waist", 1, true) or value:find("belt", 1, true) then return "Interface\\Icons\\INV_Belt_06" end
        if value:find("legs", 1, true) then return "Interface\\Icons\\INV_Pants_06" end
        if value:find("hands", 1, true) then return "Interface\\Icons\\INV_Gauntlets_04" end
        if value:find("wrist", 1, true) then return "Interface\\Icons\\INV_Bracer_05" end
        if value:find("feet", 1, true) then return "Interface\\Icons\\INV_Boots_05" end
        if value:find("shield", 1, true) then return "Interface\\Icons\\INV_Shield_06" end
        if value:find("relic", 1, true) or value:find("totem", 1, true) then return "Interface\\Icons\\INV_Misc_Totem_01" end
        if value:find("trinket", 1, true) then return "Interface\\Icons\\INV_Misc_EngGizmos_19" end
        if value:find("quest", 1, true) then return "Interface\\Icons\\INV_Misc_Note_01" end
        if value:find("wand", 1, true) then return "Interface\\Icons\\INV_Wand_05" end
        if value:find("bow", 1, true) or value:find("ranged", 1, true) then return "Interface\\Icons\\INV_Weapon_Bow_05" end
        if value:find("two-hand", 1, true) or value:find("two hand", 1, true) then return "Interface\\Icons\\INV_Weapon_Halberd_05" end
        if value:find("one-hand", 1, true) or value:find("main hand", 1, true) or value:find("off hand", 1, true) then return "Interface\\Icons\\INV_Sword_04" end
        if value:find("thrown", 1, true) or value:find("dagger", 1, true) then return "Interface\\Icons\\INV_Weapon_ShortBlade_10" end
        return "Interface\\Icons\\INV_Misc_Gear_01"
    end
    local function makeJournalRow(parentFrame, width, height)
        local row = CreateFrame("Button", nil, parentFrame, "BackdropTemplate")
        row:SetSize(width, height)
        row:SetBackdrop(tooltipBackdrop(6))
        row:SetBackdropColor(0.09, 0.05, 0.025, 0.58)
        row:SetBackdropBorderColor(0.35, 0.21, 0.10, 0.45)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", 7, 0)
        row.label:SetWidth(width - 14)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        return row
    end

    local function clearRows(rows)
        for index = 1, #rows do rows[index]:Hide() end
    end
    local function updateItems()
        clearRows(itemRows)
        local instance = data[selectedInstance]
        local boss = instance and instance.bosses and instance.bosses[selectedBoss]
        if not boss then
            itemSubheading:SetText("Select a boss to view drops.")
            itemChild:SetHeight(1)
            itemScroll.UpdateRange(1)
            return
        end
        local profileBoss = bossProfileForSender(boss.name) or boss.name
        local lootHistory = ensureSavedTable("lootHistory")
        local log = lootHistory[profileBoss]
        local recordedItems = type(log) == "table" and type(log.items) == "table" and log.items or {}
        local kills = type(log) == "table" and (tonumber(log.kills) or 0) or 0
        local shownItems, seen = {}, {}
        for _, item in ipairs(boss.items or {}) do
            local rowItem = { name = item.name, slot = item.slot, chance = item.chance or "TBD", itemID = item.itemID, icon = item.icon, quality = item.quality, itemLevel = item.itemLevel, stats = item.stats, source = instance.source }
            local itemKey = item.itemID and tostring(item.itemID)
            if itemKey and type(recordedItems[itemKey]) == "table" then
                rowItem.localData = recordedItems[itemKey]
                seen[itemKey] = true
            end
            table.insert(shownItems, rowItem)
        end
        for itemKey, item in pairs(recordedItems) do
            if type(item) == "table" and not seen[itemKey] then
                local itemName = item.name
                if not itemName and type(item.link) == "string" then itemName = item.link:match("|h%[(.-)%]|h") end
                if not itemName and type(GetItemInfo) == "function" and item.itemID then
                    local ok, result = pcall(GetItemInfo, item.itemID)
                    if ok and isReadableString(result) then itemName = result end
                end
                table.insert(shownItems, { name = itemName or ("Item " .. tostring(item.itemID or itemKey)), itemID = item.itemID, link = item.link, chance = "TBD", source = "Observed", localData = item })
            end
        end
        itemSubheading:SetText(instance.name .. " / " .. boss.name .. "\n" .. #shownItems .. " items  |  " .. kills .. " recorded kills")
        local rowHeight = 48
        itemChild:SetWidth(214)
        itemChild:SetHeight(math.max(1, #shownItems * rowHeight))
        itemScroll.UpdateRange(itemChild:GetHeight())
        for index, item in ipairs(shownItems) do
            local itemData = item
            local row = itemRows[index]
            if not row then
                row = CreateFrame("Button", nil, itemChild)
                row:SetSize(212, rowHeight)
                row.card = row:CreateTexture(nil, "BACKGROUND")
                row.card:SetPoint("TOPLEFT", 1, -2)
                row.card:SetPoint("BOTTOMRIGHT", -1, 2)
                row.card:SetTexture("Interface\\Buttons\\WHITE8X8")
                row.card:SetVertexColor(0.24, 0.14, 0.07, 0.92)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(34, 34)
                row.icon:SetPoint("LEFT", 3, 0)
                row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -2)
                row.name:SetWidth(166)
                row.name:SetJustifyH("LEFT")
                row.name:SetWordWrap(false)
                row.chance = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.chance:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
                row.chance:SetWidth(166)
                row.chance:SetJustifyH("LEFT")
                row.chance:SetWordWrap(false)
                row.chance:SetTextColor(0.88, 0.75, 0.52)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                itemRows[index] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 2, -((index - 1) * rowHeight))
            setShortLabel(row.name, itemData.name or "TBD", 166)
            local localData = itemData.localData
            local chanceText = (itemData.slot and itemData.slot ~= "" and (itemData.slot .. "  |  ") or "") .. tostring(itemData.chance or "TBD")
            if localData then chanceText = chanceText .. "  |  seen " .. tostring(tonumber(localData.drops) or 0) end
            row.chance:SetText(chanceText)
            if itemData.itemID and not requestedItemData[itemData.itemID] and type(C_Item) == "table" and type(C_Item.RequestLoadItemDataByID) == "function" then
                requestedItemData[itemData.itemID] = true
                pcall(C_Item.RequestLoadItemDataByID, itemData.itemID)
            end
            local iconPath = isReadableString(itemData.icon) and ("Interface\\Icons\\" .. itemData.icon) or nil
            local itemQuality
            if not iconPath and itemData.itemID and type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
                local ok, iconResult = pcall(C_Item.GetItemIconByID, itemData.itemID)
                if ok and isReadableValue(iconResult) and (type(iconResult) == "string" or type(iconResult) == "number") then iconPath = iconResult end
            end
            if not iconPath and itemData.itemID and type(GetItemIcon) == "function" then
                local ok, iconResult = pcall(GetItemIcon, itemData.itemID)
                if ok and isReadableValue(iconResult) and (type(iconResult) == "string" or type(iconResult) == "number") then iconPath = iconResult end
            end
            if not iconPath and itemData.itemID and type(GetItemInfoInstant) == "function" then
                local ok, _, _, _, _, instantIcon = pcall(GetItemInfoInstant, itemData.itemID)
                if ok and isReadableValue(instantIcon) and (type(instantIcon) == "string" or type(instantIcon) == "number") then iconPath = instantIcon end
            end
            local itemLink = itemData.link or (localData and localData.link)
            if itemData.itemID and type(GetItemInfo) == "function" then
                local ok, _, foundLink, foundQuality, _, _, _, _, _, _, foundIcon = pcall(GetItemInfo, itemData.itemID)
                if ok and isReadableString(foundLink) then itemLink = itemLink or foundLink end
                if ok and isReadableValue(foundQuality) and type(foundQuality) == "number" then itemQuality = foundQuality end
                if ok and isReadableValue(foundIcon) and (type(foundIcon) == "string" or type(foundIcon) == "number") then iconPath = iconPath or foundIcon end
            end
            row.icon:SetTexture(iconPath or fallbackIconForSlot(itemData.slot))
            row.name:SetTextColor(0.94, 0.84, 0.68)
            if itemQuality and type(GetItemQualityColor) == "function" then
                local colorOK, red, green, blue = pcall(GetItemQualityColor, itemQuality)
                if colorOK and isReadableValue(red) and isReadableValue(green) and isReadableValue(blue) then
                    row.name:SetTextColor(red, green, blue)
                end
            end
            row.itemID = itemData.itemID
            row.itemLink = itemLink
            row.itemName = itemData.name or "TBD"
            row.itemSlot = itemData.slot or ""
            row.itemChance = itemData.chance or "TBD"
            row.itemQuality = itemQuality
            row.itemRarity = itemData.quality
            row.itemLevel = itemData.itemLevel
            row.itemStats = itemData.stats
            if not isReadableString(itemLink) and itemData.itemID then
                local linkColor = ({ poor = "ff9d9d9d", common = "ffffffff", uncommon = "ff1eff00", rare = "ff0070dd", epic = "ffa335ee", legendary = "ffff8000" })[itemData.quality or ""] or "ffffffff"
                itemLink = "|c" .. linkColor .. "|Hitem:" .. tostring(itemData.itemID) .. "|h[" .. tostring(itemData.name or "Item") .. "]|h|r"
                row.itemLink = itemLink
            end
            row:EnableMouse(true)
            row:SetScript("OnClick", function(self)
                if type(IsModifiedClick) ~= "function" or not isReadableString(self.itemLink) then return end
                if not IsModifiedClick("CHATLINK") and not IsModifiedClick("DRESSUP") then return end
                if type(HandleModifiedItemClick) == "function" then
                    pcall(HandleModifiedItemClick, self.itemLink)
                elseif IsModifiedClick("DRESSUP") and type(DressUpItemLink) == "function" then
                    pcall(DressUpItemLink, self.itemLink)
                elseif type(ChatEdit_InsertLink) == "function" then
                    pcall(ChatEdit_InsertLink, self.itemLink)
                end
            end)
            row:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                if type(self.itemStats) == "table" and #self.itemStats > 0 then
                    GameTooltip:ClearLines()
                    local rarityColors = {
                        poor = { 0.62, 0.62, 0.62 }, common = { 1, 1, 1 }, uncommon = { 0.12, 1, 0 },
                        rare = { 0, 0.44, 0.87 }, epic = { 0.64, 0.21, 0.93 }, legendary = { 1, 0.5, 0 },
                    }
                    local titleColor = rarityColors[self.itemRarity or ""] or { 1, 0.82, 0.35 }
                    if self.itemQuality and type(GetItemQualityColor) == "function" then
                        local colorOK, red, green, blue = pcall(GetItemQualityColor, self.itemQuality)
                        if colorOK and isReadableValue(red) and isReadableValue(green) and isReadableValue(blue) then titleColor = { red, green, blue } end
                    end
                    GameTooltip:SetText(self.itemName, titleColor[1], titleColor[2], titleColor[3])
                    if self.itemSlot ~= "" then GameTooltip:AddLine(self.itemSlot, 0.9, 0.8, 0.62) end
                    GameTooltip:AddLine("Drop chance: " .. self.itemChance, 0.9, 0.8, 0.62)
                    for _, statLine in ipairs(self.itemStats) do
                        if isReadableString(statLine) then GameTooltip:AddLine(statLine, 1, 1, 1, true) end
                    end
                    GameTooltip:AddLine("Shift-click to link in chat", 0.88, 0.72, 0.48)
                    GameTooltip:Show()
                    return
                end
                local function hasItemDetails()
                    if type(GameTooltip.NumLines) ~= "function" then return false end
                    local ok, count = pcall(GameTooltip.NumLines, GameTooltip)
                    return ok and isReadableValue(count) and count > 1
                end
                local shown = false
                local function tryHyperlink(link)
                    if type(GameTooltip.SetHyperlink) ~= "function" then return false end
                    GameTooltip:ClearLines()
                    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
                    return ok and hasItemDetails()
                end
                if isReadableString(self.itemLink) and GameTooltip.SetHyperlink then
                    shown = tryHyperlink(self.itemLink)
                end
                if not shown and self.itemID and GameTooltip.SetHyperlink then
                    shown = tryHyperlink("item:" .. tostring(self.itemID))
                end
                if not shown and self.itemID and GameTooltip.SetItemByID then
                    GameTooltip:ClearLines()
                    local ok = pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
                    shown = ok and hasItemDetails()
                end
                if not shown then
                    GameTooltip:ClearLines()
                    local red, green, blue = 1, 0.82, 0.35
                    if self.itemQuality and type(GetItemQualityColor) == "function" then
                        local colorOK, itemRed, itemGreen, itemBlue = pcall(GetItemQualityColor, self.itemQuality)
                        if colorOK and isReadableValue(itemRed) and isReadableValue(itemGreen) and isReadableValue(itemBlue) then
                            red, green, blue = itemRed, itemGreen, itemBlue
                        end
                    end
                    GameTooltip:SetText(self.itemName, red, green, blue)
                    if self.itemSlot ~= "" then GameTooltip:AddLine("Slot: " .. self.itemSlot, 0.9, 0.8, 0.62) end
                    GameTooltip:AddLine("Drop chance: " .. self.itemChance, 0.9, 0.8, 0.62)
                    if self.itemID then GameTooltip:AddLine("Item ID: " .. tostring(self.itemID), 0.65, 0.65, 0.65) end
                    GameTooltip:AddLine("Shift-click to link in chat", 0.88, 0.72, 0.48)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            row:Show()
        end
    end
    local function updateBosses()
        clearRows(bossRows)
        local instance = data[selectedInstance]
        local bosses = instance and instance.bosses or {}
        bossChild:SetHeight(math.max(1, #bosses * 25))
        bossScroll.UpdateRange(bossChild:GetHeight())
        for index, boss in ipairs(bosses) do
            local bossIndex = index
            local row = bossRows[index]
            if not row then row = makeJournalRow(bossChild, 128, 23); bossRows[index] = row end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 1, -((index - 1) * 25))
            setShortLabel(row.label, boss.name, 114)
            row.fullName = boss.name
            row:SetScript("OnClick", function() selectedBoss = bossIndex; updateBosses() end)
            row:SetScript("OnEnter", function(self)
                if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.fullName); GameTooltip:Show() end
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            if bossIndex == selectedBoss then
                row:SetBackdropColor(0.42, 0.19, 0.055, 0.9)
                row:SetBackdropBorderColor(0.86, 0.55, 0.2, 0.9)
                row.label:SetTextColor(1, 0.78, 0.42)
            else
                row:SetBackdropColor(0.09, 0.05, 0.025, 0.58)
                row:SetBackdropBorderColor(0.35, 0.21, 0.10, 0.45)
                row.label:SetTextColor(0.94, 0.84, 0.68)
            end
            row:Show()
        end
        updateItems()
    end
    local function updateInstances()
        clearRows(instanceRows)
        instanceChild:SetHeight(math.max(1, #data * 25))
        instanceScroll.UpdateRange(instanceChild:GetHeight())
        for index, instance in ipairs(data) do
            local instanceIndex = index
            local row = instanceRows[index]
            if not row then row = makeJournalRow(instanceChild, 126, 23); instanceRows[index] = row end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 1, -((index - 1) * 25))
            setShortLabel(row.label, instance.name, 112)
            row.fullName = instance.name
            row.instanceKind = instance.kind
            row:SetScript("OnClick", function() selectedInstance = instanceIndex; selectedBoss = 1; updateBosses() end)
            row:SetScript("OnEnter", function(self)
                if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.instanceKind .. ": " .. self.fullName); GameTooltip:Show() end
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            if instanceIndex == selectedInstance then
                row:SetBackdropColor(0.42, 0.19, 0.055, 0.9)
                row:SetBackdropBorderColor(0.86, 0.55, 0.2, 0.9)
                row.label:SetTextColor(1, 0.78, 0.42)
            else
                row:SetBackdropColor(0.09, 0.05, 0.025, 0.58)
                row:SetBackdropBorderColor(0.35, 0.21, 0.10, 0.45)
                row.label:SetTextColor(0.94, 0.84, 0.68)
            end
            row:Show()
        end
        updateBosses()
    end
    addonData.refreshLootView = function() updateItems() end
    if #data == 0 then sourceLine:SetText("Loot data file missing. Reinstall the addon package to restore the journal.") else updateInstances() end
end
buildDungeonJournal(lootPanel)
lootOptions:SetScript("OnShow", function() if addonData.refreshLootView then addonData.refreshLootView() end end)

local rollsPanel = makeSettingsCard(lootOptions, "ROLL SESSION", 16, -100, 570, 390)
rollsPanel:Hide()
local rollItemLabel = rollsPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
rollItemLabel:SetPoint("TOPLEFT", 18, -46)
rollItemLabel:SetText("Item / reason")
local rollItemBox = CreateFrame("EditBox", nil, rollsPanel, "InputBoxTemplate")
rollItemBox:SetSize(150, 26)
rollItemBox:SetPoint("TOPLEFT", 18, -58)
rollItemBox:SetAutoFocus(false)
rollItemBox:SetText(addonData.lootRollSession.item or "")
local rollItemLinkCaptureUntil
local rollStatus = rollsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
rollStatus:SetPoint("TOPLEFT", 18, -90)
rollStatus:SetWidth(530)
rollStatus:SetJustifyH("LEFT")
local function setRollItemLink(itemLink)
    if type(itemLink) ~= "string" or not itemLink:find("|Hitem:", 1, true) then return false end
    local itemName = itemLink:match("|h%[(.-)%]|h") or itemLink
    rollItemBox:SetText(itemName)
    rollItemBox:SetCursorPosition(rollItemBox:GetNumLetters())
    rollItemLinkCaptureUntil = nil
    rollStatus:SetText("Item link added. Click Start new roll when ready.")
    return true
end
rollItemBox:SetScript("OnEditFocusGained", function()
    rollItemLinkCaptureUntil = GetTime() + 30
    rollStatus:SetText("Ready. Shift-click a bag item to add it to this roll.")
end)
rollItemBox:SetScript("OnEscapePressed", function(self)
    rollItemLinkCaptureUntil = nil
    self:ClearFocus()
end)
rollItemBox:SetScript("OnEnterPressed", function(self)
    rollItemLinkCaptureUntil = nil
    self:ClearFocus()
end)
rollItemBox:SetScript("OnReceiveDrag", function(self)
    local cursorType, _, itemLink = GetCursorInfo()
    if cursorType == "item" and setRollItemLink(itemLink) and ClearCursor then ClearCursor() end
end)
if ChatEdit_InsertLink and hooksecurefunc then
    hooksecurefunc("ChatEdit_InsertLink", function(itemLink)
        if not rollsPanel:IsVisible() then return end
        local focused = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if focused and focused ~= rollItemBox then return end
        local armed = rollItemLinkCaptureUntil and GetTime() <= rollItemLinkCaptureUntil
        if focused == rollItemBox or armed or not focused then setRollItemLink(itemLink) end
    end)
end
local rollScroll = CreateFrame("ScrollFrame", nil, rollsPanel, "UIPanelScrollFrameTemplate")
rollScroll:SetPoint("TOPLEFT", 12, -108)
rollScroll:SetPoint("BOTTOMRIGHT", -28, 38)
local rollScrollChild = CreateFrame("Frame", nil, rollScroll)
rollScrollChild:SetSize(520, 1)
rollScroll:SetScrollChild(rollScrollChild)
local rollRows, rollEmptyText = {}, nil
addonData.refreshRollView = function()
    local entries = {}
    if addonData.lootRollSession.showHistory then
        for index = #MechanicBeaconDB.rollHistory, 1, -1 do
            local record = MechanicBeaconDB.rollHistory[index]
            if type(record) == "table" then
                table.insert(entries, {
                    history = true,
                    item = record.item or "Unlabeled item",
                    name = record.winner or "Unknown",
                    value = tonumber(record.value) or 0,
                    time = tonumber(record.time),
                })
            end
        end
    else
        for playerName, result in pairs(addonData.lootRollSession.rolls) do
            if type(result) == "table" then table.insert(entries, { name = playerName, value = tonumber(result.value) or 0, min = result.min, max = result.max, attempts = result.attempts or 1 }) end
        end
        table.sort(entries, function(a, b) if a.value == b.value then return a.name < b.name end return a.value > b.value end)
    end
    local status
    if addonData.lootRollSession.showHistory then
        status = "Confirmed local awards · " .. #entries .. " saved"
    else
        status = (addonData.lootRollSession.active and "Collecting rolls" or "Session paused") .. " · " .. #entries .. " players"
        if addonData.lootRollSession.item ~= "" then status = status .. " · " .. addonData.lootRollSession.item end
        if addonData.lootRollSession.selectedWinner then status = status .. " · Selected: " .. addonData.lootRollSession.selectedWinner end
    end
    rollStatus:SetText(status)
    rollScrollChild:SetHeight(math.max(1, #entries * 24))
    for index, entry in ipairs(entries) do
        local row = rollRows[index]
        if not row then
            row = CreateFrame("Button", nil, rollScrollChild, "UIPanelButtonTemplate")
            row:SetSize(500, 22)
            rollRows[index] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 4, -(index - 1) * 24)
        if entry.history then
            local when = entry.time and date("%Y-%m-%d", entry.time) or "local log"
            row:SetText(string.format("%s  ·  %s  ·  %d", when, entry.item, entry.value))
            row:SetScript("OnClick", nil)
        else
            local prefix = addonData.lootRollSession.selectedWinner == entry.name and "★ " or ""
            row:SetText(string.format("%s%02d. %-24s  %3d  (%d–%d)  ·  %d roll%s",
                prefix, index, entry.name, entry.value, entry.min or 1, entry.max or 100,
                entry.attempts, entry.attempts == 1 and "" or "s"))
            local playerName = entry.name
            row:SetScript("OnClick", function()
                addonData.lootRollSession.selectedWinner = playerName
                addonData.lootRollSession.showHistory = false
                addonData.refreshRollView()
            end)
        end
        row:Show()
    end
    for index = #entries + 1, #rollRows do rollRows[index]:Hide() end
    if #entries == 0 then
        if not rollEmptyText then
            rollEmptyText = rollScrollChild:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            rollEmptyText:SetPoint("TOPLEFT", 8, -8)
            rollEmptyText:SetWidth(490)
            rollEmptyText:SetJustifyH("LEFT")
        end
        rollEmptyText:SetText(addonData.lootRollSession.showHistory and "No winners confirmed yet." or "No rolls yet. Click Start, then have players type /roll.")
        rollEmptyText:Show()
    elseif rollEmptyText then
        rollEmptyText:Hide()
    end
end
local rollStartButton = CreateFrame("Button", nil, rollsPanel, "UIPanelButtonTemplate")
rollStartButton:SetSize(90, 26)
rollStartButton:SetPoint("LEFT", rollItemBox, "RIGHT", 8, 0)
rollStartButton:SetText("Start new roll")
rollStartButton:SetScript("OnClick", function()
    addonData.lootRollSession.item = rollItemBox:GetText() or ""
    addonData.lootRollSession.rolls = {}
    addonData.lootRollSession.selectedWinner = nil
    addonData.lootRollSession.showHistory = false
    addonData.lootRollSession.active = true
    addonData.refreshRollView()
end)
local rollStopButton = CreateFrame("Button", nil, rollsPanel, "UIPanelButtonTemplate")
rollStopButton:SetSize(66, 26)
rollStopButton:SetPoint("LEFT", rollStartButton, "RIGHT", 6, 0)
rollStopButton:SetText("Pause")
rollStopButton:SetScript("OnClick", function() addonData.lootRollSession.active = false; addonData.refreshRollView() end)
local rollConfirmButton = CreateFrame("Button", nil, rollsPanel, "UIPanelButtonTemplate")
rollConfirmButton:SetSize(112, 26)
rollConfirmButton:SetPoint("LEFT", rollStopButton, "RIGHT", 6, 0)
rollConfirmButton:SetText("Confirm winner")
rollConfirmButton:SetScript("OnClick", function()
    if addonData.lootRollSession.showHistory then
        rollStatus:SetText("Switch back to the live session before confirming a winner.")
        return
    end
    local sorted = {}
    for playerName, result in pairs(addonData.lootRollSession.rolls) do if type(result) == "table" then table.insert(sorted, { name = playerName, value = tonumber(result.value) or 0 }) end end
    table.sort(sorted, function(a, b) if a.value == b.value then return a.name < b.name end return a.value > b.value end)
    local winnerName, winningValue = addonData.lootRollSession.selectedWinner, nil
    if winnerName then
        local result = addonData.lootRollSession.rolls[winnerName]
        winningValue = result and tonumber(result.value)
    elseif sorted[1] then
        if sorted[2] and sorted[2].value == sorted[1].value then
            rollStatus:SetText("Top roll is tied. Select a player row to confirm the council's choice.")
            return
        end
        winnerName, winningValue = sorted[1].name, sorted[1].value
    end
    if not winnerName or not winningValue then
        rollStatus:SetText("Select a roll result first; nothing was recorded.")
        return
    end
    local getTime = type(GetServerTime) == "function" and GetServerTime or time
    table.insert(MechanicBeaconDB.rollHistory, {
        item = addonData.lootRollSession.item ~= "" and addonData.lootRollSession.item or "Unlabeled item",
        winner = winnerName,
        value = winningValue,
        time = getTime(),
        rollCount = #sorted,
    })
    while #MechanicBeaconDB.rollHistory > 100 do table.remove(MechanicBeaconDB.rollHistory, 1) end
    addonData.lootRollSession.active = false
    addonData.lootRollSession.lastWinner = winnerName
    addonData.lootRollSession.rolls = {}
    addonData.lootRollSession.selectedWinner = nil
    addonData.lootRollSession.showHistory = true
    addonData.refreshRollView()
end)
local rollHistoryButton = CreateFrame("Button", nil, rollsPanel, "UIPanelButtonTemplate")
rollHistoryButton:SetSize(78, 26)
rollHistoryButton:SetPoint("LEFT", rollConfirmButton, "RIGHT", 6, 0)
rollHistoryButton:SetText("History")
rollHistoryButton:SetScript("OnClick", function()
    addonData.lootRollSession.showHistory = not addonData.lootRollSession.showHistory
    addonData.refreshRollView()
end)
local rollHelp = rollsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
rollHelp:SetPoint("BOTTOMLEFT", 18, 12)
rollHelp:SetWidth(530)
rollHelp:SetWordWrap(true)
rollHelp:SetText("While Roll Session is open, Shift-click a bag item to add its link here. Select a roll row and Confirm to record the winner; players roll themselves.")
addonData.refreshRollView()

local lootSubtabButtons = {}
local selectLootSubtab
for _, spec in ipairs({
    { key = "loot", text = "Dungeon Journal", x = 18, width = 112 },
    { key = "rolls", text = "Roll Session", x = 138, width = 124 },
}) do
    local key = spec.key
    local button = CreateFrame("Button", nil, lootOptions, "UIPanelButtonTemplate")
    button:SetSize(spec.width, 24)
    button:SetPoint("TOPLEFT", spec.x, -68)
    button:SetText(spec.text)
    button:SetScript("OnClick", function() selectLootSubtab(key) end)
    lootSubtabButtons[key] = button
end
selectLootSubtab = function(key)
    if key ~= "rolls" then key = "loot" end
    if key == "loot" then lootPanel:Show(); rollsPanel:Hide() else lootPanel:Hide(); rollsPanel:Show() end
    for tabKey, button in pairs(lootSubtabButtons) do
        if tabKey == key then button:Disable() else button:Enable() end
    end
end
selectLootSubtab("loot")

addonData.alertsScroll = CreateFrame("ScrollFrame", nil, options, "UIPanelScrollFrameTemplate")
addonData.alertsScroll:SetPoint("TOPLEFT", options, "TOPLEFT", 0, -96)
addonData.alertsScroll:SetSize(620, 620)
addonData.alertsScroll:EnableMouseWheel(true)
addonData.alertsScroll:SetScript("OnMouseWheel", function(self, delta)
    local maximum = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(maximum, (self:GetVerticalScroll() or 0) - delta * 42)))
end)
addonData.mainPage = CreateFrame("Frame", nil, addonData.alertsScroll)
addonData.mainPage:SetSize(588, 620)
addonData.mainPage:SetPoint("TOPLEFT", addonData.alertsScroll, "TOPLEFT", 0, 0)
addonData.alertsScroll:SetScrollChild(addonData.mainPage)
alertPanel:SetParent(addonData.mainPage)
alertPanel:ClearAllPoints()
alertPanel:SetPoint("TOPLEFT", 2, 0)
visualPanel:SetParent(addonData.mainPage)
visualPanel:ClearAllPoints()
visualPanel:SetPoint("TOPLEFT", alertPanel, "TOPRIGHT", 12, 0)
controlsPanel:SetParent(addonData.mainPage)
controlsPanel:ClearAllPoints()
controlsPanel:SetPoint("TOPLEFT", 2, -372)
addonData.moreAlertsOptions = CreateFrame("Frame", nil, options)
addonData.moreAlertsOptions:SetSize(588, 560)
addonData.raidAlertsPanel = CreateFrame("Frame", nil, addonData.moreAlertsOptions, "BackdropTemplate")
addonData.raidAlertsPanel:SetPoint("TOPLEFT", 16, -16)
addonData.raidAlertsPanel:SetSize(564, 260)
addonData.raidAlertsPanel:SetBackdrop(tooltipBackdrop(12))
addonData.raidAlertsPanel:SetBackdropColor(0.14, 0.082, 0.035, 0.84)
addonData.raidAlertsPanel:SetBackdropBorderColor(0.62, 0.34, 0.12, 1)
addonData.raidAlertsPanel.tavernCard = true
addonData.raidAlertsTitle = addonData.raidAlertsPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
addonData.raidAlertsTitle:SetPoint("TOPLEFT", 16, -12)
addonData.raidAlertsTitle:SetText("MORE DUNGEON & RAID ALERTS")
addonData.raidAlertsTitle:SetTextColor(1, 0.72, 0.34)
addonData.addTavernHeader(addonData.raidAlertsPanel, addonData.raidAlertsTitle)
addCheckbox(addonData.raidAlertsPanel, "Interruptible enemy cast alerts", 10, -38, "interruptAlerts")
addCheckbox(addonData.raidAlertsPanel, "Encounter start/end notices", 10, -65, "encounterNotices")
addCheckbox(addonData.raidAlertsPanel, "Generic boss HP threshold", 10, -92, "genericBossHPAlerts")
addCheckbox(addonData.raidAlertsPanel, "Warn when a boss targets you", 10, -119, "bossTargetAlerts")
addCheckbox(addonData.raidAlertsPanel, "Learned cast timing estimates", 302, -119, "predict")
addSlider(addonData.raidAlertsPanel, "Health threshold", 302, -37, 10, 90, 5, "genericBossHPPercent", function(v) return tostring(v) .. "%" end, nil, 220)
addonData.raidAlertsHelp = addonData.raidAlertsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
addonData.raidAlertsHelp:SetPoint("TOPLEFT", 14, -166)
addonData.raidAlertsHelp:SetWidth(532)
addonData.raidAlertsHelp:SetWordWrap(true)
addonData.raidAlertsHelp:SetText("Standalone cast alerts use boss unit events. Interrupt warnings require visible, interruptible casts. Boss-target alerts skip assigned tanks. Learned timing estimates require repeated observations.")
addonData.tabPages = {
    alerts = addonData.alertsScroll,
    filters = addonData.contentOptions,
    look = appearanceOptions,
    customize = addonData.customizeOptions,
    more = addonData.moreAlertsOptions,
    route = addonData.routeOptions,
    notes = addonData.notesOptions,
    plan = addonData.raidPlanOptions,
    consumables = addonData.consumablesOptions,
    loot = lootOptions,
}
for tabName, page in pairs(addonData.tabPages) do
    if tabName ~= "alerts" then
        page:SetParent(options)
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", options, "TOPLEFT", 0, -96)
    end
    page:Hide()
end
addonData.tabButtons = {}
local tabX = 18
for _, spec in ipairs({
    { key = "alerts", text = "Alerts", width = 54 },
    { key = "filters", text = "Filters", width = 54 },
    { key = "look", text = "Look", width = 52 },
    { key = "route", text = "Route", width = 54 },
    { key = "plan", text = "Plan", width = 48 },
    { key = "notes", text = "Notes", width = 56 },
    { key = "consumables", text = "Cons.", width = 56 },
    { key = "loot", text = "Journal", width = 58 },
    { key = "customize", text = "Custom", width = 62 },
    { key = "more", text = "More", width = 58 },
}) do
    local button = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
    local tabKey = spec.key
    button:SetSize(spec.width, 24)
    button:SetPoint("TOPLEFT", tabX, -62)
    button:SetFrameLevel(options:GetFrameLevel() + 50)
    button:SetText(spec.text)
    button:SetScript("OnClick", function() addonData.selectSettingsTab(tabKey) end)
    addonData.tabButtons[tabKey] = button
    tabX = tabX + spec.width + 4
end
addonData.selectSettingsTab = function(tabKey)
    if not addonData.tabPages[tabKey] then tabKey = "alerts" end
    MechanicBeaconDB.settingsTab = tabKey
    if tabKey == "alerts" and addonData.alertsScroll then addonData.alertsScroll:SetVerticalScroll(0) end
    for key, page in pairs(addonData.tabPages) do
        if key == tabKey then page:Show() else page:Hide() end
    end
    for key, button in pairs(addonData.tabButtons) do
        local selected = key == tabKey
        local palette = addonData.uiPalettes[MechanicBeaconDB.uiPalette] or addonData.uiPalettes.tavern
        button:Enable()
        button:Show()
        if button.SetNormalTexture then button:SetNormalTexture("Interface\\Buttons\\WHITE8X8") end
        if button.SetPushedTexture then button:SetPushedTexture("Interface\\Buttons\\WHITE8X8") end
        if button.SetHighlightTexture then button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
        local normalTexture = button.GetNormalTexture and button:GetNormalTexture()
        if normalTexture then
            local color = selected and palette.pressed or palette.button
            normalTexture:SetVertexColor(color[1], color[2], color[3], 1)
        end
        local buttonText = button:GetFontString()
        if buttonText then
            local color = selected and palette.accent or palette.text
            buttonText:SetTextColor(color[1], color[2], color[3])
        end
    end
    if tabKey == "filters" then addonData.refreshContentFilters() end
end
addonData.refreshSettingsTab = function() addonData.selectSettingsTab(MechanicBeaconDB.settingsTab) end
addonData.selectSettingsTab(MechanicBeaconDB.settingsTab)
applyUITheme = function(root)
    local palette = addonData.uiPalettes[MechanicBeaconDB.uiPalette] or addonData.uiPalettes.tavern
    local fontScale = MechanicBeaconDB.settingsTextScale / 100
    if root == options and root.GetBackdrop and root:GetBackdrop() then
        root:SetBackdropColor(palette.root[1], palette.root[2], palette.root[3], 0.995)
        root:SetBackdropBorderColor(palette.rootBorder[1], palette.rootBorder[2], palette.rootBorder[3], 1)
        if options.headerRule then options.headerRule:SetVertexColor(palette.border[1], palette.border[2], palette.border[3], 0.9) end
    elseif root.tavernCard and root.SetBackdropColor then
        root:SetBackdropColor(palette.panel[1], palette.panel[2], palette.panel[3], MechanicBeaconDB.uiCardOpacity / 100)
        root:SetBackdropBorderColor(palette.border[1], palette.border[2], palette.border[3], 1)
    end
    local regions = { root:GetRegions() }
    for _, region in ipairs(regions) do
        if region:GetObjectType() == "FontString" then
            if region ~= addonData.fontPreview and region.GetFont and region.SetFont then
                if not region.mbBaseFontSize then
                    local path, size, flags = region:GetFont()
                    if path and size then
                        region.mbBaseFontPath, region.mbBaseFontSize, region.mbBaseFontFlags = path, size, flags
                    end
                end
                if region.mbBaseFontPath then
                    pcall(region.SetFont, region, region.mbBaseFontPath, region.mbBaseFontSize * fontScale, region.mbBaseFontFlags)
                end
            end
            if root.titleText == region then region:SetTextColor(palette.accent[1], palette.accent[2], palette.accent[3])
            else region:SetTextColor(palette.text[1], palette.text[2], palette.text[3]) end
        end
    end
    local children = { root:GetChildren() }
    for _, child in ipairs(children) do
        if child:GetObjectType() == "Button" then
            local buttonText = child:GetFontString()
            if buttonText then
                if child.SetNormalTexture then child:SetNormalTexture("Interface\\Buttons\\WHITE8X8") end
                if child.SetPushedTexture then child:SetPushedTexture("Interface\\Buttons\\WHITE8X8") end
                if child.SetHighlightTexture then child:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
                local normalTexture = child.GetNormalTexture and child:GetNormalTexture()
                if normalTexture then normalTexture:SetVertexColor(palette.button[1], palette.button[2], palette.button[3], 0.98) end
                local pushedTexture = child.GetPushedTexture and child:GetPushedTexture()
                if pushedTexture then pushedTexture:SetVertexColor(palette.pressed[1], palette.pressed[2], palette.pressed[3], 1) end
                if not child.tavernBorder then
                    local top = child:CreateTexture(nil, "OVERLAY")
                    top:SetTexture("Interface\\Buttons\\WHITE8X8")
                    top:SetPoint("TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", -1, -1); top:SetHeight(1)
                    local bottom = child:CreateTexture(nil, "OVERLAY")
                    bottom:SetTexture("Interface\\Buttons\\WHITE8X8")
                    bottom:SetPoint("BOTTOMLEFT", 1, 1); bottom:SetPoint("BOTTOMRIGHT", -1, 1); bottom:SetHeight(1)
                    local left = child:CreateTexture(nil, "OVERLAY")
                    left:SetTexture("Interface\\Buttons\\WHITE8X8")
                    left:SetPoint("TOPLEFT", 1, -1); left:SetPoint("BOTTOMLEFT", 1, 1); left:SetWidth(1)
                    local right = child:CreateTexture(nil, "OVERLAY")
                    right:SetTexture("Interface\\Buttons\\WHITE8X8")
                    right:SetPoint("TOPRIGHT", -1, -1); right:SetPoint("BOTTOMRIGHT", -1, 1); right:SetWidth(1)
                    child.tavernBorderParts = { top, bottom, left, right }
                    child.tavernBorder = true
                end
                for _, borderPart in ipairs(child.tavernBorderParts or {}) do
                    borderPart:SetVertexColor(palette.border[1], palette.border[2], palette.border[3], 0.82)
                end
                buttonText:SetTextColor(palette.accent[1], palette.accent[2], palette.accent[3])
            end
        elseif child:GetObjectType() == "EditBox" then
            child:SetTextColor(palette.text[1], palette.text[2], palette.text[3])
        end
        applyUITheme(child)
    end
end
addonData.applySettingsPresentation = function()
    local scale = math.floor((tonumber(MechanicBeaconDB.settingsScale) or 1) / 0.05 + 0.5) * 0.05
    local textScale = math.floor((tonumber(MechanicBeaconDB.settingsTextScale) or 100) / 5 + 0.5) * 5
    MechanicBeaconDB.settingsScale = math.max(0.75, math.min(1.25, scale))
    MechanicBeaconDB.settingsTextScale = math.max(85, math.min(115, textScale))
    options:SetScale(MechanicBeaconDB.settingsScale)
    applyAlertDimensions()
    applyFont()
    applyUITheme(options)
end
options:SetScript("OnShow", function() addonData.applySettingsPresentation() end)
addonData.applySettingsPresentation()
for _, heading in ipairs({ title, alertTitle, visualTitle, controlsTitle, addonData.contentHeader, appearanceTitle, addonData.routeTitle, addonData.raidPlanTitle, addonData.notesTitle, addonData.consumablesTitle, lootTitle, mediaTitle, addonData.customizeTitle }) do
    if heading then
        local palette = addonData.uiPalettes[MechanicBeaconDB.uiPalette] or addonData.uiPalettes.tavern
        heading:SetTextColor(palette.accent[1], palette.accent[2], palette.accent[3])
    end
end
addonData.selectSettingsTab(MechanicBeaconDB.settingsTab)
options:Hide()
addonData.openSettingsTab = function(tabKey)
    addonData.selectSettingsTab(tabKey)
    options:Show()
end
----------------------------------------------------------------------
-- Slash command and AddOn Compartment entry
----------------------------------------------------------------------
SLASH_MECHANICBEACON1 = "/mb"
SlashCmdList.MECHANICBEACON = function(command)
    command = (command or ""):lower():match("^%s*(.-)%s*$")
    if command == "hide" then
        hideAlert()
    elseif command == "filters" then
        addonData.openSettingsTab("filters")
    elseif command == "look" or command == "sound" then
        addonData.openSettingsTab("look")
    elseif command == "customize" or command == "customise" then
        addonData.openSettingsTab("customize")
    elseif command == "route" then
        addonData.openSettingsTab("route")
    elseif command == "plan" or command == "planner" then
        addonData.openSettingsTab("plan")
    elseif command == "notes" then
        addonData.openSettingsTab("notes")
    elseif command == "consumables" or command == "consumes" then
        addonData.openSettingsTab("consumables")
    elseif command == "loot" or command == "rolls" then
        addonData.openSettingsTab("loot")
    elseif command == "options" or command == "config" then
        addonData.openSettingsTab("alerts")
    elseif command == "pull" then
        startPullCountdown(10)
    elseif command:match("^pull%s+cancel$") then
        stopPullCountdown(true)
    elseif command:match("^pull%s+") then
        local seconds = tonumber(command:match("^pull%s+(%d+)%s*$"))
        if seconds and seconds >= 3 and seconds <= 60 then
            startPullCountdown(math.floor(seconds))
        else
            alert("Use /mb pull [3-60] or /mb pull cancel")
        end
    else
        alert("Beer And Pretzels — /mb options, /mb filters, /mb look, /mb customize, /mb route, /mb plan, /mb notes, /mb loot, /mb pull [3-60], /mb hide")
    end
end
