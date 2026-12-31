--[[
Family definitions for AMAN Training Regimes
Defines mob families and their member names for tracking "Members of the [X] Family" targets
]]

local family = {};

-- Complete family member lists (generated from ffxi-trainmon's monster_db, MIT) used first;
-- the includes/excludes below remain as a fallback for names the list does not know.
local ok_members, member_list = pcall(require, 'data.family_members');
if not ok_members then member_list = {}; end

-- Family definitions with inclusion and exclusion patterns
-- All matching is case-insensitive and uses substring matching
local families = {
    ["Pugil"] = {
        includes = { "Pugil" },
        excludes = {}
    },
    ["Goblin"] = {
        includes = { "Goblin" },
        excludes = { "Goblin's", "Goblin Gruel" }
    },
    ["Evil Weapon"] = {
        includes = { "Boggart", "Weapon", "Poltergeist" },
        excludes = {}
    },
    ["Yagudo"] = {
        includes = { "Yagudo" },
        excludes = { "Yagudo's" }
    },
    ["Doll"] = {
        includes = { "Doll", "Groundskeeper" },
        excludes = {}
    },
    ["Skeleton"] = {
        includes = { 
            "Skeleton", "Fallen", "Accursed", "Ghast", "Ghoul", 
            "Wendigo", "Wight", "Hellbound", "Lich", "Lost Soul", 
            "Mummy", "Tomb Mage", "Tomb Warrior", "Doom"
        },
        excludes = {}
    },
    ["Shadow"] = {
        includes = { "Shadow", "Specter", "Ka", "Spriggan", "Dark Stalker" },
        excludes = {}
    },
    ["Elemental"] = {
        includes = { "Elemental", "Baelfyr", "Byrgen", "Gefyrst", "Ungeweder" },
        excludes = {}
    },
    ["Golem"] = {
        includes = { "Golem", "Aura" },
        excludes = {}
    },
    ["Gigas"] = {
        includes = { "Gigas", "Giant", "Jotunn" },
        excludes = { "Gigas's" }
    },
    ["Sahagin"] = {
        includes = { "Sahagin" },
        excludes = { "Sahagin Parasite" }
    },
    ["Bat"] = {
        includes = { "Bat", "Bats", "Stirge", "Gaylas" },
        excludes = { "Gigas's", "Goblin's", "Bat Eye" }
    },
    ["Bats"] = {
        includes = { "Bat", "Bats", "Stirge", "Gaylas" },
        excludes = { "Gigas's", "Goblin's", "Bat Eye" }
    },
    ["Antica"] = {
        includes = { "Antica" },
        excludes = {}
    },
    ["Worm"] = {
        includes = { "Worm", "Sand Digger", "Sand Eater" },
        excludes = {}
    },
    ["Sabotender"] = {
        includes = { "Sabotender" },
        excludes = {}
    },
    ["Tonberry"] = {
        includes = { "Tonberry" },
        excludes = { "Tonberry's" }
    },
    ["Bee"] = {
        includes = { "Bee", "Hornet", "Wasp", "Jacket", "Pephredo", "Vespo", "Soul Stinger" },
        excludes = { "Goblin's", "Beetle", "Beetles" }
    },
    ["Crab"] = {
        includes = { "Crab", "Snipper", "Cutter", "Ironshell", "Claw" },
        excludes = {}
    },
    ["Mandragora"] = {
        includes = { "Mandragora", "Pygmaioi", "Lycopodium", "Sylvestre", "Alraune", "Mourioche", "Korrigan", "Puck" },
        excludes = {}
    },
    -- XIFO (Fields/Grounds of Valor standard pages) additions
    ["Orc"] = {
        includes = { "Orc", "Orcish" },
        excludes = { "Orc's" }
    },
    ["Quadav"] = {
        includes = { "Quadav" },
        excludes = {}
    },
    ["Funguar"] = {
        includes = { "Funguar", "Death Cap", "Noble Mold", "Tumbling Truffle" },
        excludes = {}
    },
    ["Demon"] = {
        includes = { "Demon" },
        excludes = { "Demonic Pugil" }
    },
    ["Beetle"] = {
        includes = { "Beetle", "Scarab" },
        excludes = {}
    },
    ["Lizard"] = {
        includes = { "Lizard" },
        excludes = {}
    },
    ["Raptor"] = {
        includes = { "Raptor", "Dracos", "Deinonychus" },
        excludes = {}
    },
    ["Spider"] = {
        includes = { "Spider" },
        excludes = {}
    },
    ["Leech"] = {
        includes = { "Leech" },
        excludes = {}
    },
    ["Slime"] = {
        includes = { "Slime", "Pudding" },
        excludes = {}
    },
    ["Sapling"] = {
        includes = { "Sapling", "Treant" },
        excludes = {}
    },
    ["Crawler"] = {
        includes = { "Crawler" },
        excludes = {}
    },
    ["Dhalmel"] = {
        includes = { "Dhalmel" },
        excludes = {}
    },
    ["Tiger"] = {
        includes = { "Tiger" },
        excludes = {}
    },
    ["Coeurl"] = {
        includes = { "Coeurl" },
        excludes = {}
    },
    ["Opo-opo"] = {
        includes = { "Opo-opo", "Opo" },
        excludes = {}
    },
    ["Scorpion"] = {
        includes = { "Scorpion" },
        excludes = {}
    },
    ["Manticore"] = {
        includes = { "Manticore" },
        excludes = {}
    },
    ["Hound"] = {
        includes = { "Hound", "Garm" },
        excludes = {}
    },
    ["Ahriman"] = {
        includes = { "Ahriman", "Bat Eye" },
        excludes = {}
    },
    ["Hecteye"] = {
        includes = { "Hecteye", "Mindgazer" },
        excludes = {}
    },
    ["Bomb"] = {
        includes = { "Bomb" },
        excludes = {}
    },
    ["Sea Monk"] = {
        includes = { "Sea Monk", "Manta", "Powler", "Onzozo" },
        excludes = {}
    },
    ["Bird"] = {
        includes = { "Bird", "Vulture", "Hawk", "Crow", "Raven" },
        excludes = {}
    },
    ["Roc"] = {
        includes = { "Roc", "Peryton" },
        excludes = {}
    },
};

-- Check if an enemy name belongs to a specific family
-- @param enemy_name: The name of the defeated enemy
-- @param family_type: The family type (e.g., "Goblin", "Pugil")
-- @return: true if the enemy belongs to the family, false otherwise
function family.is_family_member(enemy_name, family_type)
    if enemy_name == nil or family_type == nil then
        return false;
    end
    local members = member_list[tostring(family_type):lower()];
    if members ~= nil and members[tostring(enemy_name):lower()] then
        return true;
    end
    -- Try case-insensitive family lookup
    local family_def = nil;
    local actual_key = nil;
    
    for key, def in pairs(families) do
        if key:lower() == family_type:lower() then
            family_def = def;
            actual_key = key;
            break;
        end
    end
    
    if not family_def then
        return false;
    end
    
    local enemy_lower = enemy_name:lower();
    
    -- Check if enemy name contains any inclusion pattern (substring match)
    local has_inclusion = false;
    for _, include_pattern in ipairs(family_def.includes) do
        local pattern_lower = include_pattern:lower();
        local found = enemy_lower:find(pattern_lower, 1, true);
        if found then
            has_inclusion = true;
            break;
        end
    end
    
    -- If no inclusion match, return false immediately
    if not has_inclusion then
        return false;
    end
    
    -- Check exclusions (substring match)
    for _, exclude_pattern in ipairs(family_def.excludes) do
        local pattern_lower = exclude_pattern:lower();
        local found = enemy_lower:find(pattern_lower, 1, true);
        if found then
            return false;
        end
    end
    
    -- Passed inclusion and exclusion checks
    return true;
end

-- Extract family type from "Members of the [X] Family" pattern
-- @param enemy_name: The full enemy name string
-- @return: family type string if pattern matches, nil otherwise
function family.extract_family_type(enemy_name)
    -- Try case-insensitive matching, allowing optional "the " and singular/plural "member"
    local family_type = enemy_name:match("^[Mm]embers? of the (.+) [Ff]amily$");
    if family_type then
        return family_type;
    end
    -- Try without "the"
    family_type = enemy_name:match("^[Mm]embers? of (.+) [Ff]amily$");
    return family_type;
end

-- Check if an enemy name is a family pattern
-- @param enemy_name: The enemy name to check
-- @return: true if it matches "Members of the X Family" pattern
function family.is_family_pattern(enemy_name)
    return family.extract_family_type(enemy_name) ~= nil;
end

return family;
