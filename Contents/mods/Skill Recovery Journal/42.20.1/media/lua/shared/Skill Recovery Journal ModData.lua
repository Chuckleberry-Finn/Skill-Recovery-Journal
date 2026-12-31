local SRJ_ModDataHandler = {}


function SRJ_ModDataHandler.initStartingXP(id, player)
	local pMD = SRJ_ModDataHandler.getPlayerModData(player)

	-- Migrate
	if (not pMD.SRJSkillsInit) and type(pMD.SRJTraitSkillsInit) == "table" then
		pMD.SRJSkillsInit = copyTable(pMD.SRJTraitSkillsInit)
		if getDebug() then print("SRJ: migrated SRJTraitSkillsInit -> SRJSkillsInit") end
	elseif pMD.SRJTraitSkillsInit ~= nil and type(pMD.SRJTraitSkillsInit) ~= "table" then
		print("SRJ WARNING: SRJTraitSkillsInit was not a table (" .. type(pMD.SRJTraitSkillsInit) .. "), discarding malformed legacy data")
	end

	---defunct
	pMD.SRJTraitSkillsInit = nil
	pMD.SRJStartingXP = nil
	pMD.SRJPassiveLevelsCaptured = nil
	pMD.readXPDisplay = nil

	if pMD.SRJSkillsInit then return end

	local hoursSurvived = player.getHoursSurvived and player:getHoursSurvived() or 0
	if hoursSurvived >= 1 then
		if getDebug() then print("SRJ: skipped starting-level snapshot for existing character (hours survived: " .. tostring(hoursSurvived) .. ")") end
		return
	end

	pMD.SRJSkillsInit = {}
	for i = 1, Perks.getMaxIndex() - 1 do
		local perk = Perks.fromIndex(i)
		if perk and perk:getParent():getId() ~= "None" then
			local level = player:getPerkLevel(perk)
			if level and level > 0 then
				pMD.SRJSkillsInit[perk:getId()] = level
			end
		end
	end
	if getDebug() then print("SRJ: captured starting levels for new character") end
end


function SRJ_ModDataHandler.getFreeLevelsFromTraitsAndProfession(player)
	local pMD = SRJ_ModDataHandler.getPlayerModData(player)
	if not pMD.SRJSkillsInit then
		pMD.SRJSkillsInit = { Fitness = 5, Strength = 5 }

		-- xp granted by profession
		local playerDesc = player:getDescriptor()
		local playerProfessionID = playerDesc:getCharacterProfession()
		local profDef = playerProfessionID and CharacterProfessionDefinition.getCharacterProfessionDefinition(playerProfessionID)
		local profXpBoost = profDef and transformIntoKahluaTable(profDef:getXpBoosts())
		if profXpBoost then
			for perk,level in pairs(profXpBoost) do
				local perky = tostring(perk)
				local levely = tonumber(tostring(level)) or 0
				pMD.SRJSkillsInit[perky] = (pMD.SRJSkillsInit[perky] or 0) + levely
			end
		end

		-- xp granted by trait
		local knownTraits = player:getCharacterTraits():getKnownTraits()
		for i=0, knownTraits:size()-1 do
			local traitDef = CharacterTraitDefinition.getCharacterTraitDefinition(knownTraits:get(i))
			local traitXpBoost = traitDef and transformIntoKahluaTable(traitDef:getXpBoosts())
			if traitXpBoost then
				for perk,level in pairs(traitXpBoost) do
					local perky = tostring(perk)
					local levely = tonumber(tostring(level)) or 0
					pMD.SRJSkillsInit[perky] = (pMD.SRJSkillsInit[perky] or 0) + levely
				end
			end
		end

		for perkID,level in pairs(pMD.SRJSkillsInit) do
			pMD.SRJSkillsInit[perkID] = math.max(0, math.min(10, level))
		end


		for i=1, Perks.getMaxIndex()-1 do
			---@type PerkFactory.Perks
			local perks = Perks.fromIndex(i)
			if perks then
				---@type PerkFactory.Perk
				local perk = PerkFactory.getPerk(perks)
				if perk and perk:isPassiv() and tostring(perk:getParent():getType())~="None" then
					local perkID = perk:getId()
					if not pMD.SRJSkillsInit[perkID] then
						local currentLevel = player:getPerkLevel(perk)
						if currentLevel > 0 then
							pMD.SRJSkillsInit[perkID] = currentLevel
						end
					end
				end
			end
		end

		if getDebug() then for k,v in pairs(pMD.SRJSkillsInit) do print(" -- STARTING-LEVEL: "..k.." = "..v) end end
	end

	return pMD.SRJSkillsInit
end


-- deducted xp from radio and tv
function SRJ_ModDataHandler.checkIfDeductedXP(player, perksType, XP)

	SRJ_ModDataHandler.getFreeLevelsFromTraitsAndProfession(player)

	local fromRadio = false
	local currentCoroutine = getCurrentCoroutine()
	for i = getCallframeTop(currentCoroutine) - 1, 0, -1 do
		local callFrame = getCoroutineCallframeStack(currentCoroutine, i)
		local fileName = callFrame and getFilenameOfCallframe(callFrame)
		if fileName and fileName:match("ISRadioInteractions%.lua$") then
			fromRadio = true
			break
		end
	end

	local perkID = perksType:getId()

	if fromRadio then
		local deductibleXP = SRJ_ModDataHandler.getDeductedXP(player)
		deductibleXP[perkID] = (deductibleXP[perkID] or 0) + XP
		if isServer() then sendServerCommand(player, "SkillRecoveryJournal", "deductedXP", {data = deductibleXP}) end
	end
end


function SRJ_ModDataHandler.getDeductedXP(player)
	local pMD = SRJ_ModDataHandler.getPlayerModData(player)
	if type(pMD.deductedXP) ~= "table" then
		if pMD.deductedXP ~= nil then
			print("SRJ WARNING: deductedXP was not a table (" .. type(pMD.deductedXP) .. "), discarding malformed legacy data")
		end
		pMD.deductedXP = {}
	end
	return pMD.deductedXP
end


function SRJ_ModDataHandler.getFlatXP(player)
	local pMD = SRJ_ModDataHandler.getPlayerModData(player)
	if type(pMD.flatXP) ~= "table" then
		if pMD.flatXP ~= nil then
			print("SRJ WARNING: flatXP was not a table (" .. type(pMD.flatXP) .. "), discarding malformed legacy data")
		end
		pMD.flatXP = {}
	end
	return pMD.flatXP
end


local SRJ_ADDING_FLAT_XP = false

function SRJ_ModDataHandler.setSRJAddingFlatXP(state)
	SRJ_ADDING_FLAT_XP = state
end

function SRJ_ModDataHandler.initFlatXPHook()
	local original = addXpNoMultiplier
	addXpNoMultiplier = function(character, perk, xp)
		if SRJ_ADDING_FLAT_XP or not instanceof(character, "IsoGameCharacter") then
			original(character, perk, xp)
			return
		end

		local xpBefore = character:getXp():getXP(perk)
		original(character, perk, xp)
		local gained = character:getXp():getXP(perk) - xpBefore

		if gained > 0 then
			local perkID = perk:getId()
			local flatXP = SRJ_ModDataHandler.getFlatXP(character)
			flatXP[perkID] = (flatXP[perkID] or 0) + gained
			if isServer() then sendServerCommand(character, "SkillRecoveryJournal", "flatXP", {data = flatXP}) end
		end
	end
end


function SRJ_ModDataHandler.getPassiveLevels(player)
	return SRJ_ModDataHandler.getFreeLevelsFromTraitsAndProfession(player)
end


local function jsonEscapeString(s)
	return (s:gsub("[^\1-\127]", function(c) return string.format("\\u%04x", string.byte(c)) end))
end


local function jsonEncode(val, depth)
	depth = depth or 0
	local t = type(val)
	if val == nil then return "null"
	elseif t == "boolean" then return val and "true" or "false"
	elseif t == "number" then
		if val ~= val or val == math.huge or val == -math.huge then return "0" end
		if val == math.floor(val) then return string.format("%.0f", val)
		else return tostring(val) end
	elseif t == "string" then
		local escaped = val:gsub('\\','\\\\'):gsub('"','\\"'):gsub('\n','\\n'):gsub('\r','\\r'):gsub('\t','\\t')
		return '"'..jsonEscapeString(escaped)..'"'
	elseif t == "table" then
		local n = 0
		for _ in pairs(val) do n = n+1 end
		if n == 0 then return "{}" end
		local indent = string.rep("  ", depth+1)
		local closing = string.rep("  ", depth)
		if n == #val then
			local parts = {}
			for i=1,n do parts[i] = indent..jsonEncode(val[i], depth+1) end
			return "[\n"..table.concat(parts, ",\n").."\n"..closing.."]"
		else
			local parts = {}
			for k,v in pairs(val) do
				table.insert(parts, indent..jsonEncode(tostring(k)).." : "..jsonEncode(v, depth+1))
			end
			return "{\n"..table.concat(parts, ",\n").."\n"..closing.."}"
		end
	end
	return "null"
end


local jp = {}

function jp.skip(p)
	while p.pos <= p.len do
		local b = p.str:byte(p.pos)
		if b==32 or b==9 or b==10 or b==13 then p.pos=p.pos+1 else break end
	end
end

function jp.parseString(p)
	p.pos = p.pos+1
	local parts = {}
	while p.pos <= p.len do
		local c = p.str:sub(p.pos,p.pos)
		if c == '"' then p.pos=p.pos+1 return table.concat(parts)
		elseif c == '\\' then
			p.pos = p.pos+1
			local e = p.str:sub(p.pos,p.pos)
			if     e=='"'  then parts[#parts+1]='"'
			elseif e=='\\'then parts[#parts+1]='\\'
			elseif e=='/'  then parts[#parts+1]='/'
			elseif e=='n'  then parts[#parts+1]='\n'
			elseif e=='r'  then parts[#parts+1]='\r'
			elseif e=='t'  then parts[#parts+1]='\t'
			elseif e=='u'  then
				local cp = tonumber(p.str:sub(p.pos+1, p.pos+4), 16)
				if cp then
					parts[#parts+1] = string.char(cp)
					p.pos = p.pos + 4
				else
					parts[#parts+1] = 'u'
				end
			else                parts[#parts+1]=e end
			p.pos = p.pos+1
		else parts[#parts+1]=c p.pos=p.pos+1 end
	end
	p.err = "unterminated string"
	return nil
end

function jp.parseObject(p)
	p.pos = p.pos+1
	local t = {}
	jp.skip(p)
	if p.str:sub(p.pos,p.pos)=='}' then p.pos=p.pos+1 return t end
	while p.pos <= p.len do
		jp.skip(p)
		local key = jp.parseString(p)
		if p.err then return nil end
		jp.skip(p)
		p.pos = p.pos+1
		jp.skip(p)
		t[key] = jp.parseValue(p)
		if p.err then return nil end
		jp.skip(p)
		local c = p.str:sub(p.pos,p.pos)
		p.pos = p.pos+1
		if c=='}' then return t elseif c~=',' then p.err = "expected ',' or '}'" return nil end
	end
	p.err = "unterminated object"
	return nil
end

function jp.parseArray(p)
	p.pos = p.pos+1
	local t = {}
	jp.skip(p)
	if p.str:sub(p.pos,p.pos)==']' then p.pos=p.pos+1 return t end
	while p.pos <= p.len do
		jp.skip(p)
		t[#t+1] = jp.parseValue(p)
		if p.err then return nil end
		jp.skip(p)
		local c = p.str:sub(p.pos,p.pos)
		p.pos = p.pos+1
		if c==']' then return t elseif c~=',' then p.err = "expected ',' or ']'" return nil end
	end
	p.err = "unterminated array"
	return nil
end

function jp.parseValue(p)
	jp.skip(p)
	local c = p.str:sub(p.pos,p.pos)
	if c=='"' then return jp.parseString(p)
	elseif c=='{' then return jp.parseObject(p)
	elseif c=='[' then return jp.parseArray(p)
	elseif p.str:sub(p.pos,p.pos+3)=="null"  then p.pos=p.pos+4 return nil
	elseif p.str:sub(p.pos,p.pos+3)=="true"  then p.pos=p.pos+4 return true
	elseif p.str:sub(p.pos,p.pos+4)=="false" then p.pos=p.pos+5 return false
	else
		local numStr = p.str:match("^-?%d+%.?%d*[eE]?[+%-]?%d*", p.pos)
		if numStr then p.pos=p.pos+#numStr return tonumber(numStr) end
		p.err = "unexpected character '"..c.."' at pos "..p.pos
		return nil
	end
end

local function jsonDecode(str)
	if not str or str == "" then return nil end
	local p = {str=str, pos=1, len=#str}
	local result = jp.parseValue(p)
	if p.err then return nil, p.err end
	return result
end


SRJ_ModDataHandler.jsonEncode = jsonEncode
SRJ_ModDataHandler.jsonDecode = jsonDecode


function SRJ_ModDataHandler.getPlayerModData(player)
    local pMd = player:getModData()
    pMd["SRJ"] = pMd["SRJ"] or {}
    return pMd["SRJ"]
end


function SRJ_ModDataHandler.setPlayerModData(player, newModData)
    local pMd = player:getModData()
    pMd["SRJ"] = newModData
end


function SRJ_ModDataHandler.getDisplayData(item)
    local iMd = item:getModData()
    local srj = iMd["SRJ"]
    local display = (srj and srj.display) or {}
    display.gainedXP = display.gainedXP or {}
    display.flatGainedXP = display.flatGainedXP or {}
    display.learnedRecipeCount = display.learnedRecipeCount or 0
    display.kills = display.kills or {}
    display.pModData = display.pModData or {}
    display.usedXP = display.usedXP or {}
    display.usedXP.flat = display.usedXP.flat or {}
    return display
end


function SRJ_ModDataHandler.getReadXP(player)
    local pMD = SRJ_ModDataHandler.getPlayerModData(player)
    pMD.readXP = pMD.readXP or {}
    pMD.readXP.flat = pMD.readXP.flat or {}
    pMD.readXP.kills = pMD.readXP.kills or {}
    pMD.readXP.recovered = pMD.readXP.recovered or {}
    pMD.readXP.recoveredFlat = pMD.readXP.recoveredFlat or {}
    pMD.readXP.modDataAdded = pMD.readXP.modDataAdded or {}
    return pMD.readXP
end


SRJ_ModDataHandler.customKeys = {}
SRJ_ModDataHandler.customRules = {}
function SRJ_ModDataHandler.parseSandBoxOption()
    local option = SandboxVars.SkillRecoveryJournal.ModDataTrack
    for entry in string.gmatch(option, "([^|]+)") do
        local key, rule = entry:match("^%s*([^:]-)%s*:%s*(%a+)%s*$")
        key = key or entry:match("^%s*(.-)%s*$")
        if key ~= "" then
            table.insert(SRJ_ModDataHandler.customKeys, key)
            rule = rule and string.lower(rule)
            SRJ_ModDataHandler.customRules[key] = ((rule == "add" or rule == "merge") and rule) or "replace"
        end
    end
end


local function copyValue(value)
    if type(value) == "table" then return copyTable(value) end
    return value
end


local function mergeValue(current, incoming, add)
    if type(incoming) == "table" then
        if type(current) ~= "table" then return copyTable(incoming) end
        for k,v in pairs(incoming) do
            current[k] = mergeValue(current[k], v, add)
        end
        return current
    end
    if add and type(incoming) == "number" and type(current) == "number" then
        return current + incoming
    end
    return incoming
end


function SRJ_ModDataHandler.returnCapturedKeys(journalData)
    local sandbox = SandboxVars.SkillRecoveryJournal.ModDataTrack
    if (not sandbox) or (sandbox == "") then return end

    if #SRJ_ModDataHandler.customKeys <= 0 then SRJ_ModDataHandler.parseSandBoxOption() end

    local data = {}
    for _,key in pairs(SRJ_ModDataHandler.customKeys) do
        local valueFromKey = journalData and journalData.pModData and journalData.pModData[key]
        if valueFromKey ~= nil then
            table.insert(data, key)
        end
    end

    return data
end


function SRJ_ModDataHandler.hasModDataToTransfer(player, journalRecord, doReading)
	local sandbox = SandboxVars.SkillRecoveryJournal.ModDataTrack
	if (not sandbox) or (sandbox == "") then return false end
	if #SRJ_ModDataHandler.customKeys <= 0 then SRJ_ModDataHandler.parseSandBoxOption() end
	local playerData = player:getModData()
	for _, key in pairs(SRJ_ModDataHandler.customKeys) do
		if doReading then
			if journalRecord and journalRecord.pModData and journalRecord.pModData[key] then
				return true
			end
		else
			if playerData and playerData[key] then
				return true
			end
		end
	end
	return false
end


function SRJ_ModDataHandler.copyDataToPlayer(player, journalRecord, ledgerID)
    local sandbox = SandboxVars.SkillRecoveryJournal.ModDataTrack
    if (not sandbox) or (sandbox == "") then return end

    if #SRJ_ModDataHandler.customKeys <= 0 then SRJ_ModDataHandler.parseSandBoxOption() end

    local data = {}

    local playerData = player:getModData()
    local modDataAdded = SRJ_ModDataHandler.getReadXP(player).modDataAdded
    local alreadyAdded = ledgerID and modDataAdded[ledgerID]

    for _,key in pairs(SRJ_ModDataHandler.customKeys) do
        local valueFromKey = journalRecord and journalRecord.pModData and journalRecord.pModData[key]
        if valueFromKey ~= nil then
            local rule = SRJ_ModDataHandler.customRules[key]
            if rule == "add" then
                if not alreadyAdded then
                    playerData[key] = mergeValue(playerData[key], valueFromKey, true)
                    table.insert(data, key)
                end
            elseif rule == "merge" then
                playerData[key] = mergeValue(playerData[key], valueFromKey, false)
                table.insert(data, key)
            else
                playerData[key] = copyValue(valueFromKey)
                table.insert(data, key)
            end
        end
    end

    if ledgerID then modDataAdded[ledgerID] = true end

    return data
end


function SRJ_ModDataHandler.copyDataToJournal(player, journalRecord, ledgerID)
    local sandbox = SandboxVars.SkillRecoveryJournal.ModDataTrack
    if (not sandbox) or (sandbox == "") then return end

    if #SRJ_ModDataHandler.customKeys <= 0 then SRJ_ModDataHandler.parseSandBoxOption() end

    local data = {}

    local playerData = player:getModData()
    local modDataAdded = SRJ_ModDataHandler.getReadXP(player).modDataAdded
    local alreadyAdded = ledgerID and modDataAdded[ledgerID]

    for _,key in pairs(SRJ_ModDataHandler.customKeys) do
        local rule = SRJ_ModDataHandler.customRules[key]
        local journalValue = journalRecord.pModData and journalRecord.pModData[key]

        if rule == "add" and journalValue ~= nil and not alreadyAdded then
            playerData[key] = mergeValue(playerData[key], journalValue, true)
        end

        local valueFromKey = playerData[key]

        if valueFromKey ~= nil then
            journalRecord.pModData = journalRecord.pModData or {}
            if rule == "merge" then
                journalRecord.pModData[key] = mergeValue(journalValue, valueFromKey, false)
            else
                journalRecord.pModData[key] = copyValue(valueFromKey)
            end
            table.insert(data, key)
        end
    end

    if ledgerID then modDataAdded[ledgerID] = true end

    return data
end

return SRJ_ModDataHandler
