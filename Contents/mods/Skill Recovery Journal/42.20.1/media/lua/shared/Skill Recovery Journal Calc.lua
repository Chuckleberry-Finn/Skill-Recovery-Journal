local SRJ = require "Skill Recovery Journal Main"

local function floorTo2(x)
    return math.floor(x * 100) / 100
end


-- returns all gained skills as per config or false if no valid skill xp gained
function SRJ.calculateGainedSkill(player, perk, startingLevels, deductibleXP, flatXP)
	
	if not startingLevels then
		startingLevels = SRJ.modDataHandler.getFreeLevelsFromTraitsAndProfession(player)
	end

	if not deductibleXP then
		deductibleXP = SRJ.modDataHandler.getDeductedXP(player)
	end

	if not flatXP then
		flatXP = SRJ.modDataHandler.getFlatXP(player)
	end

	if perk and perk:getParent():getId()~="None" then
		local perkXP = player:getXp():getXP(perk)
		if perkXP > 0 then
			local perkID = perk:getId()

			local startingPerkLevel = startingLevels[perkID]
			local startingPerkXP = startingPerkLevel and perk:getTotalXpForLevel(startingPerkLevel) or 0

			local deductedXP = (SandboxVars.SkillRecoveryJournal.TranscribeTVXP==false) and deductibleXP[perkID] or 0

			local sandboxOptionRecover, recoveryPercentage = SRJ.bSkillValid(perk)

			local recoverableXP = sandboxOptionRecover and perkXP-startingPerkXP-deductedXP or 0

			if recoverableXP > 0 then
				local normalizedScale = SRJ.xpHandler.getSkillXPNormalizeScale(perkID) or 1
				local readXP = SRJ.ledger.getReadXPAny(player)
				local recovered = (readXP and readXP.recovered and readXP.recovered[perkID]) or 0
				local recoveredFlat = (readXP and readXP.recoveredFlat and readXP.recoveredFlat[perkID]) or 0
				local traitMultiplier, xpBoostMultiplier = SRJ.xpHandler.fetchMultipliers(player, perk)
				local flatPortion = math.min(flatXP[perkID] or 0, recoverableXP)
				local boostedPortion = recoverableXP - flatPortion
				local recoveredPortion = math.min(recovered * traitMultiplier * xpBoostMultiplier, boostedPortion)
				local recoveredFlatPortion = math.min(recoveredFlat, flatPortion)
				local gainedXP = floorTo2(SRJ.xpHandler.unBoostXP(player, perk, boostedPortion - recoveredPortion) * recoveryPercentage * normalizedScale + SRJ.xpHandler.unBoostXP(player, perk, recoveredPortion))
				local flatGained = floorTo2((flatPortion - recoveredFlatPortion) * recoveryPercentage * normalizedScale + recoveredFlatPortion)
				return (gainedXP > 0 and gainedXP) or nil, (flatGained > 0 and flatGained) or nil
			end
		end
	end

	return false
end



function SRJ.calculateAllGainedSkills(player)
	local gainedXP
	local flatGainedXP

	local startingLevels = SRJ.modDataHandler.getFreeLevelsFromTraitsAndProfession(player)
	local deductibleXP = SRJ.modDataHandler.getDeductedXP(player)
	local flatXP = SRJ.modDataHandler.getFlatXP(player)

	for i=1, Perks.getMaxIndex()-1 do
		---@type PerkFactory.Perk
		local perk = Perks.fromIndex(i)
		local gained, flatGained = SRJ.calculateGainedSkill(player, perk, startingLevels, deductibleXP, flatXP)
		if gained then
			gainedXP = gainedXP or {}
			gainedXP[perk:getId()] = gained
		end
		if flatGained then
			flatGainedXP = flatGainedXP or {}
			flatGainedXP[perk:getId()] = flatGained
		end
	end

	return gainedXP, flatGainedXP
end


function SRJ.isRecipeSkillLearned(recipeID)
	local craftRecipe = getScriptManager():getCraftRecipe(recipeID)
	return craftRecipe and (craftRecipe:getAutoLearnAnySkillCount() > 0 or craftRecipe:getAutoLearnAllSkillCount() > 0) or false
end


function SRJ.getGainedMagazines(player, exclude)
	local gainedMagazines = {}
	local alreadyReadBook = player:getAlreadyReadBook()
	for i=0, alreadyReadBook:size()-1 do
		local fullType = alreadyReadBook:get(i)
		local magazineScript = getScriptManager():getItem(fullType)
		local magazineRecipes = magazineScript and magazineScript:getLearnedRecipes()
		if magazineRecipes and not magazineRecipes:isEmpty() and (not exclude or exclude[fullType] ~= true) then
			table.insert(gainedMagazines, fullType)
		end
	end
	return gainedMagazines
end


function SRJ.getGainedRecipes(player, exclude)
	local gainedRecipes = {}

	-- get all recipes known by player
	---@type ArrayList
	local knownRecipes = player:getKnownRecipes()
	for i=0, knownRecipes:size()-1 do
		local recipeID = knownRecipes:get(i)
		gainedRecipes[recipeID] = true
	end

	---@type SurvivorDesc
	local playerDesc = player:getDescriptor()

	-- remove freebies granted by profession
	local playerProfessionID = playerDesc:getCharacterProfession()
	local profDef = playerProfessionID and CharacterProfessionDefinition.getCharacterProfessionDefinition(playerProfessionID)
	if profDef then
		local profFreeRecipes = profDef:getGrantedRecipes()
		for i=0, profFreeRecipes:size()-1 do
			local profRecipe = profFreeRecipes:get(i)
			gainedRecipes[profRecipe] = nil
		end
	end

	-- remove freebies granted by trait
	local knownTraits = player:getCharacterTraits():getKnownTraits()
	for i=0, knownTraits:size()-1 do
		local traitDef = CharacterTraitDefinition.getCharacterTraitDefinition(knownTraits:get(i))
		if traitDef then
			local traitRecipes = traitDef:getGrantedRecipes()
			for ii=0, traitRecipes:size()-1 do
				local traitRecipe = traitRecipes:get(ii)
				gainedRecipes[traitRecipe] = nil
			end
		end
	end

	--- return iterable list
	local returnedGainedRecipes = {}
	for recipeID,_ in pairs(gainedRecipes) do
		if (not exclude or exclude[recipeID] ~= true) and not SRJ.isRecipeSkillLearned(recipeID) then
			table.insert(returnedGainedRecipes, recipeID)
		end
	end

	return returnedGainedRecipes
end


function SRJ.calculateGainedKills(journalModData, player, doReading)
	local killsRecoveryPercentage = SandboxVars.SkillRecoveryJournal.KillsTrack or 0
	if killsRecoveryPercentage < 0 then
		killsRecoveryPercentage = SandboxVars.SkillRecoveryJournal.RecoveryPercentage
	end
	
	if killsRecoveryPercentage == 0 then 
		return 0,0
 	end

    local zKills = 0
	local sKills = 0
	local accountedZombieKills = 0
	local accountedSurvivorKills = 0

    if doReading then
		local readXP = SRJ.ledger.getReadXPAny(player)
        zKills = journalModData.kills and journalModData.kills.Zombie or 0
        sKills = journalModData.kills and journalModData.kills.Survivor or 0
        accountedZombieKills = readXP.kills and readXP.kills.Zombie or 0
        accountedSurvivorKills = readXP.kills and readXP.kills.Survivor or 0
    else
	    zKills = math.floor(player:getZombieKills() * (killsRecoveryPercentage / 100))
	    sKills = math.floor(player:getSurvivorKills() * (killsRecoveryPercentage / 100))
        accountedZombieKills = (journalModData.kills and journalModData.kills.Zombie or 0)
        accountedSurvivorKills = (journalModData.kills and journalModData.kills.Survivor or 0)
    end

    local unaccountedZKills = math.max(0, (zKills - accountedZombieKills))
    local unaccountedSKills = math.max(0, (sKills - accountedSurvivorKills))

	return unaccountedZKills, unaccountedSKills
end


function SRJ.calculateXpRate(perkID, xpToProcess, perkLevelPlusOne, durationData, actionTimeMulti, timeFactor, ratesTable)
    local differential = SRJ.xpHandler.getMaxXPDifferential(perkID) or 1

    if getDebug() then print("XP ", xpToProcess, " PlPO ", perkLevelPlusOne, " - multi ", actionTimeMulti, " - time factor ", timeFactor, " - diff ", differential) end

    local xpRate = round((math.sqrt(xpToProcess * perkLevelPlusOne) / 25) * actionTimeMulti * timeFactor / differential, 2)

    if xpRate and xpRate > 0 then
        local targetRates = ratesTable or durationData.rates
        targetRates[perkID] = xpRate
        local intervalsNeeded = math.ceil(xpToProcess / xpRate)
        if getDebug() then print(" - ", perkID, "- xprate = ", xpRate, ", ", xpToProcess, " (", intervalsNeeded, ")") end
        durationData.intervals = math.max(intervalsNeeded, durationData.intervals)
    end
end


-- Calculate rates and duration for read / writing
function SRJ.calculateReadWriteRates(player, item, timeFactor, gainedRecipes, gainedSkills, flatGainedSkills, doReading, updateInterval)

    local durationData = {
		rates = {},
		flatRates = {},
		intervals = 0,
		recipeChunk = 0,
        recipeInterval = 4,
		kills = {},
	}

    local journalModData = SRJ.isAuthoritative()
        and SRJ.ledger.getJournalRecord(item, player)
        or SRJ.modDataHandler.getDisplayData(item)
    local readXP = SRJ.ledger.getReadXPAny(player)
	local storedJournalXP = journalModData["gainedXP"] or {}

	local actionTimeMulti
	if doReading then
		actionTimeMulti = SandboxVars.SkillRecoveryJournal.ReadTimeSpeed or 1
	else
		actionTimeMulti = SandboxVars.SkillRecoveryJournal.TranscribeSpeed or 1
	end

	if player:hasTrait(CharacterTrait.ILLITERATE) then
		actionTimeMulti = actionTimeMulti * math.max(SandboxVars.SkillRecoveryJournal.IlliterateSpeedMultiplier or 0, 0.001)
	end

	-- recipes
	if gainedRecipes and #gainedRecipes > 0 then
		durationData.recipeChunk = math.max(1, math.min(#gainedRecipes, math.floor(1.09^math.sqrt(#gainedRecipes))) * actionTimeMulti)
		local intervalsNeeded = math.ceil((#gainedRecipes / (durationData.recipeChunk / durationData.recipeInterval)))
        if getDebug() then print("New Recipes ", #gainedRecipes, " recipeChunk ", durationData.recipeChunk, " neededI ", intervalsNeeded) end
		durationData.intervals = math.max(intervalsNeeded,durationData.intervals)
	end

	if SRJ.modDataHandler.hasModDataToTransfer(player, journalModData, doReading) then
		durationData.intervals = durationData.intervals + 1
	end

    -- xp
    if gainedSkills and not doReading then
        for perkID, xp in pairs(gainedSkills) do
            local xpToWrite = xp - (storedJournalXP[perkID] or 0)
            if xpToWrite > 0 then
                local perkLevelPlusOne = player:getPerkLevel(Perks[perkID]) + 1
                SRJ.calculateXpRate(perkID, xpToWrite, perkLevelPlusOne, durationData, actionTimeMulti, timeFactor)
            end
        end
    end

    if flatGainedSkills and not doReading then
        local storedFlatXP = journalModData.flatGainedXP or {}
        for perkID, xp in pairs(flatGainedSkills) do
            local xpToWrite = xp - (storedFlatXP[perkID] or 0)
            if xpToWrite > 0 then
                local perkLevelPlusOne = player:getPerkLevel(Perks[perkID]) + 1
                SRJ.calculateXpRate(perkID, xpToWrite, perkLevelPlusOne, durationData, actionTimeMulti, timeFactor, durationData.flatRates)
            end
        end
    end

    if doReading then
        local validSkills = {}

        for skill, xp in pairs(storedJournalXP) do
            local perk = Perks[skill]
            if perk then
                local valid = SRJ.bSkillValid(perk)
                if valid then
                    validSkills[skill] = true
                    if skill == "NONE" or skill == "MAX" then
                        storedJournalXP[skill] = nil
                    end
                end
            end
        end

        local usedXP = journalModData.usedXP or {}
        local oneTimeUse = SandboxVars.SkillRecoveryJournal.RecoveryJournalUsed == true
        local multipliers = SRJ.xpHandler.getOrStoreXPMultipliers(player)

        for perkID, journalXP in pairs(storedJournalXP) do
            if Perks[perkID] and validSkills[perkID] then
                local currentlyReadXP = readXP[perkID] or 0
                if oneTimeUse then
                    -- the journal's own pool is a second, independent limit
                    local remaining = math.max(journalXP - (usedXP[perkID] or 0), 0)
                    currentlyReadXP = math.max(currentlyReadXP, journalXP - remaining)
                end
                if currentlyReadXP < journalXP then
                    local xpToRead = journalXP - currentlyReadXP
                    local multi = multipliers[perkID] or 1
                    local perkLevelPlusOne = math.min(11, SRJ.xpHandler.getPerkLevelAfterJournalRead(SRJ, player, perkID, multi, journalXP) + 1)
                    SRJ.calculateXpRate(perkID, xpToRead, perkLevelPlusOne, durationData, actionTimeMulti, timeFactor)
                end
            end
        end

        local storedFlatJournalXP = journalModData.flatGainedXP or {}
        local readFlatXP = readXP.flat or {}
        local usedFlatXP = usedXP.flat or {}
        for perkID, journalFlatXP in pairs(storedFlatJournalXP) do
            local perk = Perks[perkID]
            if perk and SRJ.bSkillValid(perk) then
                local currentlyReadFlatXP = readFlatXP[perkID] or 0
                if oneTimeUse then
                    local remaining = math.max(journalFlatXP - (usedFlatXP[perkID] or 0), 0)
                    currentlyReadFlatXP = math.max(currentlyReadFlatXP, journalFlatXP - remaining)
                end
                if currentlyReadFlatXP < journalFlatXP then
                    local xpToRead = journalFlatXP - currentlyReadFlatXP
                    local perkLevelPlusOne = math.min(11, SRJ.xpHandler.getPerkLevelFromXP(perkID, journalFlatXP) + 1)
                    SRJ.calculateXpRate(perkID, xpToRead, perkLevelPlusOne, durationData, actionTimeMulti, timeFactor, durationData.flatRates)
                end
            end
        end
    end

	-- kills
    local gainedZombieKills, gainedSurvivorKills = SRJ.calculateGainedKills(journalModData, player, doReading)
    durationData.kills.Zombie = gainedZombieKills
    durationData.kills.Survivor = gainedSurvivorKills
    
    durationData.rates.zKills = 0
    durationData.rates.sKills = 0

    if gainedZombieKills > 0 then
        durationData.rates.zKills = math.max(1, math.min(gainedZombieKills, math.floor(1.05^math.sqrt(gainedZombieKills)))) * actionTimeMulti
        durationData.intervals = math.max(durationData.intervals, math.ceil(gainedZombieKills / durationData.rates.zKills))
    end

    if gainedSurvivorKills > 0 then
        durationData.rates.sKills = math.max(1, math.min(gainedSurvivorKills, math.floor(1.05^math.sqrt(gainedSurvivorKills)))) * actionTimeMulti
        durationData.intervals = math.max(durationData.intervals, math.ceil(gainedSurvivorKills / durationData.rates.sKills))
    end

    durationData.durationTime = durationData.intervals * updateInterval * 60 * 60 * 3

	if getDebug() then print("SRJ DEBUG DURATION (in ticks) ", durationData.intervals, " (in in-game time) ", durationData.durationTime) for k,v in pairs(durationData.rates) do print(" - ",k," = ",v) end end

	return durationData
end
