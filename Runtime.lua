local addonName, ns = ...
local events = CreateFrame("Frame")

local function copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = copy(child) end
	return result
end

local function import(db, legacy, keys)
	if db.legacyImported or type(legacy) ~= "table" then return end
	for _, key in ipairs(keys) do
		if db[key] == nil and type(legacy[key]) == "table" then db[key] = copy(legacy[key]) end
	end
	db.legacyImported = true
end

function ns.AnnouncementNotice(message)
	DEFAULT_CHAT_FRAME:AddMessage("Doctor's Titan Extensions: " .. message)
end

local function importBandages(db, legacy, previouslyImported)
	if db.bandageImported or type(legacy) ~= "table" or type(legacy.smartConsumables) ~= "table" then return end
	if type(db.smartConsumables) ~= "table" then db.smartConsumables = {} end
	local target, source = db.smartConsumables, legacy.smartConsumables
	-- Separate marker upgrades accounts that already imported food/water in v0.1.0.
	for _, key in ipairs({ "bandageEnabled", "bandageTarget", "bandageIcon", "lastBandage", "lastBandageIcon" }) do
		if previouslyImported or target[key] == nil then target[key] = copy(source[key]) end
	end
	if type(target.records) ~= "table" then target.records = {} end
	if type(source.records) == "table" then
		for token, record in pairs(source.records) do
			if type(record) == "table" and record.kind == "bandage" then
				local previous = target.records[token]
				-- v0.1.0 copied inert bandage records that the old owner could subsequently advance.
				if previous == nil or (previouslyImported
					and ns.CanReconcileLegacyBandageRecord(token, previous, record)) then
					target.records[token] = copy(record)
				end
			end
		end
	end
	if type(target.entries) ~= "table" then target.entries = {} end
	if type(source.entries) == "table" and target.entries.bandage == nil then
		local token = source.entries.bandage
		local record = token and target.records[token]
		if type(record) == "table" and record.kind == "bandage" then target.entries.bandage = copy(token) end
	end
	db.bandageImported = true
end

local function initialize()
	if ns.Ready then return end
	if type(DoctorsTitanExtensionsDB) ~= "table" then DoctorsTitanExtensionsDB = {} end
	if type(DoctorsTitanExtensionsCharacterDB) ~= "table" then DoctorsTitanExtensionsCharacterDB = {} end
	-- At login all enabled addons' SavedVariables have loaded, regardless of TOC order.
	local previouslyImported = DoctorsTitanExtensionsDB.legacyImported == true
	import(DoctorsTitanExtensionsDB, ForeverMacroManagerDB, { "smartConsumables", "foodBuffs" })
	importBandages(DoctorsTitanExtensionsDB, ForeverMacroManagerDB, previouslyImported)
	import(DoctorsTitanExtensionsCharacterDB, ForeverMacroManagerCharacterDB, { "specGear" })
	ns.Ready = true
	ns.AnnouncementConfig = DoctorsTitanExtensionsDB
	ns.InitializeSmartConsumables()
	ns.InitializeFoodBuffs()
	ns.InitializeSpecGear()
	ns.InitializeRaidConsumables()
	ns.InitializeRaidBuffs()
	ns.RegisterSettings()
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", initialize)

SLASH_DOCTORSTITANEXTENSIONS1 = "/dte"
SlashCmdList.DOCTORSTITANEXTENSIONS = function()
	if ns.SettingsCategory then Settings.OpenToCategory(ns.SettingsCategory:GetID()) end
end

ns.AddonName = addonName
