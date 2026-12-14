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
