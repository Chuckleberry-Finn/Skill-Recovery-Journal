local SRJ = require "Skill Recovery Journal Main"

local function floorTo2(x)
    return math.floor(x * 100) / 100
end


function SRJ.handleIdentity(player, JMD)

	local journalID = JMD["identity"]
	if journalID == nil then return true end
	local pSteamID = player:getSteamID()
	local pUsername = player:getUsername()

	local protections = SandboxVars.SkillRecoveryJournal.SecurityFeatures or 1
	---1 = "Prevent Username/SteamID Mismatch"
	---2 = "Only Prevent SteamID Mismatch",
	---3 = "Don't Prevent Mismatches",

	if protections <= 2 and pSteamID ~= 0 then
		if journalID["steamID"] and (journalID["steamID"] ~= pSteamID) then
			return false
		end
		journalID["steamID"] = pSteamID
	end

	if protections == 1 and (isClient() or isServer()) and pUsername and pUsername ~= "" then
		local storedUsername = journalID["username"]
		if storedUsername and storedUsername ~= "" and (storedUsername ~= pUsername) then
			return false
		end
		journalID["username"] = pUsername
	end

	return true
end


function SRJ.checkStaticConditions(player, JMD, doReading)

	if doReading and (not JMD or not JMD["author"]) then
		return false, "IGUI_PlayerText_NothingWritten"

	elseif player:hasTrait(CharacterTrait.ILLITERATE) and (SandboxVars.SkillRecoveryJournal.IlliterateSpeedMultiplier or 0) <= 0 then
		return false, "IGUI_PlayerText_Illiterate1"

	elseif not SRJ.handleIdentity(player, JMD) then
		return false, (doReading and "IGUI_PlayerText_DoesntFeelRightToRead") or "IGUI_PlayerText_DoesntFeelRightToWrite"
	end
	
	return true
end


function  SRJ.handleKills(durationData, player, journalModData, doReading, readXP)

    local zKillGainRate = durationData.rates.zKills
    local sKillGainRate = durationData.rates.sKills
	--if getDebug() then print("--handleKills - Z", zKillGainRate,", S",  sKillGainRate) end

    local zKillsAdded, sKillsAdded = 0, 0

	if (zKillGainRate > 0) then
        local oldZKills = 0
		local newZKills = 0
		if doReading then
            local readZKills = readXP.kills.Zombie or (((player:getZombieKills() or 0) >= (journalModData.kills.Zombie or 0)) and journalModData.kills.Zombie) or 0
            local added = math.min(math.max(1, math.floor(zKillGainRate)), (journalModData.kills.Zombie or 0) - readZKills)
            if added > 0 then
                oldZKills = player:getZombieKills() or 0
                newZKills = oldZKills + added
                player:setZombieKills(newZKills)
                readXP.kills.Zombie = readZKills + added
                if isServer() then
                    sendServerCommand(player, "SkillRecoveryJournal", "zKills", {kills = newZKills})
                end
            end
		else
            oldZKills = journalModData.kills.Zombie or 0
			newZKills = zKillGainRate + oldZKills
			newZKills = math.min(newZKills, player:getZombieKills())
			journalModData.kills.Zombie = newZKills
		end
        zKillsAdded = newZKills - oldZKills
	end

	if (sKillGainRate > 0) then
        local oldSKills = 0
		local newSKills = 0
		if doReading then
            local readSKills = readXP.kills.Survivor or (((player:getSurvivorKills() or 0) >= (journalModData.kills.Survivor or 0)) and journalModData.kills.Survivor) or 0
            local added = math.min(math.max(1, math.floor(sKillGainRate)), (journalModData.kills.Survivor or 0) - readSKills)
            if added > 0 then
                oldSKills = player:getSurvivorKills() or 0
                newSKills = oldSKills + added
                player:setSurvivorKills(newSKills)
                readXP.kills.Survivor = readSKills + added
                if isServer() then
                    sendServerCommand(player, "SkillRecoveryJournal", "sKills", {kills = newSKills})
                end
            end
		else
            oldSKills = journalModData.kills.Survivor or 0
		 	newSKills = sKillGainRate + oldSKills
			newSKills = math.min(newSKills, player:getSurvivorKills())
			journalModData.kills.Survivor = newSKills
		end
        sKillsAdded = newSKills - oldSKills
	end

	return zKillsAdded, sKillsAdded
end


-- process one valid tick of reading / writing journal
function SRJ.processJournalTick(self, player, JMD, doReading)
    local changesMade = false
    local sayText = nil
    local oneTimeUse = SandboxVars.SkillRecoveryJournal.RecoveryJournalUsed == true

    -- RECIPES
    local recipeList = self.gainedRecipes
    if #recipeList > 0 then
        changesMade = true
        local chunk = self.durationData.recipeChunk

        if getDebug() and self.updates % 20 == 0 then
            print("SRJ RECIPE DEBUG: remaining=" .. #recipeList .. " chunk=" .. tostring(chunk)
                .. " interval=" .. tostring(self.durationData.recipeInterval)
                .. " updates=" .. tostring(self.updates) .. "/" .. tostring(self.durationData.intervals))
        end

        if chunk > 0 and self.updates % self.durationData.recipeInterval == 0 then
            for i = 1, chunk do
                local recipeID = recipeList[#recipeList]
                if not recipeID then break end

                if doReading then
                    player:learnRecipe(recipeID)
                else
                    JMD.learnedRecipes[recipeID] = true
                end

                table.remove(recipeList)
                self.changesBeingMadeIndex.recipes =
                    (self.changesBeingMadeIndex.recipes or 0) + 1
            end

            if doReading and isServer() then
                sendSyncPlayerFields(player, 0x00000001)
            end
        end
    end

    -- XP - on read process journal xp, otherwise player xp
    local processXpMap = (doReading and JMD.gainedXP) or self.gainedSkills

    self.durationData = self.durationData or {}
    self.durationData.rates = self.durationData.rates or {}
    self.durationData.flatRates = self.durationData.flatRates or {}

    if getDebug() and self.updates % 20 == 0 then
        print("SRJ IDENTITY DEBUG: JMD=" .. tostring(JMD) .. " JMD.gainedXP=" .. tostring(JMD.gainedXP)
            .. " ledgerID=" .. tostring(self.item:getModData()["SRJ"] and self.item:getModData()["SRJ"].ledgerID)
            .. " updates=" .. tostring(self.updates))
    end

    local readXP = self.readXP or SRJ.ledger.getReadXP(player) or { flat = {}, kills = {} }
    readXP.flat = readXP.flat or {}
    readXP.kills = readXP.kills or {}
    readXP.recovered = readXP.recovered or {}
    readXP.recoveredFlat = readXP.recoveredFlat or {}
    SRJ.modDataHandler.getPlayerModData(player).readXP = readXP

    if processXpMap then
        for perkID, perkXP in pairs(processXpMap) do
            local perk = Perks[perkID]
            if perk and SRJ.bSkillValid(perk) then

                local rate = self.durationData.rates[perkID] or 0

                -- WRITE MODE: processXP → storedXP
                if not doReading then
                    local currentXP = readXP[perkID] or 0
                    local gained = perkXP
                    JMD.gainedXP[perkID] = JMD.gainedXP[perkID] or 0

                    if getDebug() and self.updates % 20 == 0 then
                        print("SRJ WRITE DEBUG " .. perkID .. ": journalXP=" .. tostring(JMD.gainedXP[perkID])
                            .. " target=" .. tostring(gained) .. " rate=" .. tostring(rate)
                            .. " readXP=" .. tostring(currentXP)
                            .. " updates=" .. tostring(self.updates) .. "/" .. tostring(self.durationData.intervals))
                    end

                    if gained and gained > JMD.gainedXP[perkID] then
                        if rate > 0 then
                            local resulting = floorTo2(math.min(gained, JMD.gainedXP[perkID] + rate))
                            if resulting > JMD.gainedXP[perkID] then
                                changesMade = true
                                JMD.gainedXP[perkID] = resulting
                                JMD.usedXP[perkID] = nil
                                readXP[perkID] = floorTo2(math.max(resulting, currentXP))

                                local skillName = "IGUI_perks_" .. perkID
                                if not self.changesBeingMadeIndex[skillName] then
                                    self.changesBeingMadeIndex[skillName] = true
                                    table.insert(self.changesBeingMade, skillName)
                                end
                            end
                        end
                    end

                else
                    local currentXP = readXP[perkID] or 0

                    if currentXP < perkXP then
                        if player:getPerkLevel(perk) == 10 then
                            rate = false
                        end

                        if perkID == "Fitness" then
                            local cannot, msg = SRJ.checkFitnessCanAddXp(player)
                            if cannot then
                                sayText = msg
                                rate = false
                            end
                        end

                        if rate and rate > 0 and currentXP + rate > perkXP then
                            rate = math.max(perkXP - currentXP, 0.001)
                        end

                        if rate and rate > 0 and oneTimeUse then
                            local used = JMD.usedXP[perkID] or 0
                            local remaining = math.max((JMD.gainedXP[perkID] or 0) - used, 0)
                            if remaining <= 0 then
                                rate = false
                            elseif rate > remaining then
                                rate = remaining
                            end
                        end

                        if rate and rate > 0 then
                            local newReadXP = floorTo2(currentXP + rate)
                            if newReadXP > currentXP then
                                readXP[perkID] = newReadXP
                                JMD.usedXP[perkID] = floorTo2((JMD.usedXP[perkID] or 0) + rate)
                                readXP.recovered[perkID] = floorTo2((readXP.recovered[perkID] or 0) + rate)

                                local addedXP = SRJ.xpHandler.reBoostXP(player, perk, rate)
                                SRJ.modDataHandler.setSRJAddingFlatXP(true)
                                addXpNoMultiplier(player, perk, addedXP)
                                SRJ.modDataHandler.setSRJAddingFlatXP(false)

                                changesMade = true

                                local skillName = "IGUI_perks_" .. perkID
                                if not self.changesBeingMadeIndex[skillName] then
                                    self.changesBeingMadeIndex[skillName] = true
                                    table.insert(self.changesBeingMade, skillName)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- FLAT XP
    local processFlatXpMap = (not doReading) and self.flatGainedSkills
    if processFlatXpMap then
        JMD.flatGainedXP = JMD.flatGainedXP or {}
        local readFlatXP = readXP.flat
        for perkID, perkFlatXP in pairs(processFlatXpMap) do
            local perk = Perks[perkID]
            if perk and SRJ.bSkillValid(perk) then
                local currentFlatXP = readFlatXP[perkID] or 0
                local flatRate = self.durationData.flatRates[perkID] or 0
                JMD.flatGainedXP[perkID] = JMD.flatGainedXP[perkID] or 0
                if perkFlatXP > JMD.flatGainedXP[perkID] and flatRate > 0 then
                    local resulting = floorTo2(math.min(perkFlatXP, JMD.flatGainedXP[perkID] + flatRate))
                    if resulting > JMD.flatGainedXP[perkID] then
                        changesMade = true
                        JMD.flatGainedXP[perkID] = resulting
                        JMD.usedXP.flat[perkID] = nil
                        readFlatXP[perkID] = floorTo2(math.max(resulting, currentFlatXP))

                        local skillName = "IGUI_perks_" .. perkID
                        if not self.changesBeingMadeIndex[skillName] then
                            self.changesBeingMadeIndex[skillName] = true
                            table.insert(self.changesBeingMade, skillName)
                        end
                    end
                end
            end
        end
    end

    if doReading and JMD.flatGainedXP then
        local readFlatXP = readXP.flat

        for perkID, journalFlatXP in pairs(JMD.flatGainedXP) do
            local perk = Perks[perkID]
            if perk and SRJ.bSkillValid(perk) then

                local currentFlatXP = readFlatXP[perkID] or 0

                local flatRate = self.durationData.flatRates[perkID] or 0
                if currentFlatXP < journalFlatXP then
                    if player:getPerkLevel(perk) == 10 then flatRate = false end

                    if perkID == "Fitness" then
                        local cannot, msg = SRJ.checkFitnessCanAddXp(player)
                        if cannot then
                            sayText = msg
                            flatRate = false
                        end
                    end

                    if flatRate and flatRate > 0 and currentFlatXP + flatRate > journalFlatXP then
                        flatRate = math.max(journalFlatXP - currentFlatXP, 0.001)
                    end

                    if flatRate and flatRate > 0 and oneTimeUse then
                        local used = JMD.usedXP.flat[perkID] or 0
                        local remaining = math.max(journalFlatXP - used, 0)
                        if remaining <= 0 then
                            flatRate = false
                        elseif flatRate > remaining then
                            flatRate = remaining
                        end
                    end

                    if flatRate and flatRate > 0 then
                        local newReadFlatXP = floorTo2(currentFlatXP + flatRate)
                        if newReadFlatXP > currentFlatXP then
                            readFlatXP[perkID] = newReadFlatXP
                            JMD.usedXP.flat[perkID] = floorTo2((JMD.usedXP.flat[perkID] or 0) + flatRate)
                            readXP.recoveredFlat[perkID] = floorTo2((readXP.recoveredFlat[perkID] or 0) + flatRate)
                            addXpNoMultiplier(player, perk, flatRate / SRJ.xpHandler.getExerciseMultiplier(player, perk))
                            changesMade = true

                            local skillName = "IGUI_perks_" .. perkID
                            if not self.changesBeingMadeIndex[skillName] then
                                self.changesBeingMadeIndex[skillName] = true
                                table.insert(self.changesBeingMade, skillName)
                            end
                        end
                    end
                end
            end
        end
    end

    -- KILLS
    local magazineList = self.gainedMagazines
    if magazineList and #magazineList > 0 then
        changesMade = true
        for _,fullType in pairs(magazineList) do
            if doReading then
                if not player:getAlreadyReadBook():contains(fullType) then
                    player:getAlreadyReadBook():add(fullType)
                end
                local magazineScript = getScriptManager():getItem(fullType)
                local magazineRecipes = magazineScript and magazineScript:getLearnedRecipes()
                if magazineRecipes then
                    for i=0, magazineRecipes:size()-1 do
                        player:learnRecipe(magazineRecipes:get(i))
                    end
                end
            else
                JMD.readMagazines[fullType] = true
            end
        end
        self.gainedMagazines = nil
        if doReading and isServer() then
            sendSyncPlayerFields(player, 0x00000005)
        end
    end

    local killsEnabled = self.durationData.kills.Zombie > 0 or self.durationData.kills.Survivor > 0
    if killsEnabled and not self.killsComplete then
        local zombies, survivors = SRJ.handleKills(self.durationData, player, JMD, doReading, readXP)

        if getDebug() and self.updates % 20 == 0 then
            print("SRJ KILLS DEBUG: gainedZ=" .. tostring(zombies) .. " gainedS=" .. tostring(survivors)
                .. " journalZ=" .. tostring(JMD.kills.Zombie) .. " journalS=" .. tostring(JMD.kills.Survivor)
                .. " zRate=" .. tostring(self.durationData.rates.zKills) .. " sRate=" .. tostring(self.durationData.rates.sKills)
                .. " updates=" .. tostring(self.updates) .. "/" .. tostring(self.durationData.intervals))
        end

        if survivors > 0 then
            self.changesBeingMadeIndex.survivors = (self.changesBeingMadeIndex.survivors or 0) + survivors
            changesMade = true
        end

        if zombies > 0 then
            self.changesBeingMadeIndex.zombies = (self.changesBeingMadeIndex.zombies or 0) + zombies
            changesMade = true
        end

        if zombies == 0 and survivors == 0 then
            self.killsComplete = true
        end
    end

    -- CUSTOM MOD DATA
    if doReading then
        if not self.modDataReadComplete then
            self.modDataReadComplete = true
            local srj = self.item:getModData()["SRJ"]
            local data = SRJ.modDataHandler.copyDataToPlayer(player, JMD, srj and srj.ledgerID)
            if data and #data > 0 then
                for _, id in pairs(data) do
                    table.insert(self.changesBeingMade, id)
                end
                changesMade = true
            end
        end
    else
        if not self.modDataStoredComplete then
            self.modDataStoredComplete = true
            local srj = self.item:getModData()["SRJ"]
            local data = SRJ.modDataHandler.copyDataToJournal(player, JMD, srj and srj.ledgerID)
            if data and #data > 0 then
                for _, id in pairs(data) do
                    table.insert(self.changesBeingMade, id)
                end
                changesMade = true
            end
        end
    end

    if not changesMade then
        if doReading then
            sayText = sayText or "IGUI_PlayerText_KnowSkill"
        else
            sayText = self.wroteNewContent
                and "IGUI_PlayerText_AllDoneWithJournal"
                or  "IGUI_PlayerText_NothingToAddToJournal"
        end
    else
        if not doReading then
            self.wroteNewContent = true
        end

        if SRJ.isAuthoritative() then
            SRJ.ledger.syncDisplay(self.item, player)

            -- serverStop/complete). Throttled to avoid a disk write every tick.
            if self.updates % 30 == 0 then
                SRJ.ledger.save(player)
            end
        end
    end

    return changesMade, sayText
end
