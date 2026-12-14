describe("TestReviewFixes", function()
	before_each(function()
		newBuild()
	end)

	local function findMod(mods, name)
		for _, mod in ipairs(mods or { }) do
			if mod.name == name then
				return mod
			end
			if mod.name == "MinionModifier" and mod.value and mod.value.mod and mod.value.mod.name == name then
				return mod.value.mod
			end
		end
	end

	describe("mod parsing", function()
		it("minions deal no non-lightning damage disables cold damage", function()
			local mods, extra = modLib.parseMod("Minions deal no Non-Lightning Damage")
			assert.is_nil(extra)
			assert.is_not_nil(findMod(mods, "DealNoCold"))
			assert.is_nil(findMod(mods, "DealNoLCold"))
		end)

		it("parses Can't use Helmets", function()
			local mods, extra = modLib.parseMod("Can't use Helmets")
			assert.is_nil(extra)
			assert.is_not_nil(findMod(mods, "CanNotUseHelm"))
		end)

		it("parses generic and 'your' lucky hit damage", function()
			for _, line in ipairs({ "Your Damage with Hits is Lucky", "Damage with Hits is Lucky" }) do
				local mods, extra = modLib.parseMod(line)
				assert.is_nil(extra, line)
				assert.is_not_nil(findMod(mods, "LuckyHitsChance"), line)
			end
			local mods = modLib.parseMod("Fire Damage with Hits is Lucky")
			assert.is_not_nil(findMod(mods, "FireLuckyHitsChance"))
		end)

		it("parses Inevitable Attack Critical Hits as attack-only", function()
			local mods, extra = modLib.parseMod("Inevitable Attack Critical Hits")
			assert.is_nil(extra)
			local mod = findMod(mods, "InevitableCriticalHits")
			assert.is_not_nil(mod)
			assert.are.equals(ModFlag.Attack, mod.flags)
		end)
	end)

	describe("item save/load", function()
		it("keeps explicit mod ranges on items with rune modifiers", function()
			local item = new("Item"):Item([[
				Rarity: Rare
				Test Helm
				Rusted Greathelm
				{rune}+10% to Fire Resistance
				{range:1}+(50-100) to maximum Life
				{range:0}+(10-20)% to Cold Resistance
			]])
			assert.are.equals(1, #item.runeModLines)
			build.itemsTab:AddItem(item, true)

			local xml = { }
			build.itemsTab:Save(xml)
			newBuild()
			build.itemsTab:Load(xml)

			local loaded
			for _, it in pairs(build.itemsTab.items) do
				if it.title == "Test Helm" then
					loaded = it
				end
			end
			assert.is_not_nil(loaded)
			assert.are.equals(1, loaded.explicitModLines[1].range)
			assert.are.equals(0, loaded.explicitModLines[2].range)
		end)
	end)

	describe("import", function()
		it("derives the resistance penalty from the estimated act", function()
			local importTab = build.importTab
			assert.are.equals(1, importTab:GetResistancePenaltyIndexForAct("Act 1"))
			assert.are.equals(3, importTab:GetResistancePenaltyIndexForAct("Act 3"))
			assert.are.equals(6, importTab:GetResistancePenaltyIndexForAct("Act 6"))
			assert.are.equals(7, importTab:GetResistancePenaltyIndexForAct("Endgame"))
			assert.are.equals(4, importTab:GetResistancePenaltyIndexForAct(4))
			assert.are.equals(7, importTab:GetResistancePenaltyIndexForAct(nil))
		end)

		it("matches the act string produced by the build", function()
			build.characterLevel = 1
			build:EstimatePlayerProgress()
			assert.are.equals(1, build.importTab:GetResistancePenaltyIndexForAct(build.Act))
		end)

		local function questVar(info)
			for _, quest in ipairs(data.questRewards) do
				if quest.Info == info then
					return "quest" .. quest.Description .. quest.Area .. quest.Info
				end
			end
		end

		it("estimates quest rewards from the level when the 1.0 API only sends boss faces", function()
			runCallback("OnFrame")
			build.importTab:ImportQuestRewardConfig({ "47 [BrokenFace|Broken Boss Faces]" }, 56)
			local input = build.configTab.input
			assert.is_true(input[questVar("King In The Mists")])
			assert.is_true(input[questVar("Ignagduk")])
			assert.is_false(input[questVar("Lythara")])
			assert.are.equals(47, build.configTab.placeholder.configBossFaceBroken)
			runCallback("OnFrame")
			assert.are.equals(60, build.calcsTab.mainOutput.Spirit)
		end)

		it("leaves quest rewards alone without reward stats or a level", function()
			local var = questVar("King In The Mists")
			build.configTab.input[var] = true
			build.importTab:ImportQuestRewardConfig({ "47 [BrokenFace|Broken Boss Faces]" })
			assert.is_true(build.configTab.input[var])
		end)
	end)

	describe("rage", function()
		it("parses 1.0 Rage lines", function()
			local lines = {
				{ "Gain 8 Rage when you use a Life Flask", "Condition:CanGainRage" },
				{ "Gain 1 Rage when your Hit Ignites a target", "Condition:CanGainRage" },
				{ "Gain 3 Rage when you summon a Totem", "Condition:CanGainRage" },
				{ "Gain 30 Rage when any Life Flask effect ends if you have at least 200 Strength", "Condition:CanGainRage" },
				{ "Regenerate 1 Rage per second per 4 Rage spent Recently", "Condition:CanGainRage" },
				{ "30% less effects of Rage", "RageEffect" },
				{ "200% faster start of inherent Rage loss", "InherentRageLossStart" },
				{ "+15 maximum Rage if you've used a Skill that Requires Glory in the past 20 seconds", "MaximumRage" },
				{ "Every five Rage also grants you 2% increased Minion Attack Speed", "Speed" },
				{ "Prevent 0.5% of Life Loss from Hits per Rage, up to a maximum of 50%, then lose that much Life over 4 seconds", "LifeLossPrevented" },
				{ "Every Rage also grants 1 Life Regeneration per second", "LifeRegen" },
				{ "Lose all Rage when you use a Warcry to empower 1 additional Attack per 15 Rage Lost", "ExtraEmpoweredAttacks" },
			}
			for _, case in ipairs(lines) do
				local mods, extra = modLib.parseMod(case[1])
				assert.is_nil(extra, case[1])
				assert.is_not_nil(findMod(mods, case[2]), case[1])
			end
			local mods = modLib.parseMod("30% less effects of Rage")
			assert.are.equals("MORE", findMod(mods, "RageEffect").type)
			assert.are.equals(-30, findMod(mods, "RageEffect").value)
		end)

		it("applies less effect of Rage and Rage life loss prevention", function()
			build.configTab.input.customMods = "Gain 1 Rage on Melee Hit\n30% less effects of Rage\nPrevent 0.5% of Life Loss from Hits per Rage, up to a maximum of 50%, then lose that much Life over 4 seconds"
			build.configTab.input.multiplierRage = 30
			build.configTab:BuildModList()
			runCallback("OnFrame")
			assert.are.equals(30, build.calcsTab.mainOutput.Rage)
			assert.are.equals(21, build.calcsTab.mainOutput.RageEffect)
			assert.are.equals(15, build.calcsTab.mainEnv.player.modDB:Sum("BASE", nil, "LifeLossPrevented"))
		end)

		it("supports Dreadroar's Warcry recovery and the Feral keystone", function()
			local mods, extra = modLib.parseMod("Recover 1% of maximum Life per maximum Rage over 4 seconds when you Warcry while at maximum Rage")
			assert.is_nil(extra)
			assert.are.equals(0.25, findMod(mods, "LifeRegenPercent").value)
			mods, extra = modLib.parseMod("Feral")
			assert.is_nil(extra)
			assert.is_not_nil(findMod(mods, "ShapeshiftWithMartialMeleeWeapons"))
			assert.is_not_nil(findMod(mods, "CannotDualWield"))
		end)

		it("lets Feral use Shapeshifting Skills with a Martial Melee Weapon", function()
			build.itemsTab:CreateDisplayItemFromRaw([[
				New Item
				Wooden Club
			]])
			build.itemsTab:AddDisplayItem()
			build.skillsTab:PasteSocketGroup("Furious Slam 20/0  1")
			build.mainSocketGroup = 1
			runCallback("OnFrame")
			assert.is_not_nil(build.calcsTab.mainEnv.player.mainSkill.disableReason)
			build.configTab.input.customMods = "Feral"
			build.configTab:BuildModList()
			build.buildFlag = true
			runCallback("OnFrame")
			assert.is_nil(build.calcsTab.mainEnv.player.mainSkill.disableReason)
		end)

		it("supports Medved's Felling attack speed per 5 Rage", function()
			build.itemsTab:CreateDisplayItemFromRaw([[
				New Item
				Shortsword
			]])
			build.itemsTab:AddDisplayItem()
			build.skillsTab:PasteSocketGroup("Bloodied Blade 20/0  1")
			build.mainSocketGroup = 1
			runCallback("OnFrame")
			local base = build.calcsTab.mainOutput.Speed
			build.skillsTab:PasteSocketGroup("Bloodied Blade 20/0  1\nMedved's Felling 1/0  1")
			build.mainSocketGroup = 2
			build.configTab.input.multiplierRage = 20
			build.configTab:BuildModList()
			build.buildFlag = true
			runCallback("OnFrame")
			assert.is_true(build.calcsTab.mainEnv.player.modDB:Flag(nil, "Condition:CanGainRage"))
			assert.are.equals(20, build.calcsTab.mainOutput.Rage)
			-- 20 Rage: 5% increased Attack Speed per 5 Rage = 20% increased, on top of 20% more from Rage damage (not speed)
			assert.is_true(build.calcsTab.mainOutput.Speed > base * 1.15)
		end)
	end)

	describe("worldcutter", function()
		it("gains 150% more damage per additional stage and counts as a melee area attack", function()
			build.itemsTab:CreateDisplayItemFromRaw([[
				New Item
				Corroded Longsword
			]])
			build.itemsTab:AddDisplayItem()
			build.skillsTab:PasteSocketGroup("Worldcutter 20/0  1")
			build.mainSocketGroup = 1
			runCallback("OnFrame")
			local mainSkill = build.calcsTab.mainEnv.player.mainSkill
			assert.are.equals("Worldcutter", mainSkill.activeEffect.grantedEffect.name)
			assert.is_nil(mainSkill.disableReason)
			assert.is_true(mainSkill.activeEffect.statSet.skillFlags.melee)
			assert.is_true(mainSkill.activeEffect.statSet.skillFlags.area)
			assert.is_true(mainSkill.activeEffect.statSet.skillFlags.multiStage)
			local oneStage = build.calcsTab.mainOutput.AverageDamage
			assert.is_true(oneStage > 0)

			local gem = build.skillsTab.socketGroupList[1].gemList[1]
			gem.skillStageCount = 3
			build.buildFlag = true
			runCallback("OnFrame")
			-- two additional stages: 1 + 2 * 150% = 4 times the damage (AverageDamage rounds the weapon's low base damage)
			local skill3 = build.calcsTab.mainEnv.player.mainSkill
			assert.are.equals(300, skill3.skillModList:Sum("MORE", skill3.skillCfg, "Damage"))
			assert.is_near(oneStage * 4, build.calcsTab.mainOutput.AverageDamage, oneStage * 0.05)

			-- stages are capped at the skill's maximum of 3
			gem.skillStageCount = 5
			build.buildFlag = true
			runCallback("OnFrame")
			local skill5 = build.calcsTab.mainEnv.player.mainSkill
			assert.are.equals(300, skill5.skillModList:Sum("MORE", skill5.skillCfg, "Damage"))
		end)
	end)

	describe("herald of blood", function()
		it("grants increased Magnitude of Bleeding you inflict", function()
			build.itemsTab:CreateDisplayItemFromRaw([[
				New Item
				Corroded Longsword
			]])
			build.itemsTab:AddDisplayItem()
			build.skillsTab:PasteSocketGroup("Herald of Blood 20/0  1")
			runCallback("OnFrame")
			local modDB = build.calcsTab.mainEnv.player.modDB
			assert.are.equals(26, modDB:Sum("INC", { keywordFlags = KeywordFlag.Bleed }, "AilmentMagnitude"))
			assert.are.equals(0, modDB:Sum("INC", { keywordFlags = KeywordFlag.Poison }, "AilmentMagnitude"))
		end)
	end)

	describe("weapon set points", function()
		it("does not count weapon set ascendancy nodes as weapon set passives", function()
			local spec = build.spec
			local ascNode
			for _, node in pairs(spec.nodes) do
				if node.ascendancyName and node.type ~= "AscendClassStart" and not node.isMultipleChoiceOption then
					ascNode = node
					break
				end
			end
			assert.is_not_nil(ascNode)
			ascNode.allocMode = 1
			spec.allocNodes[ascNode.id] = ascNode
			local _, ascUsed, _, _, weaponSet1Used = spec:CountAllocNodes()
			assert.are.equals(1, ascUsed)
			assert.are.equals(0, weaponSet1Used)
			spec.allocNodes[ascNode.id] = nil
			ascNode.allocMode = nil
		end)
	end)
end)
