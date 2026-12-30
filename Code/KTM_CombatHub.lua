--[[
    KLHThreatMeter - CombatHub Adapter
    Routes KTM_ModernAPI combat and UNIT_CASTEVENT traffic through CombatHub
    without modifying upstream KTM_ModernAPI.lua.
    Strict Lua 5.0.
]]

if not CombatHub or type(CombatHub.OnPostLogin) ~= "function" then
    return
end

CombatHub:OnPostLogin(function()
    local M = KTM_ModernAPI
    local feeder = getglobal("KTM_ModernAPIFeeder")
    if not M or not feeder then return end

    local origOnEvent = feeder:GetScript("OnEvent")
    if type(origOnEvent) ~= "function" then return end

    local function dispatch(ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
        CombatHub:InvokeFrameOnEvent(feeder, origOnEvent, ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    end

    if M.combatSource == "dpslog" or M.combatSource == "classicapi" then
        feeder:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        CombatHub:Subscribe("KTM_Combat", "KLHThreatMeter (CLEU)", {
            "COMBAT_LOG_EVENT_UNFILTERED",
        }, dispatch, nil)
    elseif M.combatSource == "nampower" then
        local npEvents = {
            "SPELL_DAMAGE_EVENT_SELF",
            "AUTO_ATTACK_SELF",
            "SPELL_HEAL_BY_SELF",
            "SPELL_ENERGIZE_BY_SELF",
            "DAMAGE_SHIELD_SELF",
        }
        local i
        for i = 1, table.getn(npEvents) do
            feeder:UnregisterEvent(npEvents[i])
        end
        CombatHub:Subscribe("KTM_Combat", "KLHThreatMeter (Nampower)", npEvents, dispatch, nil)
    end

    if M.hasSuperWoW then
        feeder:UnregisterEvent("UNIT_CASTEVENT")
        CombatHub:Subscribe("KTM_Cast", "KLHThreatMeter (Cast)", {
            "UNIT_CASTEVENT",
        }, dispatch, "self")
    end

    if type(CombatHub.SetTWTConsumer) == "function" and type(CombatHub.SubscribeTopic) == "function"
        and klhtm and klhtm.twt and klhtm.twt.tWOW then
        local twt = klhtm.twt
        twt.onupdate = nil
        local origTwtOnevent = twt.onevent
        twt.onevent = function()
            if event == "CHAT_MSG_ADDON" then return end
            if origTwtOnevent then origTwtOnevent() end
        end

        local rows = (KLHTM_GuiOptions and KLHTM_GuiOptions.raid and KLHTM_GuiOptions.raid.rows) or 10
        CombatHub:SetTWTConsumer("KLHThreatMeter", rows)

        local twtSeen = {}
        CombatHub:SubscribeTopic("KLHThreatMeter_TWT", "TWT_THREAT", function(topic, entries, count)
            if klhtm.isenabled == false then return end
            local tbl = klhtm.table
            if not tbl or not tbl.raiddata then return end
            for k in pairs(twtSeen) do
                twtSeen[k] = nil
            end
            local updated = false
            local i
            for i = 1, (count or 0) do
                local row = entries[i]
                if row and row.name and row.name ~= "" and row.threat then
                    twtSeen[row.name] = true
                    tbl.updateplayerthreat(row.name, row.threat)
                    updated = true
                end
            end
            local aggroKey = klhtm.string and klhtm.string.get("misc", "aggrogain")
            for k in pairs(tbl.raiddata) do
                if k ~= aggroKey and not twtSeen[k] then
                    tbl.raiddata[k] = nil
                    tbl.raidupdatetimes[k] = nil
                    updated = true
                end
            end
            if updated and type(KLHTM_RequestRedraw) == "function" then
                KLHTM_RequestRedraw("raid")
            end
        end)
    end
end)
