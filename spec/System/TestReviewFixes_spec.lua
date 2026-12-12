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
	end)
end)
