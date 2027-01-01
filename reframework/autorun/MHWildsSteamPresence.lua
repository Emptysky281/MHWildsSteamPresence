-- MHWildsSteamPresence.lua
-- Monster Hunter Wilds Steam Custom Presence (REFramework Script)
-- Standalone: requires only REFramework + reframework/plugins/MHWildsSteamPresence.dll
-- Features:
--   * Live quest, target monster, party size, weapon, Grand Hub, locale, and open-world combat tracking
--   * Hot-reloading INI config + in-game REFramework ImGui settings
--   * Built-in interactive custom name editors for ALL Regions/Stages, ALL Large Monsters, and ALL 14 Weapons

local re = re
local sdk = sdk
local imgui = imgui
local json = json
local log = log
local ValueType = ValueType

local INI_PATHS = {
    "MHWildsSteamPresence/MHWildsSteamPresence.ini",
    "reframework/plugins/MHWildsSteamPresence.ini",
}
local CANONICAL_INI_PATH = "MHWildsSteamPresence/MHWildsSteamPresence.ini"
local DESIRED_JSON = "MHWildsSteamPresence/desired.json"
local STATUS_JSON = "MHWildsSteamPresence/status.json"
local QUEST_PROBE_TXT = "MHWildsSteamPresence/quest_probe.txt"

local STEAM_MAX_BYTES = 63
local SESSION_LOBBY = 1
local SESSION_QUEST = 2
local SESSION_LINK = 3

local DEFAULT_WEAPON_NAMES_ZH = {
    [0] = "大剑",
    [1] = "片手剑",
    [2] = "双剑",
    [3] = "太刀",
    [4] = "大锤",
    [5] = "狩猎笛",
    [6] = "长枪",
    [7] = "铳枪",
    [8] = "斩斧",
    [9] = "盾斧",
    [10] = "操虫棍",
    [11] = "弓",
    [12] = "重弩",
    [13] = "轻弩",
}

local DEFAULT_WEAPON_FULL_EN = {
    [0] = "Great Sword",
    [1] = "Sword & Shield",
    [2] = "Dual Blades",
    [3] = "Long Sword",
    [4] = "Hammer",
    [5] = "Hunting Horn",
    [6] = "Lance",
    [7] = "Gunlance",
    [8] = "Switch Axe",
    [9] = "Charge Blade",
    [10] = "Insect Glaive",
    [11] = "Bow",
    [12] = "Heavy Bowgun",
    [13] = "Light Bowgun",
}

local DEFAULT_WEAPON_NAMES_EN = {
    [0] = "GS",
    [1] = "SnS",
    [2] = "DB",
    [3] = "LS",
    [4] = "Hammer",
    [5] = "HH",
    [6] = "Lance",
    [7] = "GL",
    [8] = "SA",
    [9] = "CB",
    [10] = "IG",
    [11] = "Bow",
    [12] = "HBG",
    [13] = "LBG",
}

local FACILITY_ACTIVITY_ZH = {
    TENT = "在帐篷整备中...",
    TEMPORARY_TENT = "在帐篷整备中...",
    SIMPLE_TENT = "在帐篷整备中...",
    TRAINING_COUNTER = "在锻炼区域练招中...",
    OUTDOOR_COOKING = "烤肉干饭中...",
    DINING_MENU = "干饭中...",
    BARREL_BOWLING = "滚木桶挑战中...",
    POOGIE_MENU = "撸猪中...",
}

local FACILITY_ACTIVITY_EN = {
    TENT = "Preparing in Tent...",
    TEMPORARY_TENT = "Preparing in Tent...",
    SIMPLE_TENT = "Preparing in Tent...",
    TRAINING_COUNTER = "Practicing in Training Area...",
    OUTDOOR_COOKING = "Cooking a Meal...",
    DINING_MENU = "Eating a Meal...",
    BARREL_BOWLING = "Barrel Bowling...",
    POOGIE_MENU = "Petting Poogie...",
}

-- ============================================================================
-- Safe SDK Helpers
-- ============================================================================

local function try(fn, ...)
    local ok, val = pcall(fn, ...)
    if ok then return val end
    return nil
end

local function find_method(type_name, sig)
    local td = sdk.find_type_definition(type_name)
    if not td then return nil end
    return td:get_method(sig)
end

local function safe_call(obj, name, ...)
    if obj == nil then return nil end
    local args = { ... }
    return try(function()
        return obj:call(name, table.unpack(args))
    end)
end

local function safe_field(obj, name)
    if obj == nil then return nil end
    return try(function()
        return obj:get_field(name)
    end)
end

local function each_item(list, fn)
    if list == nil then return end
    local n = try(function() return list:get_size() end)
    if type(n) ~= "number" then n = safe_call(list, "get_Count") end
    if type(n) ~= "number" or n <= 0 then return end
    for i = 0, n - 1 do
        local item = try(function() return list:get_element(i) end)
        if item == nil then item = safe_call(list, "get_Item", i) end
        if item ~= nil then
            if fn(item, i) == false then break end
        end
    end
end

local function build_enum_map(type_name)
    local out = {}
    local td = sdk.find_type_definition(type_name)
    if not td then return out end
    local fields = try(function() return td:get_fields() end)
    if not fields then return out end
    for _, f in ipairs(fields) do
        if try(function() return f:is_static() end) then
            local v = try(function() return f:get_data(nil) end)
            if type(v) == "number" then
                out[v] = f:get_name()
            end
        end
    end
    return out
end

local function find_enum_value(type_name, name)
    for k, v in pairs(build_enum_map(type_name)) do
        if v == name then return k end
    end
    return nil
end

local function clean_text(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("<[^>]*>", ""):gsub("[\r\n\t]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil end
    return s
end

local function trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function non_empty(s)
    if type(s) ~= "string" then return nil end
    local t = trim(s)
    if t == "" then return nil end
    return t
end

local function is_valid_game_label(name)
    if type(name) ~= "string" then return false end
    local t = trim(name)
    if t == "" then return false end
    if t == "－－－－－－" or t == "------" or t == "NONE" or t == "INVALID" then return false end
    local lower = t:lower()
    if lower:find("rejected", 1, true) or lower:find("dummy", 1, true) or lower:find("debug", 1, true) then
        return false
    end
    if t:find("未设定", 1, true) or t:find("未使用", 1, true) or t:find("ダミー", 1, true) then
        return false
    end
    return true
end

local function truncate_utf8_bytes(s, max_bytes)
    if type(s) ~= "string" then return "" end
    if #s <= max_bytes then return s end
    local cut = max_bytes
    while cut > 0 and (s:byte(cut + 1) & 0xC0) == 0x80 do
        cut = cut - 1
    end
    return s:sub(1, cut)
end

-- ============================================================================
-- Cached SDK Methods & Enum Tables
-- ============================================================================

local m_msg_get = find_method("via.gui.message", "get(System.Guid)")
local m_weapon_name = find_method("app.WeaponUtil", "getWeaponTypeName(app.WeaponDef.TYPE)")
local m_hunter_rank = find_method("app.BasicParamUtil", "getHunterRank()")
local m_enemy_name = find_method("app.EnemyDef", "EnemyName(app.EnemyDef.ID)")
local m_enemy_is_boss = find_method("app.EnemyDef", "isBossID(app.EnemyDef.ID)")
local m_enemy_of_key = find_method("app.TargetAccessKeyUtil", "getEnemyCharacter(app.TARGET_ACCESS_KEY, System.Boolean)")
local m_quest_boss_list = find_method("app.QuestUtil", "getActiveQuestTargetBossList()")
local m_create_message = find_method("app.MessageUtil", "createMessage(ace.cGUIMessageInfo)")
local m_stage_full_name = find_method("app.GUIUtilApp.MapUtil", "getStageFullName(app.FieldDef.STAGE, System.Guid)")
local t_guid = sdk.find_type_definition("System.Guid")

local MISSION_TYPES = build_enum_map("app.MissionTypeList.TYPE")
local STAGE_TYPES = build_enum_map("app.FieldDef.STAGE")
local ENEMY_ID_TYPES = build_enum_map("app.EnemyDef.ID")
local AREA_TYPES = build_enum_map("app.mcHunterLifeArea.AREA_TYPE")
local FACILITY_TYPES = build_enum_map("app.FacilityMenu.TYPE")
local CAMP_MENU_ID = find_enum_value("app.GUIID.ID", "UI090001")

local cache_weapon_names = {}
local cache_enemy_names = {}
local cache_stage_names = {}

local function get_guid_text(guid)
    if guid == nil or not m_msg_get then return nil end
    return clean_text(try(function() return m_msg_get:call(nil, guid) end))
end

local function get_localized_weapon_name(wp_type)
    if type(wp_type) ~= "number" or wp_type < 0 then return nil end
    if cache_weapon_names[wp_type] == nil then
        local name = nil
        if m_weapon_name then
            local guid = try(function() return m_weapon_name:call(nil, wp_type) end)
            name = get_guid_text(guid)
        end
        cache_weapon_names[wp_type] = name or DEFAULT_WEAPON_NAMES_ZH[wp_type] or DEFAULT_WEAPON_NAMES_EN[wp_type] or false
    end
    return cache_weapon_names[wp_type] or nil
end

local function get_localized_enemy_name(em_id)
    if type(em_id) ~= "number" or em_id < 0 then return nil end
    if cache_enemy_names[em_id] == nil then
        local name = nil
        if m_enemy_name then
            local guid = try(function() return m_enemy_name:call(nil, em_id) end)
            name = get_guid_text(guid)
        end
        cache_enemy_names[em_id] = name or false
    end
    return cache_enemy_names[em_id] or nil
end

local function get_localized_stage_name(stage_id)
    if type(stage_id) ~= "number" or stage_id < 0 then return nil end
    if cache_stage_names[stage_id] == nil then
        local name = nil
        if m_stage_full_name and t_guid and ValueType ~= nil then
            local guid = try(function() return ValueType.new(t_guid) end)
            if guid ~= nil then
                local ok = try(function() return m_stage_full_name:call(nil, stage_id, guid:address()) end)
                if ok then
                    name = get_guid_text(guid)
                end
            end
        end
        cache_stage_names[stage_id] = name or false
    end
    return cache_stage_names[stage_id] or nil
end

-- ============================================================================
-- Dynamic Game Catalogs (All Regions/Stages, All Large Monsters, All Weapons)
-- ============================================================================

local cfg = nil

local stage_catalog = {}
local stage_catalog_seen = {}
local stage_catalog_built = false

local monster_catalog = {}
local monster_catalog_seen = {}
local monster_catalog_built = false

local weapon_catalog = {}
local weapon_catalog_built = false

local function ensure_stage_in_catalog(key, enum_name, stage_id)
    if not is_valid_game_label(key) then return end
    if stage_catalog_seen[key] then return end
    stage_catalog_seen[key] = true
    local suffix = (enum_name and enum_name ~= "") and (" (" .. enum_name .. ")") or ""
    stage_catalog[#stage_catalog + 1] = {
        key = key,
        enum_name = enum_name or "",
        stage_id = stage_id or -1,
        base_label = key .. suffix,
    }
end

local function build_stage_catalog(force)
    if stage_catalog_built and not force then return end
    stage_catalog = {}
    stage_catalog_seen = {}

    -- Always include common special hubs / virtual locations first
    if cfg and cfg.Language == "en" then
        ensure_stage_in_catalog("Grand Hub", "ST502", 502)
        ensure_stage_in_catalog("Training Area", "Training", -1)
        ensure_stage_in_catalog("Tent", "Tent", -1)
        ensure_stage_in_catalog("Base Camp", "BaseCamp", -1)
    else
        ensure_stage_in_catalog("大集会所", "ST502", 502)
        ensure_stage_in_catalog("锻炼区域", "Training", -1)
        ensure_stage_in_catalog("帐篷", "Tent", -1)
        ensure_stage_in_catalog("大本营", "BaseCamp", -1)
    end

    -- Enumerate all stages from app.FieldDef.STAGE sorted by numeric ID
    local ids = {}
    for id, ename in pairs(STAGE_TYPES) do
        if type(id) == "number" and id >= 0 and ename ~= "INVALID" and ename ~= "MAX" and ename ~= "NONE" then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)

    for _, id in ipairs(ids) do
        local ename = STAGE_TYPES[id]
        local sname = get_localized_stage_name(id)
        if is_valid_game_label(sname) then
            ensure_stage_in_catalog(sname, ename, id)
        end
    end

    if #stage_catalog > 4 then
        stage_catalog_built = true
    end
end

local function ensure_monster_in_catalog(name, em_id, enum_name)
    if not is_valid_game_label(name) then return end
    if monster_catalog_seen[name] then return end
    monster_catalog_seen[name] = true
    monster_catalog[#monster_catalog + 1] = {
        key = name,
        em_id = em_id or -1,
        enum_name = enum_name or "",
    }
end

local function is_boss_enemy_id(id, enum_name)
    if type(id) ~= "number" or id < 0 then return false end
    if not enum_name or enum_name == "INVALID" or enum_name == "MAX" or enum_name == "NONE" then
        return false
    end
    if m_enemy_is_boss then
        local res = try(function() return m_enemy_is_boss:call(nil, id) end)
        if type(res) == "boolean" then
            return res
        end
    end
    -- RE Engine Monster Hunter convention: EM0xxx = Large Monster (Boss), EM1xxx = Small, EM5xxx = Endemic
    return enum_name:match("^EM0%d%d%d") ~= nil
end

local function build_monster_catalog(force)
    if monster_catalog_built and not force then return end
    monster_catalog = {}
    monster_catalog_seen = {}

    local ids = {}
    for id, ename in pairs(ENEMY_ID_TYPES) do
        if is_boss_enemy_id(id, ename) then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)

    for _, id in ipairs(ids) do
        local ename = ENEMY_ID_TYPES[id]
        local mname = get_localized_enemy_name(id)
        if is_valid_game_label(mname) then
            ensure_monster_in_catalog(mname, id, ename)
        end
    end

    if #monster_catalog > 0 then
        monster_catalog_built = true
    end
end

local function build_weapon_catalog(force)
    if weapon_catalog_built and not force then return end
    weapon_catalog = {}
    local any_localized = false
    local prefer_en = (cfg and cfg.Language == "en")
    for i = 0, 13 do
        local loc_name = get_localized_weapon_name(i)
        local wname = prefer_en
            and (DEFAULT_WEAPON_FULL_EN[i] or loc_name or DEFAULT_WEAPON_NAMES_EN[i])
            or (loc_name or DEFAULT_WEAPON_NAMES_ZH[i] or DEFAULT_WEAPON_NAMES_EN[i])
        if loc_name and loc_name ~= DEFAULT_WEAPON_NAMES_ZH[i] then
            any_localized = true
        end
        weapon_catalog[#weapon_catalog + 1] = {
            wp_type = i,
            key = wname,
            zh_fallback = DEFAULT_WEAPON_NAMES_ZH[i],
        }
    end
    if any_localized or m_weapon_name ~= nil then
        weapon_catalog_built = true
    end
end

-- ============================================================================
-- Configuration & INI Parser / Saver / Hot-Reload
-- ============================================================================

local function default_config(lang)
    if lang == "en" then
        return {
            Language = "en",
            Enabled = true,
            PollMs = 500,
            ClearRichPresence = false,
            InQuestFormat = "MHWilds - {quest} ({players}/{maxPlayers})",
            ReplaceQuestWithTarget = false,
            ShowQuestType = false,
            ShowFieldCombat = true,
            FieldCombatFormat = "MHWilds - Hunting {targets} ({players}/{maxPlayers})",
            ShowLocation = true,
            ShowActivity = true,
            LocationFormat = "MHWilds - {location}",
            ShowWeapon = true,
            IdleText = "Monster Hunter Wilds",
            LocationAlias = {
                ["Grand Hub"] = "Chilling in Grand Hub",
                ["ST502"] = "Chilling in Grand Hub",
                ["Training Area"] = "Practicing in Training Area",
                ["Tent"] = "Preparing in Tent",
            },
            WeaponAlias = {
                ["Great Sword"] = "GS",
                ["Sword & Shield"] = "SnS",
                ["Dual Blades"] = "DB",
                ["Long Sword"] = "LS",
                ["Hammer"] = "Hammer",
                ["Hunting Horn"] = "HH",
                ["Lance"] = "Lance",
                ["Gunlance"] = "GL",
                ["Switch Axe"] = "SA",
                ["Charge Blade"] = "CB",
                ["Insect Glaive"] = "IG",
                ["Bow"] = "Bow",
                ["Heavy Bowgun"] = "HBG",
                ["Light Bowgun"] = "LBG",
            },
            QuestTypeAlias = {
                ["Main Quest"] = "Main",
                ["Optional Quest"] = "Optional",
                ["Investigation"] = "Inv.",
                ["Field Survey"] = "Survey",
                ["Event Quest"] = "",
                ["Arena Quest"] = "Arena",
                ["Challenge Quest"] = "Challenge",
                ["Side Mission"] = "Side",
                ["Quest"] = "Quest",
            },
            MonsterAlias = {},
            QuestAlias = {},
        }
    end
    return {
        Language = "zh",
        Enabled = true,
        PollMs = 500,
        ClearRichPresence = false,
        InQuestFormat = "MH荒野 - {quest}({players}/{maxPlayers})",
        ReplaceQuestWithTarget = false,
        ShowQuestType = false,
        ShowFieldCombat = true,
        FieldCombatFormat = "MH荒野 - 野外讨伐{targets}中({players}/{maxPlayers})",
        ShowLocation = true,
        ShowActivity = true,
        LocationFormat = "MH荒野 - {location}",
        ShowWeapon = true,
        IdleText = "Monster Hunter Wilds",
        LocationAlias = {
            ["大集会所"] = "在大集会所闲逛中...",
            ["锻炼区域"] = "在锻炼区域练招中...",
            ["训练场"] = "在锻炼区域练招中...",
            ["帐篷"] = "在帐篷整备中...",
            ["ST502"] = "在大集会所闲逛中...",
        },
        WeaponAlias = {
            ["大剑"] = "大剑",
            ["片手剑"] = "片手剑",
            ["单手剑"] = "片手剑",
            ["双剑"] = "双剑",
            ["太刀"] = "太刀",
            ["大锤"] = "大锤",
            ["狩猎笛"] = "笛子",
            ["长枪"] = "长枪",
            ["铳枪"] = "铳枪",
            ["斩斧"] = "斩斧",
            ["斩击斧"] = "斩斧",
            ["盾斧"] = "盾斧",
            ["充能斧"] = "盾斧",
            ["操虫棍"] = "虫棍",
            ["弓"] = "弓",
            ["重弩炮"] = "重弩",
            ["重弩"] = "重弩",
            ["轻弩炮"] = "轻弩",
            ["轻弩"] = "轻弩",
        },
        QuestTypeAlias = {
            ["主线任务"] = "主线",
            ["自由任务"] = "自由",
            ["调查任务"] = "调查",
            ["实地调查"] = "实地调查",
            ["活动任务"] = "",
            ["斗技大会"] = "斗技",
            ["挑战任务"] = "挑战",
            ["支线任务"] = "支线",
            ["任务"] = "任务",
        },
        MonsterAlias = {},
        QuestAlias = {},
    }
end

cfg = default_config("zh")
local function is_en()
    return cfg and cfg.Language == "en"
end
local active_ini_path = INI_PATHS[1]
local last_ini_raw = nil

local function parse_bool(val, fallback)
    local v = trim(tostring(val or "")):lower()
    if v == "1" or v == "true" or v == "yes" or v == "on" then return true end
    if v == "0" or v == "false" or v == "no" or v == "off" then return false end
    return fallback
end

local function detect_ini_language(raw)
    for line in (raw .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local s = trim(line)
        local v = s:match("^Language%s*=%s*(.+)$")
        if v then
            local lv = trim(v):lower()
            if lv == "en" or lv == "english" then return "en" end
            if lv == "zh" or lv == "cn" or lv == "chinese" then return "zh" end
        end
    end
    -- Backward compatibility: if no Language= key, detect by presence of CJK UTF-8 bytes
    if raw:find("[\228-\233][\128-\191][\128-\191]") then
        return "zh"
    end
    return "en"
end

local function parse_ini_content(raw)
    if raw:sub(1, 3) == "\xEF\xBB\xBF" then
        raw = raw:sub(4)
    end
    local detected_lang = detect_ini_language(raw)
    local next_cfg = default_config(detected_lang)
    local seen_sections = {}
    local section = ""
    for line in (raw .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local s = trim(line)
        if s ~= "" and s:sub(1, 1) ~= ";" and s:sub(1, 1) ~= "#" then
            local sec = s:match("^%[([^%]]+)%]$")
            if sec then
                section = trim(sec)
                if not seen_sections[section] then
                    seen_sections[section] = true
                    if section == "LocationAlias" then next_cfg.LocationAlias = {}
                    elseif section == "WeaponAlias" then next_cfg.WeaponAlias = {}
                    elseif section == "QuestTypeAlias" then next_cfg.QuestTypeAlias = {}
                    elseif section == "MonsterAlias" then next_cfg.MonsterAlias = {}
                    elseif section == "QuestAlias" then next_cfg.QuestAlias = {}
                    end
                end
            else
                local eq = s:find("=", 1, true)
                if eq then
                    local k = trim(s:sub(1, eq - 1))
                    local v = trim(s:sub(eq + 1))
                    if k ~= "" then
                        if section == "General" then
                            if k == "Language" then
                                local lv = v:lower()
                                if lv == "en" or lv == "english" then next_cfg.Language = "en"
                                elseif lv == "zh" or lv == "cn" or lv == "chinese" then next_cfg.Language = "zh" end
                            elseif k == "Enabled" then next_cfg.Enabled = parse_bool(v, next_cfg.Enabled)
                            elseif k == "PollMs" then
                                local n = tonumber(v)
                                if n then next_cfg.PollMs = math.max(200, math.min(10000, math.floor(n))) end
                            elseif k == "ClearRichPresence" then next_cfg.ClearRichPresence = parse_bool(v, next_cfg.ClearRichPresence)
                            elseif k == "InQuestFormat" and v ~= "" then next_cfg.InQuestFormat = v
                            elseif k == "ReplaceQuestWithTarget" then next_cfg.ReplaceQuestWithTarget = parse_bool(v, next_cfg.ReplaceQuestWithTarget)
                            elseif k == "ShowQuestType" then next_cfg.ShowQuestType = parse_bool(v, next_cfg.ShowQuestType)
                            elseif k == "ShowFieldCombat" then next_cfg.ShowFieldCombat = parse_bool(v, next_cfg.ShowFieldCombat)
                            elseif k == "FieldCombatFormat" and v ~= "" then next_cfg.FieldCombatFormat = v
                            elseif k == "ShowLocation" then next_cfg.ShowLocation = parse_bool(v, next_cfg.ShowLocation)
                            elseif k == "ShowActivity" then next_cfg.ShowActivity = parse_bool(v, next_cfg.ShowActivity)
                            elseif k == "LocationFormat" and v ~= "" then next_cfg.LocationFormat = v
                            elseif k == "ShowWeapon" then next_cfg.ShowWeapon = parse_bool(v, next_cfg.ShowWeapon)
                            elseif k == "IdleText" then next_cfg.IdleText = v
                            end
                        elseif section == "LocationAlias" and v ~= "" then
                            next_cfg.LocationAlias[k] = v
                        elseif section == "WeaponAlias" and v ~= "" then
                            next_cfg.WeaponAlias[k] = v
                        elseif section == "QuestTypeAlias" then
                            next_cfg.QuestTypeAlias[k] = v
                        elseif section == "MonsterAlias" and v ~= "" then
                            next_cfg.MonsterAlias[k] = v
                        elseif section == "QuestAlias" and v ~= "" then
                            next_cfg.QuestAlias[k] = v
                        end
                    end
                end
            end
        end
    end
    return next_cfg
end

local function read_file_raw(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function load_ini_if_changed(force)
    for _, path in ipairs(INI_PATHS) do
        local raw = read_file_raw(path)
        if raw then
            active_ini_path = path
            if force or raw ~= last_ini_raw then
                last_ini_raw = raw
                cfg = parse_ini_content(raw)
                log.info("[MHWildsSteamPresence] Loaded INI config from " .. path)
                return true
            end
            return false
        end
    end
    return false
end

local function sorted_keys(tbl, allow_empty)
    local keys = {}
    for k, v in pairs(tbl) do
        if type(k) == "string" and (allow_empty or non_empty(v)) then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    return keys
end

local function save_config_to_ini()
    local lines = {}
    if is_en() then
        lines[#lines + 1] = "; MHWildsSteamPresence — Real-time Steam Friends Rich Status for Monster Hunter Wilds"
        lines[#lines + 1] = "; Hot-reload supported: edits apply in ~1-2s, or press Insert in-game to edit via REFramework menu"
    else
        lines[#lines + 1] = "; MHWildsSteamPresence — 在 Steam 好友列表显示《怪物猎人：荒野》实时状态"
        lines[#lines + 1] = "; 支持热重载：修改本文件保存后约 1~2 秒内自动生效，或在游戏内按 Insert 打开 REFramework 菜单编辑"
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "[General]"
    lines[#lines + 1] = "Language=" .. tostring(cfg.Language or "en")
    lines[#lines + 1] = "Enabled=" .. (cfg.Enabled and "1" or "0")
    lines[#lines + 1] = "PollMs=" .. tostring(math.floor(cfg.PollMs or 500))
    lines[#lines + 1] = "ClearRichPresence=" .. (cfg.ClearRichPresence and "1" or "0")
    lines[#lines + 1] = "InQuestFormat=" .. tostring(cfg.InQuestFormat)
    lines[#lines + 1] = "ReplaceQuestWithTarget=" .. (cfg.ReplaceQuestWithTarget and "1" or "0")
    lines[#lines + 1] = "ShowQuestType=" .. (cfg.ShowQuestType and "1" or "0")
    lines[#lines + 1] = "ShowFieldCombat=" .. (cfg.ShowFieldCombat and "1" or "0")
    lines[#lines + 1] = "FieldCombatFormat=" .. tostring(cfg.FieldCombatFormat)
    lines[#lines + 1] = "ShowLocation=" .. (cfg.ShowLocation and "1" or "0")
    lines[#lines + 1] = "ShowActivity=" .. (cfg.ShowActivity and "1" or "0")
    lines[#lines + 1] = "LocationFormat=" .. tostring(cfg.LocationFormat)
    lines[#lines + 1] = "ShowWeapon=" .. (cfg.ShowWeapon and "1" or "0")
    lines[#lines + 1] = "IdleText=" .. tostring(cfg.IdleText)

    local function write_section(title, comment, tbl, allow_empty)
        lines[#lines + 1] = ""
        lines[#lines + 1] = "[" .. title .. "]"
        if comment then
            lines[#lines + 1] = "; " .. comment
        end
        for _, k in ipairs(sorted_keys(tbl, allow_empty)) do
            local val = trim(tbl[k])
            if val == "" then
                lines[#lines + 1] = k .. " ="
            else
                lines[#lines + 1] = k .. " = " .. val
            end
        end
    end

    if is_en() then
        write_section("LocationAlias", "Region/Stage name or enum = Custom display text", cfg.LocationAlias, false)
        write_section("WeaponAlias", "Weapon name = Custom display text", cfg.WeaponAlias, false)
        write_section("QuestTypeAlias", "Quest type = Custom prefix (leave blank to hide prefix)", cfg.QuestTypeAlias, true)
        write_section("MonsterAlias", "Monster name = Custom display text (e.g. Arkveld = White Wraith)", cfg.MonsterAlias, false)
        write_section("QuestAlias", "Quest title = Custom display text", cfg.QuestAlias, false)
    else
        write_section("LocationAlias", "区域原名/枚举 = 自定义显示文字", cfg.LocationAlias, false)
        write_section("WeaponAlias", "武器原名 = 自定义显示文字", cfg.WeaponAlias, false)
        write_section("QuestTypeAlias", "任务类型 = 自定义短名（留空则不显示该类型前缀）", cfg.QuestTypeAlias, true)
        write_section("MonsterAlias", "怪物原名 = 自定义显示文字（例如：锁刃龙 = 锁哥）", cfg.MonsterAlias, false)
        write_section("QuestAlias", "任务原名 = 自定义显示文字", cfg.QuestAlias, false)
    end

    local content = table.concat(lines, "\r\n") .. "\r\n"
    local save_path = CANONICAL_INI_PATH
    local f = io.open(save_path, "wb")
    if not f then
        save_path = active_ini_path
        f = io.open(save_path, "wb")
    end
    if f then
        f:write(content)
        f:close()
        active_ini_path = save_path
        last_ini_raw = content
        return true
    end
    return false
end

-- ============================================================================
-- Game State Readers
-- ============================================================================

local function get_master_character()
    local pm = sdk.get_managed_singleton("app.PlayerManager")
    if not pm then return nil end
    local mp = safe_call(pm, "getMasterPlayer")
    if not mp then return nil end
    return safe_call(mp, "get_Character")
end

local function get_weapon_info(char)
    if not char then return "", "", "", -1 end
    local wp_type = safe_call(char, "get_WeaponType")
    if type(wp_type) ~= "number" then
        local wp = safe_call(char, "get_Weapon")
        wp_type = safe_field(wp, "_WpType")
    end
    local sub_wp_type = nil
    local sub_wp = safe_call(char, "get_ReserveWeapon")
    if sub_wp then
        sub_wp_type = safe_field(sub_wp, "_WpType")
    end

    local function resolve_wp(t)
        local raw_name = get_localized_weapon_name(t)
        local en_full = (type(t) == "number") and DEFAULT_WEAPON_FULL_EN[t] or nil
        if is_en() then
            local key = en_full or raw_name
            if not key then return "", "" end
            local alias = non_empty(cfg.WeaponAlias[key])
                or (raw_name and non_empty(cfg.WeaponAlias[raw_name]))
            return alias or DEFAULT_WEAPON_NAMES_EN[t] or key, key
        end
        if not raw_name then return "", "" end
        local alias = non_empty(cfg.WeaponAlias[raw_name])
            or (en_full and non_empty(cfg.WeaponAlias[en_full]))
        return alias or raw_name, raw_name
    end

    local wp_disp, wp_raw = resolve_wp(wp_type)
    local sub_disp = resolve_wp(sub_wp_type)
    return wp_disp, sub_disp, wp_raw, (type(wp_type) == "number" and wp_type or -1)
end

local function get_hunter_rank()
    if not m_hunter_rank then return 0 end
    local hr = try(function() return m_hunter_rank:call(nil) end)
    if type(hr) == "number" and hr > 0 then
        return math.floor(hr)
    end
    return 0
end

local function get_session_member_count(session_type)
    local nm = sdk.get_managed_singleton("app.NetworkManager")
    if not nm then return 0 end
    local uim = safe_call(nm, "get_UserInfoManager")
    if not uim then return 0 end
    local n = safe_call(uim, "getMemberNum", session_type)
    if type(n) == "number" and n >= 0 then
        return math.floor(n)
    end
    return 0
end

local function map_mission_type(type_enum_name, is_arena)
    local en = is_en()
    local raw_label = en and "Quest" or "任务"
    local is_event = false
    if is_arena then
        raw_label = en and "Arena Quest" or "斗技大会"
    else
        local upper = tostring(type_enum_name or ""):upper()
        if upper:find("EVENT") then
            raw_label = en and "Event Quest" or "活动任务"
            is_event = true
        elseif upper:find("CHALLENGE") then
            raw_label = en and "Challenge Quest" or "挑战任务"
        elseif upper:find("MAIN") or upper:find("STORY") then
            raw_label = en and "Main Quest" or "主线任务"
        elseif upper:find("SIDE") then
            raw_label = en and "Side Mission" or "支线任务"
        elseif upper:find("KEEP") or upper:find("INVEST") then
            raw_label = en and "Investigation" or "调查任务"
        elseif upper:find("FIELD") or upper:find("LOCAL") then
            raw_label = en and "Field Survey" or "实地调查"
        elseif upper:find("FREE") or upper:find("OPTIONAL") then
            raw_label = en and "Optional Quest" or "自由任务"
        end
    end
    local alias = cfg.QuestTypeAlias[raw_label]
    if alias ~= nil then
        return trim(alias), raw_label
    end
    if is_event then
        return "", raw_label
    end
    return raw_label, raw_label
end

local function resolve_monster_name_from_ctx(ctx)
    if not ctx then return nil, nil end
    local em_id = safe_call(ctx, "get_EmID")
    local raw_name = get_localized_enemy_name(em_id)
    if not raw_name then return nil, nil end
    ensure_monster_in_catalog(raw_name, em_id, ENEMY_ID_TYPES[em_id])
    return non_empty(cfg.MonsterAlias[raw_name]) or raw_name, raw_name
end

local function collect_quest_targets(director)
    local targets = {}
    local raw_targets = {}
    local seen = {}

    local function add_enemy(enemy)
        if not enemy then return end
        local ctx_holder = safe_field(enemy, "_Context")
        local ctx = safe_field(ctx_holder, "_Em")
        local disp, raw_name = resolve_monster_name_from_ctx(ctx)
        if disp and raw_name and not seen[raw_name] then
            seen[raw_name] = true
            targets[#targets + 1] = disp
            raw_targets[#raw_targets + 1] = raw_name
        end
    end

    local param = safe_field(director, "<Param>k__BackingField")
    local keys = safe_field(param, "TargetEmAccessKeys")
    if keys and m_enemy_of_key then
        each_item(keys, function(key)
            local enemy = try(function() return m_enemy_of_key:call(nil, key, true) end)
            add_enemy(enemy)
        end)
    end

    if #targets == 0 and m_quest_boss_list and m_enemy_of_key then
        local boss_keys = try(function() return m_quest_boss_list:call(nil) end)
        each_item(boss_keys, function(key)
            local enemy = try(function() return m_enemy_of_key:call(nil, key, true) end)
            add_enemy(enemy)
        end)
    end

    return targets, raw_targets
end

local function collect_field_combat_monsters(char)
    local targets = {}
    local raw_targets = {}
    local seen = {}
    if not char then return targets, raw_targets end
    if safe_call(char, "get_IsCombatBoss") ~= true then
        return targets, raw_targets
    end
    local combat_list = safe_call(char, "get_CombatEnemyList")
    if combat_list and m_enemy_of_key then
        each_item(combat_list, function(key)
            local enemy = try(function() return m_enemy_of_key:call(nil, key, true) end)
            if enemy then
                local ctx = safe_field(safe_field(enemy, "_Context"), "_Em")
                local is_boss = safe_call(ctx, "get_IsBoss")
                if is_boss == nil or is_boss == true then
                    local disp, raw_name = resolve_monster_name_from_ctx(ctx)
                    if disp and raw_name and not seen[raw_name] then
                        seen[raw_name] = true
                        targets[#targets + 1] = disp
                        raw_targets[#raw_targets + 1] = raw_name
                    end
                end
            end
        end)
    end
    return targets, raw_targets
end

local quest_probe_written = false

local function format_method_sig(m)
    local mn = try(function() return m:get_name() end) or "?"
    local rt = try(function() return m:get_return_type():get_full_name() end) or "?"
    local ptypes = try(function() return m:get_param_types() end) or {}
    local pnames = {}
    for _, pt in ipairs(ptypes) do
        pnames[#pnames + 1] = try(function() return pt:get_full_name() end) or "?"
    end
    local st = try(function() return m:is_static() end) and "static " or ""
    return st .. mn .. "(" .. table.concat(pnames, ", ") .. ") -> " .. rt
end

local function dump_object_reflection(lines, label, obj, dump_all_fields)
    lines[#lines + 1] = "=== " .. label .. " ==="
    if obj == nil then
        lines[#lines + 1] = "  (nil)"
        return
    end
    lines[#lines + 1] = "  lua_type=" .. type(obj) .. " tostring=" .. tostring(obj)
    local td = try(function() return obj:get_type_definition() end)
    if not td then return end
    local full_name = try(function() return td:get_full_name() end) or "?"
    lines[#lines + 1] = "  type=" .. tostring(full_name)
    local cur = td
    local depth = 0
    while cur and depth < 4 do
        local cname = try(function() return cur:get_full_name() end) or "?"
        if cname == "System.Object" then break end
        lines[#lines + 1] = "  [class " .. cname .. "]"
        for _, f in ipairs(try(function() return cur:get_fields() end) or {}) do
            local fn = try(function() return f:get_name() end) or "?"
            local ft = try(function() return f:get_type():get_full_name() end) or "?"
            local fnl = fn:lower()
            if dump_all_fields or fnl:find("title") or fnl:find("name") or fnl:find("msg") or fnl:find("guid") or fnl:find("text") or fnl:find("id") or fnl:find("quest") or fnl:find("mission") or fnl:find("event") or fnl:find("stream") or fnl:find("str") or fnl:find("param") then
                local val_note = ""
                if not try(function() return f:is_static() end) then
                    local fv = try(function() return f:get_data(obj) end)
                    if fv == nil then
                        val_note = " = nil"
                    elseif type(fv) == "string" or type(fv) == "number" or type(fv) == "boolean" then
                        val_note = " = " .. tostring(fv)
                    elseif ft == "System.Guid" then
                        local gstr = safe_call(fv, "ToString") or tostring(fv)
                        local mtxt = get_guid_text(fv)
                        val_note = " = Guid(" .. tostring(gstr) .. ") msg=" .. tostring(mtxt)
                    else
                        val_note = " = " .. tostring(fv)
                    end
                end
                lines[#lines + 1] = "    F " .. fn .. " : " .. ft .. val_note
            end
        end
        for _, m in ipairs(try(function() return cur:get_methods() end) or {}) do
            local mn = try(function() return m:get_name() end) or "?"
            local mnl = mn:lower()
            if dump_all_fields or mnl:find("title") or mnl:find("name") or mnl:find("msg") or mnl:find("guid") or mnl:find("text") or mnl:find("quest") or mnl:find("mission") or mnl:find("event") or mnl:find("stream") then
                lines[#lines + 1] = "    M " .. format_method_sig(m)
            end
        end
        cur = try(function() return cur:get_parent_type() end)
        depth = depth + 1
    end
end

local function dump_type_methods(lines, type_name, pattern_fn)
    lines[#lines + 1] = "=== Type Methods: " .. type_name .. " ==="
    local td = sdk.find_type_definition(type_name)
    if not td then
        lines[#lines + 1] = "  (type not found)"
        return
    end
    for _, m in ipairs(try(function() return td:get_methods() end) or {}) do
        local mn = try(function() return m:get_name() end) or ""
        if not pattern_fn or pattern_fn(mn:lower()) then
            lines[#lines + 1] = "  " .. format_method_sig(m)
        end
    end
end

local function resolve_message_info_obj(obj, depth_guard)
    if obj == nil then return nil, nil end
    depth_guard = depth_guard or 0
    if depth_guard > 2 then return nil, nil end

    if type(obj) == "string" then
        local c = clean_text(obj)
        if is_valid_game_label(c) then return c, "string" end
        return nil, nil
    end

    local obj_type = try(function() return obj:get_type_definition():get_full_name() end) or ""

    -- 1. If obj is System.Guid, resolve via via.gui.message.get(System.Guid)
    if obj_type == "System.Guid" then
        local direct_guid = get_guid_text(obj)
        if is_valid_game_label(direct_guid) then
            return direct_guid, "direct_guid"
        end
        return nil, nil
    end

    -- 2. Direct app.MessageUtil.createMessage(ace.cGUIMessageInfo)
    if obj_type == "ace.cGUIMessageInfo" and m_create_message then
        local s = clean_text(try(function() return m_create_message:call(nil, obj) end))
        if is_valid_game_label(s) then return s, "MessageUtil.createMessage" end
    end

    -- 3. Type-checked static methods on app.MessageUtil / ace.GUIMessageUtil taking obj_type
    if obj_type ~= "" then
        for _, uname in ipairs({ "app.MessageUtil", "ace.GUIMessageUtil" }) do
            local utd = sdk.find_type_definition(uname)
            if utd then
                for _, m in ipairs(try(function() return utd:get_methods() end) or {}) do
                    if try(function() return m:is_static() end) then
                        local mn = try(function() return m:get_name() end) or ""
                        local mnl = mn:lower()
                        if mnl:find("message") or mnl:find("text") then
                            local ptypes = try(function() return m:get_param_types() end) or {}
                            local p0 = ptypes[1] and try(function() return ptypes[1]:get_full_name() end) or ""
                            if p0 == obj_type then
                                if #ptypes == 1 then
                                    local r = try(function() return m:call(nil, obj) end)
                                    local s = clean_text(r)
                                    if is_valid_game_label(s) then return s, uname .. "." .. mn end
                                elseif #ptypes == 2 then
                                    local p1 = ptypes[2] and try(function() return ptypes[2]:get_full_name() end) or ""
                                    if p1 == "System.Boolean" then
                                        for _, bv in ipairs({ false, true }) do
                                            local r = try(function() return m:call(nil, obj, bv) end)
                                            local s = clean_text(r)
                                            if is_valid_game_label(s) then return s, uname .. "." .. mn .. "(bool)" end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- 4. Inspect common getters & fields on ace.cGUIMessageInfo / wrapper objects
    for _, getter in ipairs({ "get_Text", "get_Message", "get_MsgText", "getMessage", "get_DirectText", "get_FreeText", "get_RawText", "get_Title", "get_Name" }) do
        local r = safe_call(obj, getter)
        if type(r) == "string" then
            local s = clean_text(r)
            if is_valid_game_label(s) then return s, "obj:" .. getter end
        end
    end
    for _, getter in ipairs({ "get_MsgID", "get_MsgId", "get_Guid", "get_GUID", "get_MessageId", "get_MessageID" }) do
        local g = safe_call(obj, getter)
        if g ~= nil then
            local s = get_guid_text(g)
            if is_valid_game_label(s) then return s, "obj:" .. getter end
        end
    end

    -- 5. Dynamic reflection over all System.String / System.Guid / ace.cGUIMessageInfo fields of obj
    local td = try(function() return obj:get_type_definition() end)
    if td then
        local cur = td
        local depth = 0
        while cur and depth < 3 do
            local cname = try(function() return cur:get_full_name() end) or ""
            if cname == "System.Object" then break end
            for _, f in ipairs(try(function() return cur:get_fields() end) or {}) do
                if not try(function() return f:is_static() end) then
                    local ftype = try(function() return f:get_type():get_full_name() end) or ""
                    local fname = try(function() return f:get_name() end) or ""
                    if ftype == "System.String" then
                        local sv = try(function() return f:get_data(obj) end)
                        local s = clean_text(sv)
                        if is_valid_game_label(s) then return s, "reflect_str." .. fname end
                    elseif ftype == "System.Guid" then
                        local g = try(function() return f:get_data(obj) end)
                        if g ~= nil then
                            local s = get_guid_text(g)
                            if is_valid_game_label(s) then return s, "reflect_guid." .. fname end
                        end
                    elseif ftype == "ace.cGUIMessageInfo" and depth_guard < 1 then
                        local sub = try(function() return f:get_data(obj) end)
                        if sub ~= nil and sub ~= obj then
                            local s, src = resolve_message_info_obj(sub, depth_guard + 1)
                            if s then return s, "reflect_msg." .. fname .. "/" .. tostring(src) end
                        end
                    end
                end
            end
            cur = try(function() return cur:get_parent_type() end)
            depth = depth + 1
        end
    end

    return nil, nil
end

local function extract_quest_title(mm, director, data)
    local title_obj = safe_call(data, "get_TitleText")
    local quest_data = safe_call(data, "get_QuestData")
    local keep_data = safe_call(data, "get_KeepQuestData")
    local mission_id = safe_call(data, "get_MissionId")
    local mission_type = safe_call(data, "get_MissionType")

    local probe_notes = {}

    -- Typed argument table for 100% type-safe static method invocation (no SEH crashes!)
    local typed_args = {}
    local function register_arg(obj, explicit_type)
        if obj == nil then return end
        if explicit_type then
            typed_args[explicit_type] = obj
            return
        end
        local tn = try(function() return obj:get_type_definition():get_full_name() end)
        if tn and tn ~= "" then
            typed_args[tn] = obj
        end
    end
    register_arg(data)
    register_arg(quest_data)
    register_arg(keep_data)
    register_arg(title_obj)
    register_arg(director)
    register_arg(mm)
    if mission_id ~= nil then
        typed_args["app.MissionIDList.ID"] = mission_id
    end
    if mission_type ~= nil then
        typed_args["app.MissionTypeList.TYPE"] = mission_type
    end

    local function invoke_typed_static(util_name, m)
        local mn = try(function() return m:get_name() end) or ""
        local ptypes = try(function() return m:get_param_types() end) or {}
        if #ptypes == 0 then return nil, nil end

        local args = {}
        local optional_bool_idx = nil
        for i, pt in ipairs(ptypes) do
            local tn = try(function() return pt:get_full_name() end) or ""
            if typed_args[tn] ~= nil then
                args[i] = typed_args[tn]
            elseif tn == "System.Boolean" and i > 1 and optional_bool_idx == nil then
                optional_bool_idx = i
                args[i] = false
            else
                return nil, nil
            end
        end

        local function try_call_once(call_args, tag)
            local r = try(function() return m:call(nil, table.unpack(call_args)) end)
            probe_notes[#probe_notes + 1] = "  tried " .. util_name .. "." .. mn .. tag .. " -> " .. type(r) .. ":" .. tostring(r)
            if r ~= nil then
                local s, src = resolve_message_info_obj(r)
                if s then return s, util_name .. "." .. mn .. tag .. "/" .. tostring(src) end
            end
            return nil, nil
        end

        local s, src = try_call_once(args, "")
        if s then return s, src end
        if optional_bool_idx ~= nil then
            args[optional_bool_idx] = true
            s, src = try_call_once(args, "(true)")
            if s then return s, src end
        end
        return nil, nil
    end

    -- 1. Try direct ace.cGUIMessageInfo resolution on data:get_TitleText()
    if title_obj ~= nil then
        local s, src = resolve_message_info_obj(title_obj)
        if s then return s, src end
    end

    -- 2. Priority: type-safe static methods on app.MessageUtil (especially createQuestTitleMessage!)
    for _, util_name in ipairs({ "app.MessageUtil", "app.QuestUtil", "app.MissionUtil", "app.QuestDef", "app.MissionDef", "app.GUIUtilApp" }) do
        local utd = sdk.find_type_definition(util_name)
        if utd then
            local methods = try(function() return utd:get_methods() end) or {}
            -- First pass: methods explicitly containing "questtitle" or "missiontitle"
            for _, m in ipairs(methods) do
                if try(function() return m:is_static() end) then
                    local mnl = (try(function() return m:get_name() end) or ""):lower()
                    if mnl:find("questtitle") or mnl:find("missiontitle") or (mnl:find("quest") and mnl:find("title")) or (mnl:find("mission") and mnl:find("title")) then
                        local s, src = invoke_typed_static(util_name, m)
                        if s then return s, src end
                    end
                end
            end
            -- Second pass: quest/mission name methods
            for _, m in ipairs(methods) do
                if try(function() return m:is_static() end) then
                    local mnl = (try(function() return m:get_name() end) or ""):lower()
                    if (mnl:find("quest") or mnl:find("mission")) and (mnl:find("name") or mnl:find("text")) and not mnl:find("detail") and not mnl:find("client") and not mnl:find("condition") then
                        local s, src = invoke_typed_static(util_name, m)
                        if s then return s, src end
                    end
                end
            end
        end
    end

    -- 3. Try getters & reflection on data:get_QuestData() and data:get_KeepQuestData()
    for label, sub_obj in pairs({ QuestData = quest_data, KeepQuestData = keep_data }) do
        if sub_obj ~= nil then
            for _, mname in ipairs({ "get_Title", "get_TitleText", "get_QuestTitle", "get_QuestName", "get_Name", "get_TitleMsgId", "get_TitleMsgID", "get_TitleGuid" }) do
                local v = safe_call(sub_obj, mname)
                if v ~= nil then
                    local s, src = resolve_message_info_obj(v)
                    if s then return s, label .. ":" .. mname .. "/" .. tostring(src) end
                end
            end
            local s, src = resolve_message_info_obj(sub_obj)
            if s then return s, label .. "/" .. tostring(src) end
        end
    end

    -- 4. One-shot detailed reflection probe file if title is STILL missing
    if not quest_probe_written and data ~= nil then
        quest_probe_written = true
        local lines = {
            "MHWildsSteamPresence Quest Title Probe v2",
            "MissionId=" .. tostring(mission_id) .. " MissionType=" .. tostring(mission_type) .. " (" .. tostring(MISSION_TYPES[mission_type]) .. ")",
            "=== Attempted Typed Calls ===",
        }
        for _, n in ipairs(probe_notes) do lines[#lines + 1] = n end
        dump_object_reflection(lines, "data:get_TitleText() [ALL]", title_obj, true)
        dump_object_reflection(lines, "data:get_QuestData() [ALL]", quest_data, true)
        dump_object_reflection(lines, "data:get_KeepQuestData() [ALL]", keep_data, true)
        dump_type_methods(lines, "app.MessageUtil", function(s) return s:find("quest") or s:find("mission") or s:find("title") or s:find("message") end)
        dump_type_methods(lines, "app.QuestUtil", function(s) return s:find("title") or s:find("name") or s:find("text") or s:find("event") or s:find("stream") end)
        dump_type_methods(lines, "app.MissionUtil", function(s) return s:find("title") or s:find("name") or s:find("text") or s:find("event") or s:find("stream") end)
        dump_object_reflection(lines, "app.MissionManager", mm, false)
        local pf = io.open(QUEST_PROBE_TXT, "wb")
        if pf then
            pf:write(table.concat(lines, "\r\n") .. "\r\n")
            pf:close()
        end
    end

    return nil, "none"
end

local function read_active_quest()
    local mm = sdk.get_managed_singleton("app.MissionManager")
    if not mm or safe_call(mm, "get_IsActiveQuest") ~= true then
        return nil
    end
    local director = safe_call(mm, "get_QuestDirector")
    if not director then return nil end
    local data = safe_call(director, "get_QuestData")

    local is_arena = safe_call(data, "isArenaQuest") == true
    local mission_type_id = safe_call(data, "get_MissionType")
    local mission_type_enum = MISSION_TYPES[mission_type_id]
    local quest_type_short, quest_type_raw = map_mission_type(mission_type_enum, is_arena)

    local raw_title, title_source = extract_quest_title(mm, director, data)
    local aliased_title = raw_title and (non_empty(cfg.QuestAlias[raw_title]) or raw_title) or ""

    local targets, raw_targets = collect_quest_targets(director)

    local q_members = get_session_member_count(SESSION_QUEST)
    local players = math.max(1, q_members)

    local max_players = is_arena and 2 or 4
    local probed_max = safe_call(data, "get_MaxMemberNum")
        or safe_call(data, "get_MaxPlayerNum")
        or safe_call(data, "get_MemberNum")
    if type(probed_max) == "number" and probed_max >= 1 and probed_max <= 16 then
        max_players = math.floor(probed_max)
    end
    if players > max_players then
        max_players = players
    end

    return {
        is_playing = safe_call(mm, "get_IsPlayingQuest") == true,
        is_arena = is_arena,
        mission_type_enum = tostring(mission_type_enum or mission_type_id or ""),
        quest_type = quest_type_short,
        quest_type_raw = quest_type_raw,
        title = aliased_title,
        raw_title = raw_title or "",
        title_source = title_source or "none",
        targets = targets,
        raw_targets = raw_targets,
        players = players,
        max_players = max_players,
    }
end

local function is_in_training_area(char)
    if not char then return false end
    local ctrl = safe_call(char, "get_ASkillController")
    if ctrl and safe_call(ctrl, "get_IsInTrainingArea") == true then
        return true
    end
    return false
end

local function is_fishing(char)
    if not char then return false end
    local ext = safe_call(char, "get_HunterExtend")
    local fish = safe_call(ext, "get_Fishing")
    return fish ~= nil and safe_call(fish, "get_IsUpdate") == true and safe_field(fish, "_IsRodSetup") == true
end

local function read_facility_activity(char)
    if not cfg.ShowActivity then return nil end

    local en = is_en()
    local act_table = en and FACILITY_ACTIVITY_EN or FACILITY_ACTIVITY_ZH
    if CAMP_MENU_ID ~= nil then
        local gm = sdk.get_managed_singleton("app.GUIManager")
        local gui = safe_call(gm, "getGUI(app.GUIID.ID)", CAMP_MENU_ID)
        if gui and (safe_call(gui, "get_IsVisible") == true or safe_call(gui, "get_IsOpen") == true) then
            local menu_val = safe_field(gui, "_CurrentMenu")
            local menu_name = FACILITY_TYPES[menu_val]
            if menu_name and act_table[menu_name] then
                return act_table[menu_name]
            end
        end
    end

    if safe_call(char, "get_IsInTent") == true or safe_call(char, "get_IsInTempTent") == true then
        return non_empty(cfg.LocationAlias["Tent"])
            or non_empty(cfg.LocationAlias["帐篷"])
            or (en and "Preparing in Tent..." or "在帐篷整备中...")
    end

    if is_fishing(char) then
        return en and "Fishing..." or "钓鱼中..."
    end

    return nil
end

local function read_location_info(char)
    local en = is_en()
    local mfm = sdk.get_managed_singleton("app.MasterFieldManager")
    local stage_id = safe_call(mfm, "get_CurrentStage")
    local stage_enum = (type(stage_id) == "number" and STAGE_TYPES[stage_id]) or ""
    local stage_full = get_localized_stage_name(stage_id) or ""

    if is_valid_game_label(stage_full) then
        ensure_stage_in_catalog(stage_full, stage_enum, stage_id)
    end

    local area_id = safe_call(safe_call(char, "get_LifeArea"), "get_NowArea")
    local area_enum = (type(area_id) == "number" and AREA_TYPES[area_id]) or ""
    local in_camp = (area_enum == "BASE_CAMP") or (safe_call(char, "get_IsInBaseCamp") == true)
    local in_village = (area_enum == "VILLAGE")
    local in_training = is_in_training_area(char)

    local info = {
        stage_id = stage_id or -1,
        stage_enum = stage_enum,
        stage_name = stage_full,
        area_enum = area_enum,
        in_camp = in_camp,
        in_village = in_village,
        in_training = in_training,
        location_key = stage_full,
        location_text = "",
    }

    -- 1. Training Area (verified strictly by engine flag or localized training name; NEVER ST502!)
    local lower_stage = stage_full:lower()
    if in_training or stage_full:find("训练") or stage_full:find("锻炼") or lower_stage:find("training") then
        info.location_key = is_valid_game_label(stage_full) and stage_full or (en and "Training Area" or "锻炼区域")
        info.location_text = non_empty(cfg.LocationAlias[stage_full])
            or non_empty(cfg.LocationAlias["Training Area"])
            or non_empty(cfg.LocationAlias["锻炼区域"])
            or non_empty(cfg.LocationAlias["训练场"])
            or (en and "Practicing in Training Area" or "在锻炼区域练招中...")
        return info
    end

    -- 2. Facility / Tent / Fishing activity
    local act = read_facility_activity(char)
    if act then
        info.location_text = act
        return info
    end

    -- 3. Grand Hub (大集会所 — confirmed stage_id 502 / ST502 in MHWilds!)
    if stage_id == 502 or stage_enum == "ST502" or stage_full:find("大集会") or stage_full:find("集会")
        or lower_stage:find("grand hub") or lower_stage:find("gathering hub") then
        info.location_key = is_valid_game_label(stage_full) and stage_full or (en and "Grand Hub" or "大集会所")
        info.location_text = non_empty(cfg.LocationAlias[stage_full])
            or non_empty(cfg.LocationAlias["Grand Hub"])
            or non_empty(cfg.LocationAlias["大集会所"])
            or non_empty(cfg.LocationAlias[stage_enum])
            or (en and "Chilling in Grand Hub" or "在大集会所闲逛中...")
        return info
    end

    -- 4. Any other Stage (respects user's custom LocationAlias first!)
    if stage_full ~= "" then
        info.location_key = stage_full
        if in_camp then
            local camp_override = non_empty(cfg.LocationAlias[stage_full .. " Base Camp"])
                or non_empty(cfg.LocationAlias[stage_full .. "·大本营"])
            if camp_override then
                info.location_text = camp_override
                return info
            end
        elseif in_village then
            local vil_override = non_empty(cfg.LocationAlias[stage_full .. " Village"])
                or non_empty(cfg.LocationAlias[stage_full .. "·聚落"])
            if vil_override then
                info.location_text = vil_override
                return info
            end
        end

        local stage_override = non_empty(cfg.LocationAlias[stage_full]) or non_empty(cfg.LocationAlias[stage_enum])
        if stage_override then
            info.location_text = stage_override
            return info
        end

        if in_camp then
            info.location_text = non_empty(cfg.LocationAlias["Base Camp"])
                or non_empty(cfg.LocationAlias["大本营"])
                or (en and (stage_full .. " Base Camp") or (stage_full .. "大本营"))
        elseif in_village then
            info.location_text = en and ("In " .. stage_full) or ("在" .. stage_full .. "闲逛中")
        else
            info.location_text = en and ("Exploring " .. stage_full) or ("在" .. stage_full .. "调查中")
        end
        return info
    end

    local enum_override = non_empty(cfg.LocationAlias[stage_enum])
    if enum_override then
        info.location_text = enum_override
        return info
    end

    if in_camp then
        info.location_key = en and "Base Camp" or "大本营"
        info.location_text = non_empty(cfg.LocationAlias["Base Camp"])
            or non_empty(cfg.LocationAlias["大本营"])
            or (en and "At Base Camp" or "在大本营整备中")
    elseif in_village then
        info.location_text = en and "In Village" or "在聚落闲逛中"
    else
        info.location_text = en and "On Field Survey" or "实地调查中"
    end
    return info
end

-- ============================================================================
-- Template Formatting
-- ============================================================================

local function apply_template(tpl, vars)
    local out = tpl:gsub("{([%w_]+)}", function(key)
        local v = vars[key]
        if v == nil then return "" end
        return tostring(v)
    end)
    out = out:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return out
end

local function append_weapon_if_needed(text, tpl, weapon)
    if not cfg.ShowWeapon or not weapon or weapon == "" then
        return text
    end
    if tpl:find("{weapon}", 1, true) then
        return text
    end
    return text .. " · " .. weapon
end

local last_snapshot = {
    mode = "idle",
    raw_title = "",
    truncated_title = "",
    byte_len = 0,
    weapon = "",
    weapon_raw = "",
    weapon_type = -1,
    sub_weapon = "",
    hr = 0,
    players = 1,
    max_players = 4,
    lobby_players = 0,
    quest = nil,
    location = nil,
    field_targets = {},
    field_raw_targets = {},
}

local function build_presence_snapshot()
    local char = get_master_character()
    local snap = {
        mode = "idle",
        raw_title = cfg.IdleText,
        truncated_title = "",
        byte_len = 0,
        weapon = "",
        weapon_raw = "",
        weapon_type = -1,
        sub_weapon = "",
        hr = get_hunter_rank(),
        players = 1,
        max_players = 4,
        lobby_players = get_session_member_count(SESSION_LOBBY),
        quest = nil,
        location = nil,
        field_targets = {},
        field_raw_targets = {},
    }

    if not char then
        snap.mode = "idle"
        snap.raw_title = cfg.IdleText
        snap.truncated_title = truncate_utf8_bytes(snap.raw_title, STEAM_MAX_BYTES)
        snap.byte_len = #snap.truncated_title
        return snap
    end

    local weapon, sub_weapon, weapon_raw, weapon_type = get_weapon_info(char)
    snap.weapon = weapon or ""
    snap.weapon_raw = weapon_raw or ""
    snap.weapon_type = weapon_type
    snap.sub_weapon = sub_weapon or ""

    local loc = read_location_info(char)
    snap.location = loc

    local q = read_active_quest()
    snap.quest = q

    local link_members = get_session_member_count(SESSION_LINK)
    local out_players = math.max(1, link_members)

    local en = is_en()
    if q then
        snap.mode = "quest"
        snap.players = q.players
        snap.max_players = q.max_players

        local targets_str = table.concat(q.targets, en and " & " or "、")
        local hunt_str = (#q.targets > 0) and (en and ("Hunting " .. targets_str) or ("狩猎" .. targets_str .. "中")) or ""

        local quest_display = ""
        if cfg.ReplaceQuestWithTarget and hunt_str ~= "" then
            quest_display = hunt_str
        elseif q.title ~= "" then
            quest_display = q.title
        elseif hunt_str ~= "" then
            quest_display = hunt_str
        elseif q.quest_type ~= "" then
            quest_display = q.quest_type_raw
        else
            quest_display = en and "In Quest" or "任务中"
        end

        if cfg.ShowQuestType and not cfg.InQuestFormat:find("{questType}", 1, true) and q.quest_type ~= "" then
            if not quest_display:find(q.quest_type, 1, true) then
                quest_display = q.quest_type .. (en and ": " or "·") .. quest_display
            end
        end

        local vars = {
            quest = quest_display,
            title = q.title,
            questType = q.quest_type,
            targets = targets_str,
            hunt = hunt_str,
            players = q.players,
            maxPlayers = q.max_players,
            location = loc.location_text,
            stage = loc.stage_name,
            weapon = snap.weapon,
            subWeapon = snap.sub_weapon,
            hr = snap.hr,
            lobbyPlayers = snap.lobby_players,
        }

        local rendered = apply_template(cfg.InQuestFormat, vars)
        rendered = append_weapon_if_needed(rendered, cfg.InQuestFormat, snap.weapon)
        snap.raw_title = rendered
    else
        snap.players = out_players
        snap.max_players = 4

        local field_targets, field_raw_targets = {}, {}
        if cfg.ShowFieldCombat then
            field_targets, field_raw_targets = collect_field_combat_monsters(char)
        end
        snap.field_targets = field_targets
        snap.field_raw_targets = field_raw_targets

        if #field_targets > 0 then
            snap.mode = "field_combat"
            local targets_str = table.concat(field_targets, en and " & " or "、")
            local hunt_str = en and ("Hunting " .. targets_str) or ("狩猎" .. targets_str .. "中")
            local vars = {
                quest = hunt_str,
                title = "",
                questType = en and "Field Survey" or "实地调查",
                targets = targets_str,
                hunt = hunt_str,
                players = snap.players,
                maxPlayers = snap.max_players,
                location = loc.location_text,
                stage = loc.stage_name,
                weapon = snap.weapon,
                subWeapon = snap.sub_weapon,
                hr = snap.hr,
                lobbyPlayers = snap.lobby_players,
            }
            local rendered = apply_template(cfg.FieldCombatFormat, vars)
            rendered = append_weapon_if_needed(rendered, cfg.FieldCombatFormat, snap.weapon)
            snap.raw_title = rendered
        elseif cfg.ShowLocation then
            snap.mode = "location"
            local vars = {
                quest = "",
                title = "",
                questType = "",
                targets = "",
                hunt = "",
                players = snap.players,
                maxPlayers = snap.max_players,
                location = loc.location_text,
                stage = loc.stage_name,
                weapon = snap.weapon,
                subWeapon = snap.sub_weapon,
                hr = snap.hr,
                lobbyPlayers = snap.lobby_players,
            }
            local rendered = apply_template(cfg.LocationFormat, vars)
            rendered = append_weapon_if_needed(rendered, cfg.LocationFormat, snap.weapon)
            snap.raw_title = rendered
        else
            snap.mode = "idle"
            snap.raw_title = cfg.IdleText
        end
    end

    if snap.raw_title == "" then
        snap.raw_title = cfg.IdleText
    end
    snap.truncated_title = truncate_utf8_bytes(snap.raw_title, STEAM_MAX_BYTES)
    snap.byte_len = #snap.truncated_title
    return snap
end

-- ============================================================================
-- IPC Sync Loop (Lua -> desired.json -> C++ Plugin -> Steam)
-- ============================================================================

local last_poll_clock = 0
local last_ini_clock = 0
local last_sent_key = nil
local last_send_clock = 0
local seq_counter = 0

local function push_desired_to_plugin(force)
    local payload = {
        enabled = cfg.Enabled,
        title = last_snapshot.truncated_title,
        default_title = "Monster Hunter Wilds",
        clear_rich_presence = cfg.ClearRichPresence,
        poll_ms = cfg.PollMs,
    }
    local key = tostring(payload.enabled) .. "|" .. tostring(payload.clear_rich_presence) .. "|" .. tostring(payload.title)
    local now = os.clock()
    if force or key ~= last_sent_key or (now - last_send_clock) >= 30.0 then
        seq_counter = seq_counter + 1
        payload.seq = seq_counter
        if pcall(json.dump_file, DESIRED_JSON, payload) then
            last_sent_key = key
            last_send_clock = now
        end
    end
end

load_ini_if_changed(true)

re.on_frame(function()
    local now = os.clock()

    if now - last_ini_clock >= 1.5 then
        last_ini_clock = now
        if load_ini_if_changed(false) then
            last_sent_key = nil
        end
    end

    local poll_sec = math.max(0.2, (cfg.PollMs or 500) / 1000.0)
    if now - last_poll_clock < poll_sec then
        return
    end
    last_poll_clock = now

    local snap = try(build_presence_snapshot)
    if snap then
        last_snapshot = snap
        push_desired_to_plugin(false)
    end
end)

-- ============================================================================
-- Optional CJK Font Helper & REFramework ImGui Menu
-- ============================================================================

local cjk_font = nil
local cjk_font_checked = false
local has_cjk_font = false

local GLYPH_RANGES = {
    0x0020, 0x00FF,
    0x2000, 0x206F,
    0x3000, 0x30FF,
    0xFF00, 0xFFEF,
    0x4E00, 0x9FFF,
    0,
}

local function try_push_cjk_font()
    if is_en() then
        return false
    end
    if not cjk_font_checked then
        cjk_font_checked = true
        local ok, sz = pcall(imgui.get_default_font_size)
        local font_size = (ok and type(sz) == "number" and sz >= 12) and sz or 18
        for _, font_name in ipairs({ "NotoSansCJKsc-Regular.otf", "msyh.ttc", "msyh.ttf", "simhei.ttf" }) do
            local load_ok, f = pcall(imgui.load_font, font_name, font_size, GLYPH_RANGES)
            if load_ok and f ~= nil then
                cjk_font = f
                has_cjk_font = true
                break
            end
        end
    end
    if cjk_font ~= nil then
        imgui.push_font(cjk_font)
        return true
    end
    return false
end

local plugin_status_cache = nil
local plugin_status_clock = 0

local function read_plugin_status()
    local now = os.clock()
    if now - plugin_status_clock >= 1.5 then
        plugin_status_clock = now
        local st = try(function() return json.load_file(STATUS_JSON) end)
        if type(st) == "table" then
            plugin_status_cache = st
        end
    end
    return plugin_status_cache
end

local function L(zh, en)
    if is_en() then return en end
    return has_cjk_font and zh or en
end

-- UI selection state for the 3 custom alias editors
local ui_stage_idx = 1
local ui_monster_idx = 1
local ui_monster_filter = ""
local ui_weapon_idx = 1

local function set_alias_value(tbl, key, val)
    local t = trim(val)
    if t == "" then
        tbl[key] = nil
    else
        tbl[key] = t
    end
end

re.on_draw_ui(function()
    local pushed = try_push_cjk_font()
    local header = L("Steam 状态显示 (MHWilds Steam Presence)", "MHWilds Steam Presence")

    if imgui.tree_node(header) then
        local st = read_plugin_status()

        if not st then
            imgui.text_colored(
                L("插件未运行：请确认 MHWildsSteamPresence.dll 已放入 reframework/plugins/",
                  "Plugin not detected: ensure MHWildsSteamPresence.dll is in reframework/plugins/"),
                0xFF4444FF
            )
        elseif st.ready then
            imgui.text_colored(
                L("Steam IPC: 已连接 (AppID 2246340)", "Steam IPC: Connected (AppID 2246340)"),
                0xFF44FF88
            )
            if st.confirmed_title and st.confirmed_title ~= "" then
                imgui.text(L("Steam 已确认显示: ", "Steam Confirmed: ") .. tostring(st.confirmed_title))
            end
            if (st.repair_count or 0) > 0 then
                imgui.text(L("自动修复次数: ", "Auto-Repairs: ") .. tostring(st.repair_count))
            end
        else
            imgui.text_colored(
                L("Steam IPC: 未就绪 - ", "Steam IPC: Not ready - ") .. tostring(st.last_error or "initializing"),
                0xFF44AAFF
            )
        end

        imgui.separator()
        imgui.text(L("当前预览: ", "Preview: ") .. tostring(last_snapshot.truncated_title))
        local byte_color = (last_snapshot.byte_len >= STEAM_MAX_BYTES) and 0xFF44CCFF or 0xFFCCCCCC
        imgui.text_colored(
            string.format(L("UTF-8 字节数: %d / %d", "UTF-8 Bytes: %d / %d"), last_snapshot.byte_len, STEAM_MAX_BYTES),
            byte_color
        )

        imgui.separator()
        local changed = false
        local c, v

        c, v = imgui.checkbox(L("启用 Steam 自定义状态", "Enable Steam Custom Presence"), cfg.Enabled)
        if c then cfg.Enabled = v; changed = true end

        c, v = imgui.checkbox(L("任务中用目标怪物替换任务名 (狩猎xxx中)", "Replace quest title with target monster"), cfg.ReplaceQuestWithTarget)
        if c then cfg.ReplaceQuestWithTarget = v; changed = true end

        c, v = imgui.checkbox(L("自动附加任务类型前缀 (自由/调查/主线等)", "Auto-prefix quest type (Optional/Investigation/etc.)"), cfg.ShowQuestType)
        if c then cfg.ShowQuestType = v; changed = true end

        c, v = imgui.checkbox(L("野外遭遇大型怪物时显示讨伐目标", "Show target monster during open-world combat"), cfg.ShowFieldCombat)
        if c then cfg.ShowFieldCombat = v; changed = true end

        c, v = imgui.checkbox(L("非任务时显示位置 (大集会所/地图调查/大本营)", "Show location outside quests (Grand Hub/Locale/Camp)"), cfg.ShowLocation)
        if c then cfg.ShowLocation = v; changed = true end

        c, v = imgui.checkbox(L("显示特殊活动 (帐篷/钓鱼/滚木桶/干饭)", "Show activities (Tent/Fishing/Bowling/Dining)"), cfg.ShowActivity)
        if c then cfg.ShowActivity = v; changed = true end

        c, v = imgui.checkbox(L("在末尾自动追加当前武器", "Append equipped weapon"), cfg.ShowWeapon)
        if c then cfg.ShowWeapon = v; changed = true end

        c, v = imgui.checkbox(L("清空游戏默认 Rich Presence (默认关闭以保留集会在线状态)", "Clear default game Rich Presence (off by default to keep Steam lobby joinable)"), cfg.ClearRichPresence)
        if c then cfg.ClearRichPresence = v; changed = true end

        c, v = imgui.slider_int(L("刷新间隔 (ms)", "Poll Interval (ms)"), cfg.PollMs, 200, 5000)
        if c then cfg.PollMs = v; changed = true end

        imgui.text(L("界面与模板语言 (Language): ", "Display Language: ") .. (is_en() and "English (en)" or "中文 (zh)"))
        imgui.same_line()
        if imgui.button("English (EN)##LangEN") then
            cfg = default_config("en")
            stage_catalog_built = false
            weapon_catalog_built = false
            changed = true
        end
        imgui.same_line()
        if imgui.button(L("中文 (ZH)##LangZH", "Chinese (ZH)##LangZH")) then
            cfg = default_config("zh")
            stage_catalog_built = false
            weapon_catalog_built = false
            changed = true
        end

        -- ====================================================================
        -- 1. Custom Locations / Regions Editor
        -- ====================================================================
        if imgui.tree_node(L("区域名称自定义 (Custom Locations)", "Custom Locations")) then
            build_stage_catalog(false)

            if #stage_catalog > 0 then
                if ui_stage_idx < 1 or ui_stage_idx > #stage_catalog then ui_stage_idx = 1 end

                local stage_labels = {}
                for i, entry in ipairs(stage_catalog) do
                    local alias = non_empty(cfg.LocationAlias[entry.key])
                    if alias then
                        stage_labels[i] = "[*] " .. entry.base_label .. " -> " .. alias
                    else
                        stage_labels[i] = entry.base_label
                    end
                end

                c, v = imgui.combo(L("选择区域##StageSelect", "Select Region##StageSelect"), ui_stage_idx, stage_labels)
                if c then ui_stage_idx = v end

                if last_snapshot.location and non_empty(last_snapshot.location.location_key) then
                    imgui.same_line()
                    if imgui.button(L("定位当前区域##PickCurStage", "Current##PickCurStage")) then
                        local cur_key = last_snapshot.location.location_key
                        for i, entry in ipairs(stage_catalog) do
                            if entry.key == cur_key then
                                ui_stage_idx = i
                                break
                            end
                        end
                    end
                end

                local sel = stage_catalog[ui_stage_idx]
                if sel then
                    local cur_val = cfg.LocationAlias[sel.key] or ""
                    c, v = imgui.input_text(L("自定义显示名称 (留空用默认)##StageAlias", "Custom Display Name (blank=default)##StageAlias"), cur_val)
                    if c then
                        set_alias_value(cfg.LocationAlias, sel.key, v)
                        changed = true
                    end
                    imgui.same_line()
                    if imgui.button(L("恢复默认##ResetStage", "Reset##ResetStage")) then
                        cfg.LocationAlias[sel.key] = nil
                        changed = true
                    end
                    local preview_loc = non_empty(cfg.LocationAlias[sel.key])
                        or (is_en() and ("Exploring " .. sel.key) or ("在" .. sel.key .. "调查中"))
                    imgui.text(L("该区域效果预览: ", "Region Preview: ") .. preview_loc)
                end

                if imgui.tree_node(L("展开全部区域列表 (快速批量修改)##AllStages", "List All Regions (Batch Edit)##AllStages")) then
                    for i, entry in ipairs(stage_catalog) do
                        local cur_val = cfg.LocationAlias[entry.key] or ""
                        c, v = imgui.input_text(entry.base_label .. "##StageRow_" .. tostring(i), cur_val)
                        if c then
                            set_alias_value(cfg.LocationAlias, entry.key, v)
                            changed = true
                        end
                    end
                    imgui.tree_pop()
                end
            else
                imgui.text(L("尚未加载区域列表，请进入游戏后点击刷新。", "Stage list not loaded yet; enter the game and click Refresh."))
            end

            if imgui.button(L("重新扫描游戏全部区域##RefreshStages", "Rescan Regions##RefreshStages")) then
                cache_stage_names = {}
                build_stage_catalog(true)
            end
            imgui.tree_pop()
        end

        -- ====================================================================
        -- 2. Custom Monsters / Dragons Editor
        -- ====================================================================
        if imgui.tree_node(L("怪物/龙名称自定义 (Custom Monsters)", "Custom Monsters")) then
            build_monster_catalog(false)

            c, v = imgui.checkbox(L("任务中优先显示目标龙 (开启后生效最直观)##MonsterReplaceToggle", "Show target monster in quests (ReplaceQuestWithTarget)##MonsterReplaceToggle"), cfg.ReplaceQuestWithTarget)
            if c then cfg.ReplaceQuestWithTarget = v; changed = true end

            c, v = imgui.input_text(L("筛选怪物##MonsterFilter", "Filter Monster##MonsterFilter"), ui_monster_filter)
            if c then ui_monster_filter = v; ui_monster_idx = 1 end

            local filtered = {}
            local ftext = trim(ui_monster_filter):lower()
            for _, entry in ipairs(monster_catalog) do
                if ftext == "" or entry.key:lower():find(ftext, 1, true)
                    or (cfg.MonsterAlias[entry.key] and cfg.MonsterAlias[entry.key]:lower():find(ftext, 1, true)) then
                    filtered[#filtered + 1] = entry
                end
            end

            if #filtered > 0 then
                if ui_monster_idx < 1 or ui_monster_idx > #filtered then ui_monster_idx = 1 end

                local mon_labels = {}
                for i, entry in ipairs(filtered) do
                    local alias = non_empty(cfg.MonsterAlias[entry.key])
                    if alias then
                        mon_labels[i] = "[*] " .. entry.key .. " -> " .. alias
                    else
                        mon_labels[i] = entry.key
                    end
                end

                c, v = imgui.combo(L("选择怪物/龙##MonsterSelect", "Select Monster##MonsterSelect"), ui_monster_idx, mon_labels)
                if c then ui_monster_idx = v end

                local cur_raw_target = nil
                if last_snapshot.quest and last_snapshot.quest.raw_targets and last_snapshot.quest.raw_targets[1] then
                    cur_raw_target = last_snapshot.quest.raw_targets[1]
                elseif last_snapshot.field_raw_targets and last_snapshot.field_raw_targets[1] then
                    cur_raw_target = last_snapshot.field_raw_targets[1]
                end
                if cur_raw_target then
                    imgui.same_line()
                    if imgui.button(L("定位当前目标龙##PickCurMon", "Current Target##PickCurMon")) then
                        ui_monster_filter = ""
                        for i, entry in ipairs(monster_catalog) do
                            if entry.key == cur_raw_target then
                                ui_monster_idx = i
                                break
                            end
                        end
                    end
                end

                local sel = filtered[ui_monster_idx]
                if sel then
                    local cur_val = cfg.MonsterAlias[sel.key] or ""
                    c, v = imgui.input_text(L("自定义讨伐显示名称 (留空用原名)##MonAlias", "Custom Name (blank=default)##MonAlias"), cur_val)
                    if c then
                        set_alias_value(cfg.MonsterAlias, sel.key, v)
                        changed = true
                    end
                    imgui.same_line()
                    if imgui.button(L("恢复默认##ResetMon", "Reset##ResetMon")) then
                        cfg.MonsterAlias[sel.key] = nil
                        changed = true
                    end
                    local disp_name = non_empty(cfg.MonsterAlias[sel.key]) or sel.key
                    local hunt_prev = is_en() and ("Hunting " .. disp_name) or ("狩猎" .. disp_name .. "中")
                    imgui.text(L("讨伐显示预览: ", "Hunt Preview: ") .. hunt_prev)
                end
            else
                imgui.text(L("未找到匹配的怪物，可清空筛选框或点击下方重新扫描。", "No matching monsters found. Clear filter or Rescan."))
            end

            local custom_mon_keys = sorted_keys(cfg.MonsterAlias)
            if #custom_mon_keys > 0 and imgui.tree_node(string.format(L("已自定义的怪物 (%d)##CustomMonList", "Customized Monsters (%d)##CustomMonList"), #custom_mon_keys)) then
                for _, mk in ipairs(custom_mon_keys) do
                    imgui.text(mk .. " -> " .. tostring(cfg.MonsterAlias[mk]))
                end
                imgui.tree_pop()
            end

            if imgui.button(L("重新扫描全部大型怪物##RefreshMon", "Rescan Monsters##RefreshMon")) then
                cache_enemy_names = {}
                build_monster_catalog(true)
            end
            imgui.tree_pop()
        end

        -- ====================================================================
        -- 3. Custom Weapons Editor
        -- ====================================================================
        if imgui.tree_node(L("武器名称自定义 (Custom Weapons)", "Custom Weapons")) then
            build_weapon_catalog(false)

            if #weapon_catalog > 0 then
                if ui_weapon_idx < 1 or ui_weapon_idx > #weapon_catalog then ui_weapon_idx = 1 end

                local wp_labels = {}
                for i, entry in ipairs(weapon_catalog) do
                    local alias = non_empty(cfg.WeaponAlias[entry.key])
                    if alias and alias ~= entry.key then
                        wp_labels[i] = "[*] " .. entry.key .. " -> " .. alias
                    else
                        wp_labels[i] = entry.key
                    end
                end

                c, v = imgui.combo(L("选择武器##WeaponSelect", "Select Weapon##WeaponSelect"), ui_weapon_idx, wp_labels)
                if c then ui_weapon_idx = v end

                if last_snapshot.weapon_type >= 0 then
                    imgui.same_line()
                    if imgui.button(L("定位当前武器##PickCurWp", "Equipped##PickCurWp")) then
                        for i, entry in ipairs(weapon_catalog) do
                            if entry.wp_type == last_snapshot.weapon_type then
                                ui_weapon_idx = i
                                break
                            end
                        end
                    end
                end

                local sel = weapon_catalog[ui_weapon_idx]
                if sel then
                    local cur_val = cfg.WeaponAlias[sel.key] or ""
                    c, v = imgui.input_text(L("自定义武器显示名称 (留空用原名)##WpAlias", "Custom Weapon Name (blank=default)##WpAlias"), cur_val)
                    if c then
                        set_alias_value(cfg.WeaponAlias, sel.key, v)
                        changed = true
                    end
                    imgui.same_line()
                    if imgui.button(L("恢复默认##ResetWp", "Reset##ResetWp")) then
                        cfg.WeaponAlias[sel.key] = nil
                        changed = true
                    end
                end

                if imgui.tree_node(L("展开全部 14 种武器列表##AllWeapons", "List All 14 Weapons##AllWeapons")) then
                    for i, entry in ipairs(weapon_catalog) do
                        local cur_val = cfg.WeaponAlias[entry.key] or ""
                        c, v = imgui.input_text(entry.key .. "##WpRow_" .. tostring(i), cur_val)
                        if c then
                            set_alias_value(cfg.WeaponAlias, entry.key, v)
                            changed = true
                        end
                    end
                    imgui.tree_pop()
                end
            end
            imgui.tree_pop()
        end

        -- ====================================================================
        -- 4. Custom Quest Types Editor (leave blank to hide prefix for a type)
        -- ====================================================================
        if imgui.tree_node(L("任务类型名称自定义 (Custom Quest Types)", "Custom Quest Types")) then
            imgui.text_colored(
                L("提示：留空表示不显示该任务类型前缀（如活动任务默认留空，直接显示任务名）。",
                  "Tip: Leave blank to hide prefix for a quest type (Event Quest is blank by default)."),
                0xFFCCCCCC
            )
            local qt_keys = is_en()
                and { "Main Quest", "Optional Quest", "Investigation", "Field Survey", "Event Quest", "Arena Quest", "Challenge Quest", "Side Mission", "Quest" }
                or { "主线任务", "自由任务", "调查任务", "实地调查", "活动任务", "斗技大会", "挑战任务", "支线任务", "任务" }
            for i, qk in ipairs(qt_keys) do
                local cur_val = cfg.QuestTypeAlias[qk] or ""
                local label_suffix = (cur_val == "") and L(" (已隐藏前缀)", " (Hidden)") or ""
                c, v = imgui.input_text(qk .. label_suffix .. "##QtRow_" .. tostring(i), cur_val)
                if c then
                    cfg.QuestTypeAlias[qk] = trim(v)
                    changed = true
                end
            end
            imgui.tree_pop()
        end

        -- ====================================================================
        -- 5. Format Templates
        -- ====================================================================
        if imgui.tree_node(L("格式模板设置 (Format Templates)", "Format Templates")) then
            c, v = imgui.input_text(L("任务中格式", "InQuestFormat"), cfg.InQuestFormat)
            if c then cfg.InQuestFormat = v; changed = true end

            c, v = imgui.input_text(L("野外交战格式", "FieldCombatFormat"), cfg.FieldCombatFormat)
            if c then cfg.FieldCombatFormat = v; changed = true end

            c, v = imgui.input_text(L("位置格式", "LocationFormat"), cfg.LocationFormat)
            if c then cfg.LocationFormat = v; changed = true end

            c, v = imgui.input_text(L("空闲/标题文字", "IdleText"), cfg.IdleText)
            if c then cfg.IdleText = v; changed = true end

            if imgui.button(L("应用紧凑英文预设", "Compact EN Preset")) then
                cfg.Language = "en"
                cfg.InQuestFormat = "MHWilds - {quest} ({players}/{maxPlayers})"
                cfg.FieldCombatFormat = "MHWilds - Hunting {targets} ({players}/{maxPlayers})"
                cfg.LocationFormat = "MHWilds - {location}"
                changed = true
            end
            imgui.same_line()
            if imgui.button(L("应用完整英文前缀预设", "Full EN Prefix Preset")) then
                cfg.Language = "en"
                cfg.InQuestFormat = "Monster Hunter Wilds - {quest} ({players}/{maxPlayers})"
                cfg.FieldCombatFormat = "Monster Hunter Wilds - Hunting {targets} ({players}/{maxPlayers})"
                cfg.LocationFormat = "Monster Hunter Wilds - {location}"
                changed = true
            end
            imgui.same_line()
            if imgui.button(L("应用紧凑中文预设", "Compact ZH Preset")) then
                cfg.Language = "zh"
                cfg.InQuestFormat = "MH荒野 - {quest}({players}/{maxPlayers})"
                cfg.FieldCombatFormat = "MH荒野 - 野外讨伐{targets}中({players}/{maxPlayers})"
                cfg.LocationFormat = "MH荒野 - {location}"
                changed = true
            end
            imgui.tree_pop()
        end

        if imgui.button(L("重新加载 INI", "Reload INI")) then
            load_ini_if_changed(true)
            last_sent_key = nil
            push_desired_to_plugin(true)
        end
        imgui.same_line()
        if imgui.button(L("保存到 INI", "Save to INI")) then
            save_config_to_ini()
        end

        if changed then
            save_config_to_ini()
            local snap = try(build_presence_snapshot)
            if snap then last_snapshot = snap end
            push_desired_to_plugin(true)
        end

        if imgui.tree_node(L("实时调试信息 (Debug Inspector)", "Debug Inspector")) then
            imgui.text("Mode: " .. tostring(last_snapshot.mode))
            imgui.text("Weapon: " .. tostring(last_snapshot.weapon) .. " (raw=" .. tostring(last_snapshot.weapon_raw) .. ", type=" .. tostring(last_snapshot.weapon_type) .. ") / Sub: " .. tostring(last_snapshot.sub_weapon))
            imgui.text("HR: " .. tostring(last_snapshot.hr) .. " | Party: " .. tostring(last_snapshot.players) .. "/" .. tostring(last_snapshot.max_players) .. " | Lobby: " .. tostring(last_snapshot.lobby_players))
            if last_snapshot.location then
                local loc = last_snapshot.location
                imgui.text(string.format("Stage: id=%s enum=%s name=%s area=%s camp=%s training=%s",
                    tostring(loc.stage_id), tostring(loc.stage_enum), tostring(loc.stage_name),
                    tostring(loc.area_enum), tostring(loc.in_camp), tostring(loc.in_training)))
                imgui.text("Location Key: " .. tostring(loc.location_key) .. " -> " .. tostring(loc.location_text))
            end
            if last_snapshot.quest then
                local q = last_snapshot.quest
                imgui.text(string.format("Quest: type=%s (%s) arena=%s playing=%s",
                    tostring(q.quest_type), tostring(q.mission_type_enum), tostring(q.is_arena), tostring(q.is_playing)))
                imgui.text("Quest Title: " .. tostring(q.raw_title) .. " (src=" .. tostring(q.title_source) .. ")")
                imgui.text("Targets: " .. table.concat(q.targets, ", "))
            elseif #last_snapshot.field_targets > 0 then
                imgui.text("Field Combat Targets: " .. table.concat(last_snapshot.field_targets, ", "))
            end
            imgui.text(string.format("Catalogs: Stages=%d, Monsters=%d, Weapons=%d", #stage_catalog, #monster_catalog, #weapon_catalog))
            if st and st.lobby_steam_id and tostring(st.lobby_steam_id) ~= "0" then
                imgui.text("Steam Lobby ID (preserved): " .. tostring(st.lobby_steam_id))
            end
            imgui.text("INI Path: " .. tostring(active_ini_path))
            imgui.tree_pop()
        end

        imgui.tree_pop()
    end

    if pushed then
        imgui.pop_font()
    end
end)
