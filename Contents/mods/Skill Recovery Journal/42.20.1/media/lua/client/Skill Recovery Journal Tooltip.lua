require "ISUI/ISToolTipInv"

local SRJ = require "Skill Recovery Journal Main"

local biiActive = getActivatedMods():contains("EURY_ITEMINFO") or getActivatedMods():contains("\\EURY_ITEMINFO")

local function SRJ_generateTooltip(JMD, player, itemObj)
	local blankJournalTooltip = getText("IGUI_Tooltip_Empty").."\n"

	if not JMD or not JMD["author"] then return blankJournalTooltip, "", false end

	local storedJournalXP = JMD["gainedXP"]
	if not storedJournalXP then return blankJournalTooltip, "", false end

	local warning

	local oneTimeUse = (SandboxVars.SkillRecoveryJournal.RecoveryJournalUsed == true)
	
	if (not JMD.renamedJournal) then

		warning = warning or {}
		table.insert(warning, "Tooltip_SkillJournal")

		if (SandboxVars.SkillRecoveryJournal.TranscribeTVXP == false) then
			warning = warning or {}
			table.insert(warning, "IGUI_TV_XP_Warning")
		end

		if oneTimeUse then
			warning = warning or {}
			table.insert(warning, "IGUI_OneTimeUse_Warning")
		end
	end

	local skillsRecord = ""

	local multipliers = SRJ.xpHandler.getOrStoreXPMultipliers(player)


	for perkID,xp in pairs(storedJournalXP) do
		local perk = Perks[perkID]
		if perk then

			local show, percent = SRJ.bSkillValid(perk)
			if show then
				local journalXP = xp
				local usedXP = JMD.usedXP
				if oneTimeUse and usedXP and usedXP[perkID] then
					journalXP = math.max(0, journalXP - usedXP[perkID])
				end

				local perkName = perk:getName()
				local multi = multipliers[perkID] or 1
				local availableXP = round((journalXP * multi), 2)
				
				local levelString = ""
				if getDebug() then
					local currentLevel = player:getPerkLevel(perk)
					local projectedLevel = SRJ.xpHandler.getPerkLevelAfterJournalRead(SRJ, player, perkID, multi, journalXP)
					if projectedLevel > currentLevel then
						levelString = " to Level " .. projectedLevel
					end
				end

				skillsRecord = skillsRecord..perkName..levelString.." ("..availableXP
				if oneTimeUse then
					local totalXP = round((xp * multi), 2)
					skillsRecord = skillsRecord.."/"..totalXP
				end
				skillsRecord = skillsRecord.." xp)\n"
			end
		end
	end

	if SandboxVars.SkillRecoveryJournal.RecoverRecipes == true then
		local recipeNum = JMD["learnedRecipeCount"] or 0

		if recipeNum>0 then
			local properPlural = getText("IGUI_Tooltip_Recipe")
			if recipeNum>1 then properPlural = getText("IGUI_Tooltip_Recipes") end
			skillsRecord = skillsRecord.."\n"..recipeNum.." "..properPlural.."\n"
		end
	end

	local jmdZKills = JMD and JMD.kills and JMD.kills.Zombie
	local jmdSKills = JMD and JMD.kills and JMD.kills.Survivor
	
	if jmdZKills or jmdSKills then
		skillsRecord = skillsRecord.."\n"
		if jmdZKills and jmdZKills>0 then skillsRecord = skillsRecord .. getText("IGUI_char_Zombies_Killed")..": "..jmdZKills.."\n" end
		if jmdSKills and jmdSKills>0 then skillsRecord = skillsRecord .. getText("IGUI_char_Survivor_Killed")..": "..jmdSKills.."\n" end
	end

	local stored_keys = SRJ.modDataHandler.returnCapturedKeys(JMD)
	if stored_keys then
		skillsRecord = skillsRecord.."\nModData:"
		for i,keyID in pairs(stored_keys) do
			skillsRecord = skillsRecord .. keyID ..(((i ~= #stored_keys) and ", ") or "")
		end
	end

	local srj = itemObj and itemObj:getModData()["SRJ"]
	local usernameInsert = (srj and srj.owner) and " ("..srj.owner..")" or ""

	local tooltipStart = getText("IGUI_Tooltip_Start").." "..JMD["author"]..usernameInsert..getText("IGUI_Tooltip_End")

	return tooltipStart, skillsRecord, warning
end


local function drawDetailsTooltip(tooltip, tooltipStart, skillsRecord, warning, x, y, fontType)
	local fontHeight = getTextManager():getFontHeight(fontType)
	local fnt = {r=0.9, g=0.9, b=0.9, a=1}
	tooltip:drawText(tooltipStart, x, y, fnt.r, fnt.g, fnt.b, fnt.a, fontType)
	if skillsRecord then
		y=y+(fontHeight*1.5)
		tooltip:drawText(skillsRecord, x+1, y, fnt.r, fnt.g, fnt.b, fnt.a, fontType)
	end
	if warning then
		y=y+getTextManager():MeasureStringY(fontType, skillsRecord)
		tooltip:drawText(warning, x+1, y, fnt.r, 0.3, 0.3, 0.7, fontType)
	end
end

local fontDict = { ["Small"] = UIFont.NewSmall, ["Medium"] = UIFont.NewMedium, ["Large"] = UIFont.NewLarge, }
local fontBounds = { ["Small"] = 28, ["Medium"] = 32, ["Large"] = 42, }


local function ISToolTipInv_render_Override(self,hardSetWidth)
	if not ISContextMenu.instance or not ISContextMenu.instance.visibleCheck then
		local mx = getMouseX() + 24
		local my = getMouseY() + 24
		if not self.followMouse then
			mx = self:getX()
			my = self:getY()
			if self.anchorBottomLeft then
				mx = self.anchorBottomLeft.x
				my = self.anchorBottomLeft.y
			end
		end

		self.tooltip:setX(mx)
		self.tooltip:setY(my)
		self.tooltip:setWidth(50)
		self.tooltip:setMeasureOnly(true)
		self.item:DoTooltip(self.tooltip)
		self.tooltip:setMeasureOnly(false)

		local myCore = getCore()
		local maxX = myCore:getScreenWidth()
		local maxY = myCore:getScreenHeight()
		local tw = self.tooltip:getWidth()
		local th = self.tooltip:getHeight()

		self.tooltip:setX(math.max(0, math.min(mx, maxX - tw - 1)))
		if not self.followMouse and self.anchorBottomLeft then
			self.tooltip:setY(math.max(0, math.min(my - th, maxY - th - 1)))
		else
			self.tooltip:setY(math.max(0, math.min(my, maxY - th - 1)))
		end

		if self.contextMenu and self.contextMenu.joyfocus then
			local playerNum = self.contextMenu.player
			self.tooltip:setX(getPlayerScreenLeft(playerNum) + 60)
			self.tooltip:setY(getPlayerScreenTop(playerNum) + 60)
		elseif self.contextMenu and self.contextMenu.currentOptionRect then
			if self.contextMenu.currentOptionRect.height > 32 then
				self:setY(my + self.contextMenu.currentOptionRect.height)
			end
			self:adjustPositionToAvoidOverlap(self.contextMenu.currentOptionRect)
		end

		self:setX(self.tooltip:getX())
		self:setY(self.tooltip:getY())
		self:setWidth(hardSetWidth or tw)
		self:setHeight(th)

		if self.followMouse and (self.contextMenu == nil) then
			self:adjustPositionToAvoidOverlap({ x = mx - 24 * 2, y = my - 24 * 2, width = 24 * 2, height = 24 * 2 })
		end

		self:drawRect(0, 0, self.width, self.height, self.backgroundColor.a, self.backgroundColor.r, self.backgroundColor.g, self.backgroundColor.b)
		self:drawRectBorder(0, 0, self.width, self.height, self.borderColor.a, self.borderColor.r, self.borderColor.g, self.borderColor.b)
		self.item:DoTooltip(self.tooltip)
	end
end


local function wrapWarningMessages(warningMessage, fontType, maxWidth)
	local warningWidth = getTextManager():MeasureStringX(fontType, warningMessage)
	if warningWidth > maxWidth then
		local words = warningMessage:gmatch("%S+")
		local rebuilt, currentLine = "", ""
		for word in words do
			local currentLineWidth = getTextManager():MeasureStringX(fontType, currentLine)
			local wordWidth = getTextManager():MeasureStringX(fontType, word)
			local inBetween = ((wordWidth+currentLineWidth > maxWidth) and "\n") or (currentLineWidth>0 and " ") or ""
			currentLine = currentLine..inBetween..word
			rebuilt = rebuilt..inBetween..word
			if inBetween == "\n" then currentLine = word end
		end
		warningMessage = rebuilt
	end
	return warningMessage
end


local wrappedWarningMessage = {}
---@param itemObj InventoryItem
local function wrapWarningMessage(itemObj, warnings, fontType, renamed)

	local maxWidth = getTextManager():MeasureStringX(fontType,"Mod: "..itemObj:getModName())

	wrappedWarningMessage[itemObj] = ""
	for _,msg in pairs(warnings) do
		local wrappedMsg = wrapWarningMessages(getText(msg), fontType, maxWidth)
		wrappedWarningMessage[itemObj] = wrappedWarningMessage[itemObj] .. wrappedMsg .. "\n\n"
	end

	if wrappedWarningMessage[itemObj] ~= "" and (not renamed) then
		wrappedWarningMessage[itemObj] = wrappedWarningMessage[itemObj] .. wrapWarningMessages(getText("IGUI_Rename_Warning"), fontType, maxWidth)
	end
	return wrappedWarningMessage[itemObj]
end


if not biiActive then
	local tooltipRenderOverTime = {item=nil,ticks=0}
	local ISToolTipInv_render = ISToolTipInv.render
	function ISToolTipInv:render()
		if not ISContextMenu.instance or not ISContextMenu.instance.visibleCheck then
			---@type InventoryItem
			local itemObj = self.item
			---@type IsoPlayer|IsoGameCharacter|IsoMovingObject
			local player = self.tooltip:getCharacter()

			if tooltipRenderOverTime.item ~= itemObj then
				tooltipRenderOverTime.item = itemObj
				tooltipRenderOverTime.ticks = 1
			end

			if itemObj and player and instanceof(itemObj, "InventoryItem") and itemObj:getType() == "SkillRecoveryBoundJournal" then

				local journalModData = SRJ.modDataHandler.getDisplayData(itemObj)

				local tooltipStart, skillsRecord, warning = SRJ_generateTooltip(journalModData, player, itemObj)

				local font = getCore():getOptionTooltipFont()
				local fontType = fontDict[font] or UIFont.Medium
				local fontHeight = getTextManager():getFontHeight(fontType)
				local textWidth = math.max(getTextManager():MeasureStringX(fontType, tooltipStart),getTextManager():MeasureStringX(fontType, skillsRecord))
				local textHeight = fontHeight

				if skillsRecord then
					textHeight=(textHeight*0.5)+getTextManager():MeasureStringY(fontType, skillsRecord)
				end

				if tooltipRenderOverTime.item == itemObj then
					tooltipRenderOverTime.ticks = tooltipRenderOverTime.ticks+1
					if tooltipRenderOverTime.ticks < 15 then warning = false end
				end

				if warning then
					local renamed = journalModData.renamedJournal
					warning = wrappedWarningMessage[itemObj] or wrapWarningMessage(itemObj, warning, fontType, renamed)
					textHeight = textHeight+fontHeight+getTextManager():MeasureStringY(fontType, warning)
				end

				textHeight=textHeight+(fontHeight*1.5)

				local journalTooltipWidth = textWidth+fontBounds[font]
				ISToolTipInv_render_Override(self,journalTooltipWidth)

				local tooltipY = self.tooltip:getHeight()-1

				if self.x > 1 and self.y > 1 then
					local yoff = tooltipY + 8
					local bgColor = self.backgroundColor
					local bdrColor = self.borderColor

					self:drawRect(0, tooltipY, journalTooltipWidth, textHeight, math.min(1,bgColor.a+0.4), bgColor.r, bgColor.g, bgColor.b)
					self:drawRectBorder(0, tooltipY, journalTooltipWidth, textHeight, bdrColor.a, bdrColor.r, bdrColor.g, bdrColor.b)
					drawDetailsTooltip(self, tooltipStart, skillsRecord, warning, 15, yoff, fontType)
					yoff = yoff + 12
				end
			else
				ISToolTipInv_render(self)
			end
		end
	end
else
	local Controller = require("EuryTooltipController")
	local provider = { priority = 100 }

	function provider:getRows(ctx)
		local itemObj = ctx.item
		if not (itemObj and instanceof(itemObj, "InventoryItem") and itemObj:getType() == "SkillRecoveryBoundJournal") then return nil end

		local journalModData = SRJ.modDataHandler.getDisplayData(itemObj)
		local tooltipStart, skillsRecord, warning = SRJ_generateTooltip(journalModData, getPlayer(), itemObj)

		local rows = {}
		for line in (tooltipStart.."\n"..skillsRecord):gmatch("[^\n]+") do
			table.insert(rows, { text = line })
		end

		if warning then
			for _,msg in pairs(warning) do
				table.insert(rows, { text = getText(msg), r = 0.9, g = 0.3, b = 0.3 })
			end
			if not journalModData.renamedJournal then
				table.insert(rows, { text = getText("IGUI_Rename_Warning"), r = 0.9, g = 0.3, b = 0.3 })
			end
		end

		return rows
	end

	Controller:registerProvider("SkillRecoveryJournal", provider)
end
