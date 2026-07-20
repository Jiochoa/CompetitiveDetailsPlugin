-- ============================================================================
-- CompetitiveDetails - compare your group's DPS against top logged M+ runs.
--
-- Two ways to open it:
--   1. /competitive  (or /compd)  - standalone movable window (always works)
--   2. Details! window > Plugins > Competitive (embedded, like Tiny Threat)
-- It also pops up automatically when a Mythic+ key is completed.
-- ============================================================================

local ADDON_NAME = ...
local Details = _G.Details

if (not Details) then
    print("|cffff6600CompetitiveDetails:|r Details! Damage Meter is not loaded, addon disabled.")
    return
end

local ns = {}
_G.CompetitiveDetails = ns

local ATTRIBUTE_DAMAGE = _G.DETAILS_ATTRIBUTE_DAMAGE or 1
local MAX_ROWS = 6
local ROW_HEIGHT = 24
local WINDOW_WIDTH = 540

-- session state captured from CHALLENGE_MODE_START / _COMPLETED so we still
-- know the dungeon + key level after the run is over
ns.session = { mapID = nil, keyLevel = nil, dungeonName = nil }

-- ----------------------------------------------------------------------------
-- helpers
-- ----------------------------------------------------------------------------

local function FormatShort(value)
    value = value or 0
    if (value >= 1000000) then
        return string.format("%.2fM", value / 1000000)
    elseif (value >= 1000) then
        return string.format("%.1fK", value / 1000)
    end
    return string.format("%.0f", value)
end

local function StripRealm(name)
    return name and name:gsub("%-.*", "") or "?"
end

local function PercentColor(pct)
    if (pct >= 90) then return 0.2, 0.9, 0.2
    elseif (pct >= 70) then return 0.9, 0.9, 0.2
    elseif (pct >= 50) then return 0.95, 0.6, 0.1
    else return 0.9, 0.25, 0.25 end
end

-- ----------------------------------------------------------------------------
-- keystone context (which dungeon / key level are we comparing against)
-- ----------------------------------------------------------------------------

local function GetKeystoneContext()
    -- live key currently running
    local ok, mapID = pcall(C_ChallengeMode.GetActiveChallengeMapID)
    if (ok and mapID) then
        local ok2, level = pcall(C_ChallengeMode.GetActiveKeystoneInfo)
        if (ok2 and level and level > 0) then
            local name = C_ChallengeMode.GetMapUIInfo(mapID)
            return mapID, level, name
        end
    end
    -- last key we saw start or complete this session
    if (ns.session.mapID) then
        return ns.session.mapID, ns.session.keyLevel, ns.session.dungeonName
    end
    return nil
end

-- ----------------------------------------------------------------------------
-- benchmark lookup (Data.lua)
-- ----------------------------------------------------------------------------

-- returns benchmarkTable, keyLevelUsed  (benchmarkTable = {top=..., avg100=...})
local function GetBenchmark(mapID, specID, keyLevel)
    local root = _G.CompetitiveDetails_Benchmarks
    local dungeon = root and root.data and root.data[mapID]
    local brackets = dungeon and dungeon.specs and dungeon.specs[specID]
    if (not brackets) then
        return nil
    end

    if (keyLevel and brackets[keyLevel]) then
        return brackets[keyLevel], keyLevel
    end

    -- nearest bracket at or below the key level
    local bestKey
    for k in pairs(brackets) do
        if (k ~= 0 and keyLevel and k <= keyLevel and (not bestKey or k > bestKey)) then
            bestKey = k
        end
    end
    if (bestKey) then
        return brackets[bestKey], bestKey
    end

    -- overall bracket, then anything at all
    if (brackets[0]) then
        return brackets[0], 0
    end
    local anyKey = next(brackets)
    if (anyKey) then
        return brackets[anyKey], anyKey
    end
    return nil
end

-- ----------------------------------------------------------------------------
-- Details! segment + actor access
-- All access to Details internals is pcall-guarded: if an internal changes in
-- a future Details version we degrade gracefully instead of erroring.
-- ----------------------------------------------------------------------------

local function CollectSegments()
    local segments = {}
    for i = 1, 30 do
        local ok, combat = pcall(Details.GetCombat, Details, i)
        if (not ok or not combat) then
            break
        end
        segments[#segments + 1] = combat
    end
    return segments
end

-- prefer the longest segment belonging to the most recent M+ run (that is the
-- "overall" run segment); fall back to the current segment
local function PickSegment()
    local segments = CollectSegments()

    local latestRun
    for _, combat in ipairs(segments) do
        local runID = combat.is_mythic_dungeon_run_id
        if (runID and (not latestRun or runID > latestRun)) then
            latestRun = runID
        end
    end

    if (latestRun) then
        local best, bestTime
        for _, combat in ipairs(segments) do
            if (combat.is_mythic_dungeon_run_id == latestRun) then
                local ok, elapsed = pcall(combat.GetCombatTime, combat)
                elapsed = (ok and elapsed) or 0
                if (not best or elapsed > bestTime) then
                    best, bestTime = combat, elapsed
                end
            end
        end
        if (best) then
            return best, "Mythic+ run"
        end
    end

    local ok, current = pcall(Details.GetCurrentCombat, Details)
    if (ok and current) then
        return current, "Current segment"
    end
    return nil
end

-- group players (not pets) from the damage container, sorted by damage done
local function GetGroupDamageActors(combat)
    local actors = {}

    local container
    local ok, result = pcall(combat.GetContainer, combat, ATTRIBUTE_DAMAGE)
    if (ok and result) then
        container = result
    else
        container = combat[ATTRIBUTE_DAMAGE]
    end
    if (not container) then
        return actors
    end

    local actorTable = container._ActorTable
    if (not actorTable and container.GetActorTable) then
        local ok2, result2 = pcall(container.GetActorTable, container)
        actorTable = ok2 and result2 or nil
    end
    if (not actorTable) then
        return actors
    end

    for _, actor in ipairs(actorTable) do
        -- grupo = in our group, spec = a player with a known spec, owner = pet
        if (actor.grupo and actor.spec and not actor.owner) then
            actors[#actors + 1] = actor
        end
    end

    table.sort(actors, function(a, b) return (a.total or 0) > (b.total or 0) end)
    return actors
end

-- ----------------------------------------------------------------------------
-- UI: a content frame with rows. The content lives either inside the
-- standalone window or embedded in a Details! window (plugin mode).
-- ----------------------------------------------------------------------------

local content = CreateFrame("Frame", "CompetitiveDetailsContent", UIParent)
content:SetSize(WINDOW_WIDTH - 20, 40 + MAX_ROWS * ROW_HEIGHT)
ns.content = content

content.header = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
content.header:SetPoint("TOPLEFT", 4, -4)
content.header:SetText("Competitive")

content.subHeader = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
content.subHeader:SetPoint("TOPLEFT", content.header, "BOTTOMLEFT", 0, -2)
content.subHeader:SetTextColor(0.7, 0.7, 0.7)

content.rows = {}

local function AcquireRow(index)
    local row = content.rows[index]
    if (row) then
        return row
    end

    row = CreateFrame("Frame", nil, content)
    row:SetSize(WINDOW_WIDTH - 24, ROW_HEIGHT - 2)
    row:SetPoint("TOPLEFT", 4, -40 - (index - 1) * ROW_HEIGHT)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.name:SetWidth(110)
    row.name:SetJustifyH("LEFT")

    row.dps = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.dps:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
    row.dps:SetWidth(70)
    row.dps:SetJustifyH("RIGHT")

    row.top = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.top:SetPoint("LEFT", row.dps, "RIGHT", 5, 0)
    row.top:SetWidth(80)
    row.top:SetJustifyH("RIGHT")
    row.top:SetTextColor(0.7, 0.7, 0.7)

    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetSize(150, 14)
    row.bar:SetPoint("LEFT", row.top, "RIGHT", 10, 0)
    row.bar:SetStatusBarTexture([[Interface\TargetingFrame\UI-StatusBar]])
    row.bar:SetMinMaxValues(0, 100)
    row.bar.bg = row.bar:CreateTexture(nil, "BACKGROUND")
    row.bar.bg:SetAllPoints()
    row.bar.bg:SetColorTexture(0.15, 0.15, 0.15, 0.8)

    row.pct = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.pct:SetPoint("LEFT", row.bar, "RIGHT", 8, 0)
    row.pct:SetWidth(55)
    row.pct:SetJustifyH("LEFT")

    content.rows[index] = row
    return row
end

-- standalone window wrapper
local window = CreateFrame("Frame", "CompetitiveDetailsWindow", UIParent, "BackdropTemplate")
window:SetSize(WINDOW_WIDTH, 70 + MAX_ROWS * ROW_HEIGHT)
window:SetPoint("CENTER")
window:SetBackdrop({
    bgFile = [[Interface\Tooltips\UI-Tooltip-Background]],
    edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
window:SetBackdropColor(0, 0, 0, 0.88)
window:SetMovable(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", window.StopMovingOrSizing)
window:SetClampedToScreen(true)
window:SetFrameStrata("HIGH")
window:Hide()
ns.window = window

window.title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
window.title:SetPoint("TOPLEFT", 12, -10)
window.title:SetText("|cffffd100Competitive|r Details")

window.close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
window.close:SetPoint("TOPRIGHT", -2, -2)

window.refresh = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
window.refresh:SetSize(70, 20)
window.refresh:SetPoint("TOPRIGHT", window.close, "TOPLEFT", -4, -2)
window.refresh:SetText("Refresh")
window.refresh:SetScript("OnClick", function() ns.Refresh() end)

local function AttachContentTo(parent, xOfs, yOfs)
    content:SetParent(parent)
    content:ClearAllPoints()
    content:SetPoint("TOPLEFT", parent, "TOPLEFT", xOfs or 10, yOfs or -34)
    content:Show()
end

AttachContentTo(window)

-- ----------------------------------------------------------------------------
-- refresh
-- ----------------------------------------------------------------------------

function ns.Refresh()
    local combat, segmentLabel = PickSegment()
    local mapID, keyLevel, dungeonName = GetKeystoneContext()

    -- header line: what are we comparing against
    if (mapID) then
        content.header:SetFormattedText("%s %s  |cff888888(%s)|r",
            dungeonName or ("Dungeon " .. mapID),
            keyLevel and ("+" .. keyLevel) or "",
            segmentLabel or "")
    else
        content.header:SetText("No Mythic+ detected  |cff888888(showing " .. string.lower(segmentLabel or "current segment") .. ")|r")
    end

    -- sub header: benchmark data provenance
    local root = _G.CompetitiveDetails_Benchmarks
    if (root) then
        local warn = root.sample and "  |cffff6600SAMPLE DATA - run the updater!|r" or ""
        content.subHeader:SetFormattedText("Benchmarks: top logged runs (Warcraft Logs), updated %s%s",
            root.generatedAt or "?", warn)
    else
        content.subHeader:SetText("|cffff6600No benchmark data loaded (Data.lua missing)|r")
    end

    for _, row in ipairs(content.rows) do
        row:Hide()
    end

    if (not combat) then
        return
    end

    local okTime, elapsed = pcall(combat.GetCombatTime, combat)
    elapsed = (okTime and elapsed) or 0

    local actors = GetGroupDamageActors(combat)
    for i, actor in ipairs(actors) do
        if (i > MAX_ROWS) then break end
        local row = AcquireRow(i)

        local dps = (elapsed > 0) and ((actor.total or 0) / elapsed) or 0

        -- spec icon + class colored name (API moved to C_SpecializationInfo in newer clients)
        local getSpecInfo = _G.GetSpecializationInfoByID
            or (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfoByID)
        local specIcon
        if (getSpecInfo) then
            local _, _, _, icon = getSpecInfo(actor.spec or 0)
            specIcon = icon
        end
        row.icon:SetTexture(specIcon or [[Interface\ICONS\INV_Misc_QuestionMark]])

        local color = RAID_CLASS_COLORS[actor.classe or ""]
        if (color) then
            row.name:SetTextColor(color.r, color.g, color.b)
        else
            row.name:SetTextColor(1, 1, 1)
        end
        row.name:SetText(StripRealm(actor.nome))

        row.dps:SetText(FormatShort(dps))

        local bench, benchKey
        if (mapID) then
            bench, benchKey = GetBenchmark(mapID, actor.spec, keyLevel)
        end
        if (bench and bench.top and bench.top > 0) then
            local pct = math.min(dps / bench.top * 100, 100)
            local keyLabel = (benchKey and benchKey > 0) and ("+" .. benchKey) or "any"
            row.top:SetFormattedText("top %s (%s)", FormatShort(bench.top), keyLabel)
            row.bar:SetValue(pct)
            row.bar:SetStatusBarColor(PercentColor(pct))
            row.pct:SetFormattedText("%.0f%%", pct)
            row.pct:SetTextColor(PercentColor(pct))
        else
            row.top:SetText("no data")
            row.bar:SetValue(0)
            row.pct:SetText("-")
            row.pct:SetTextColor(0.6, 0.6, 0.6)
        end

        row:Show()
    end
end

local function OpenStandalone()
    AttachContentTo(window)
    window:Show()
    ns.Refresh()
end

local function ToggleStandalone()
    if (window:IsShown()) then
        window:Hide()
    else
        OpenStandalone()
    end
end

-- ----------------------------------------------------------------------------
-- slash commands
-- ----------------------------------------------------------------------------

SLASH_COMPETITIVEDETAILS1 = "/competitive"
SLASH_COMPETITIVEDETAILS2 = "/compd"
SlashCmdList["COMPETITIVEDETAILS"] = function(msg)
    msg = (msg or ""):lower():trim()
    if (msg == "refresh") then
        ns.Refresh()
    else
        ToggleStandalone()
    end
end

-- ----------------------------------------------------------------------------
-- Details! plugin registration (shows up under Plugins in the segment menu).
-- Guarded: if the plugin API differs in the installed Details version, the
-- standalone window (/competitive) keeps working regardless.
-- ----------------------------------------------------------------------------

local function InstallDetailsPlugin()
    local ok, err = pcall(function()
        local plugin = Details:NewPluginObject("Details_Competitive", _G.DETAILSPLUGIN_ALWAYSENABLED)
        plugin:SetPluginDescription("Compare your group's DPS against the top logged Mythic+ runs for the current dungeon, key level, class and spec.")
        ns.plugin = plugin

        plugin.OnDetailsEvent = function(self, event, ...)
            if (event == "SHOW") then
                -- embed our content into the plugin's frame inside the Details window
                AttachContentTo(plugin.Frame, 5, -5)
                ns.Refresh()
            elseif (event == "HIDE") then
                AttachContentTo(window)
            elseif (event == "COMBAT_PLAYER_LEAVE") then
                if (content:IsVisible()) then
                    ns.Refresh()
                end
            end
        end

        local installed = Details:InstallPlugin(
            "RAID",                                              -- plugin type (raid tools / Plugins menu)
            "Competitive",                                       -- display name
            [[Interface\ICONS\Achievement_ChallengeMode_Gold]],  -- icon
            plugin,                                              -- plugin object
            "DETAILS_PLUGIN_COMPETITIVE",                        -- absolute name
            1,                                                   -- min Details version
            "Juan Ochoa",                                        -- author
            "0.1.0"                                              -- version
        )
        if (type(installed) == "table" and installed.error) then
            error(installed.error)
        end

        Details:RegisterEvent(plugin, "COMBAT_PLAYER_LEAVE")
    end)

    if (not ok) then
        print("|cffff6600CompetitiveDetails:|r could not register as a Details! plugin (" ..
            tostring(err) .. "). Use /competitive to open the standalone window.")
    end
end

-- ----------------------------------------------------------------------------
-- events
-- ----------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("CHALLENGE_MODE_START")
events:RegisterEvent("CHALLENGE_MODE_COMPLETED")

events:SetScript("OnEvent", function(_, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == ADDON_NAME) then
        CompetitiveDetailsDB = CompetitiveDetailsDB or {}
        if (CompetitiveDetailsDB.autoShowOnKeyComplete == nil) then
            CompetitiveDetailsDB.autoShowOnKeyComplete = true
        end

    elseif (event == "PLAYER_LOGIN") then
        InstallDetailsPlugin()

    elseif (event == "CHALLENGE_MODE_START") then
        local ok, mapID = pcall(C_ChallengeMode.GetActiveChallengeMapID)
        if (ok and mapID) then
            local _, level = pcall(C_ChallengeMode.GetActiveKeystoneInfo)
            ns.session.mapID = mapID
            ns.session.keyLevel = level
            ns.session.dungeonName = C_ChallengeMode.GetMapUIInfo(mapID)
        end

    elseif (event == "CHALLENGE_MODE_COMPLETED") then
        -- API shape changed across expansions; support both forms
        local mapID, level
        if (C_ChallengeMode.GetChallengeCompletionInfo) then
            local ok, info = pcall(C_ChallengeMode.GetChallengeCompletionInfo)
            if (ok and info) then
                mapID, level = info.mapChallengeModeID, info.level
            end
        elseif (C_ChallengeMode.GetCompletionInfo) then
            local ok, m, l = pcall(C_ChallengeMode.GetCompletionInfo)
            if (ok) then
                mapID, level = m, l
            end
        end
        if (mapID) then
            ns.session.mapID = mapID
            ns.session.keyLevel = level
            ns.session.dungeonName = C_ChallengeMode.GetMapUIInfo(mapID)
        end

        if (CompetitiveDetailsDB and CompetitiveDetailsDB.autoShowOnKeyComplete) then
            -- give Details a few seconds to build its overall run segment
            C_Timer.After(4, OpenStandalone)
        end
    end
end)
