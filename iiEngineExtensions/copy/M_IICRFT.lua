-- iiEngineExtensions component: HLA-style crafting UI.
-- Lua API: II_Craft_Open({ itemType = n, recipes = "IICRAFT", title = ... })
-- Lists the selected character's inventory items, +/- per slot, Craft matches a 2DA.
-- Requires EEex; start the game with InfinityLoader.exe.

(function()

	-- print() goes to InfinityLoader. Do NOT call Infinity_DisplayString here:
	-- M_*.lua runs during early UI init; DisplayString can AV (0xC0000005).
	local function announce(msg)
		print("[iiEECraft] " .. tostring(msg))
	end

	announce("loading M_IICRFT.lua...")

	if not EEex_Active then
		announce("EEex not active — start the game with InfinityLoader.exe")
		return
	end

	local NUM_SLOTS = 39
	local FLAG_IDENTIFIED = 0x1
	local MENU_NAME = "II_CRAFT"
	local MENU_RESREF = "II_CRAFT"
	local DEFAULT_RECIPES = "IICRAFT"

	local TAG = "[iiEECraft] "

	iiCraft = {
		rows = {},
		description = "",
		title = "Crafting",
		status = "",
		craftLabel = "Craft",
		cancelLabel = "Cancel",
	}
	iiCraftSelection = nil

	local state = {
		sprite = nil,
		itemType = nil,
		recipes = DEFAULT_RECIPES,
		outcome = nil,
		menuLoaded = false,
		rebuildFrames = 0,
		expectResref = nil,
		expectCount = 0,
	}

	local function dbg(msg)
		announce(msg)
	end

	local function trim(s)
		if type(s) ~= "string" then
			return ""
		end
		s = s:match("^%s*(.-)%s*$") or s
		s = s:gsub("%z", "")
		return s
	end

	local function upperResref(s)
		s = trim(s)
		if s == "" then
			return ""
		end
		s = s:gsub("%.[iI][tT][mM]$", "")
		return s:upper()
	end

	local function isBlankToken(s)
		s = trim(s)
		return s == "" or s == "*" or s == "-1"
	end

	local function tokenToNumber(s, defaultValue)
		if isBlankToken(s) then
			return defaultValue
		end
		return tonumber(s) or defaultValue
	end

	local function fetchString(strref)
		if type(strref) ~= "number" or strref < 0 then
			return ""
		end
		local ok, text = pcall(function()
			return Infinity_FetchString(strref)
		end)
		if ok and type(text) == "string" then
			return text
		end
		return ""
	end

	local function resrefToString(value)
		if value == nil then
			return ""
		end
		if type(value) == "string" then
			return upperResref(value)
		end
		local ok, s = pcall(function()
			return value:get()
		end)
		if ok and type(s) == "string" then
			return upperResref(s)
		end
		ok, s = pcall(function()
			return value.m_pchData:get()
		end)
		if ok and type(s) == "string" then
			return upperResref(s)
		end
		ok, s = pcall(function()
			local ptr = EEex_UDToPtr(value)
			local chars = {}
			for i = 0, 7 do
				local b = EEex_ReadU8(ptr + i)
				if b == 0 then
					break
				end
				chars[#chars + 1] = string.char(b)
			end
			return table.concat(chars)
		end)
		if ok and type(s) == "string" then
			return upperResref(s)
		end
		return ""
	end

	local function itemResref(item)
		pcall(function()
			item:Demand()
		end)
		local attempts = {
			function() return item.pRes.resref end,
			function() return item.resref end,
			function() return item.m_resref end,
		}
		for i = 1, #attempts do
			local ok, field = pcall(attempts[i])
			if ok then
				local s = resrefToString(field)
				if s ~= "" then
					return s
				end
			end
		end
		return ""
	end

	local function itemHeader(item)
		local ok, header = pcall(function()
			pcall(function()
				item:Demand()
			end)
			return item.pRes.pHeader
		end)
		if ok then
			return header
		end
		return nil
	end

	local function slotItem(items, slot)
		local item = nil
		pcall(function()
			item = items:get(slot)
		end)
		if item == nil then
			pcall(function()
				item = items[slot]
			end)
		end
		return item
	end

	local function itemIdentified(item)
		local ok, flags = pcall(function()
			return item.m_flags
		end)
		if not ok or type(flags) ~= "number" then
			return true
		end
		return EEex_BAnd(flags, FLAG_IDENTIFIED) ~= 0
	end

	local function itemStack(item, header)
		local ok, count = pcall(function()
			return item.m_useCount1
		end)
		if ok and type(count) == "number" and count > 0 then
			return count
		end
		local maxStack = 1
		if header ~= nil then
			pcall(function()
				maxStack = header.maxStackable
			end)
		end
		if type(maxStack) == "number" and maxStack > 1 then
			return 1
		end
		return 1
	end

	local function resolveSprite()
		local sprite = nil
		pcall(function()
			sprite = EEex_Sprite_GetSelected()
		end)
		if sprite == nil then
			pcall(function()
				sprite = EEex_Sprite_GetInPortrait(0)
			end)
		end
		if sprite ~= nil and type(EEex_GameObject_IsSprite) == "function" then
			if not EEex_GameObject_IsSprite(sprite) then
				return nil
			end
		end
		return sprite
	end

	---------------------------------------------------------------------------
	-- Inventory mutation (Lua / actions only — no JIT trampolines)
	---------------------------------------------------------------------------

	local function destroySlot(sprite, slot, resref)
		local ok = pcall(function()
			sprite:DestroyItemInSlot(slot, 0)
		end)
		if ok then
			return true
		end
		-- Fallback: destroy one copy by resref (not slot-specific).
		if type(resref) == "string" and resref ~= "" then
			local cmd = string.format('DestroyItem("%s")', resref)
			if type(EEex_Action_ExecuteResponseStringOnAIBaseInstantly) == "function" then
				ok = pcall(function()
					EEex_Action_ExecuteResponseStringOnAIBaseInstantly(cmd, sprite)
				end)
				if ok then
					return true
				end
			end
			ok = pcall(function()
				C:Eval(cmd)
			end)
			if ok then
				return true
			end
		end
		dbg("DestroyItemInSlot failed for slot " .. tostring(slot))
		return false
	end

	local function setStackCount(item, newCount)
		local ok = pcall(function()
			item.m_useCount1 = newCount
		end)
		if ok then
			pcall(function()
				item:SetUsageCount(0, newCount)
			end)
			return true
		end
		return false
	end

	local function giveItem(sprite, resref, qty)
		if resref == "" or qty < 1 then
			return false
		end
		local cmd = string.format('GiveItemCreate("%s",Myself,%d,0,0)', resref, qty)
		if type(EEex_Action_ExecuteResponseStringOnAIBaseInstantly) == "function" then
			local ok = pcall(function()
				EEex_Action_ExecuteResponseStringOnAIBaseInstantly(cmd, sprite)
			end)
			if ok then
				pcall(function()
					sprite:UpdateLuaEquipment()
				end)
				return true
			end
		end
		local ok = pcall(function()
			C:Eval(cmd)
		end)
		if not ok then
			dbg("GiveItemCreate failed for " .. resref)
		end
		pcall(function()
			sprite:UpdateLuaEquipment()
		end)
		return ok
	end

	local function countResrefInInventory(sprite, resref)
		resref = upperResref(resref)
		if sprite == nil or resref == "" then
			return 0
		end
		local total = 0
		local items = nil
		pcall(function()
			items = sprite.m_equipment.m_items
		end)
		if items == nil then
			return 0
		end
		for slot = 0, NUM_SLOTS - 1 do
			local item = slotItem(items, slot)
			if item ~= nil and itemResref(item) == resref then
				total = total + itemStack(item, itemHeader(item))
			end
		end
		return total
	end

	---------------------------------------------------------------------------
	-- 2DA recipes
	---------------------------------------------------------------------------

	local function loadRecipes(resref)
		resref = upperResref(resref)
		if resref == "" then
			resref = DEFAULT_RECIPES
		end
		if type(EEex_Resource_Load2DA) ~= "function" then
			dbg("EEex_Resource_Load2DA missing; cannot load " .. resref)
			return {}
		end
		local array = nil
		local ok = pcall(function()
			array = EEex_Resource_Load2DA(resref)
		end)
		if not ok or array == nil then
			dbg("failed to load recipe 2DA " .. resref)
			return {}
		end

		local function col(label)
			local idx = -1
			pcall(function()
				idx = array:findColumnLabel(label)
			end)
			return idx
		end

		local colIng1 = col("ING1")
		local colQty1 = col("QTY1")
		local colIng2 = col("ING2")
		local colQty2 = col("QTY2")
		local colIng3 = col("ING3")
		local colQty3 = col("QTY3")
		local colResult = col("RESULT")
		local colRqty = col("RQTY")
		local colSuccess = col("SUCCESS")
		local colSuccessSnd = col("SUCCESS_SND")

		if colIng1 < 0 or colResult < 0 then
			dbg("recipe 2DA " .. resref .. " missing ING1/RESULT columns")
			return {}
		end

		local maxX, maxY = -1, -1
		pcall(function()
			maxX, maxY = array:getMaxIndices()
		end)
		if type(maxY) ~= "number" or maxY < 0 then
			return {}
		end

		local function cell(c, y)
			if type(c) ~= "number" or c < 0 then
				return ""
			end
			local val = ""
			pcall(function()
				val = array:getAtPoint(c, y)
			end)
			return val or ""
		end

		local function addIngredient(list, ingCol, qtyCol, y)
			local ing = upperResref(cell(ingCol, y))
			if ing == "" or ing == "*" then
				return
			end
			local qty = tokenToNumber(cell(qtyCol, y), 1)
			if qty < 1 then
				return
			end
			list[#list + 1] = { resref = ing, qty = qty }
		end

		local recipes = {}
		for y = 0, maxY do
			local result = upperResref(cell(colResult, y))
			if result ~= "" and result ~= "*" then
				local ings = {}
				addIngredient(ings, colIng1, colQty1, y)
				addIngredient(ings, colIng2, colQty2, y)
				addIngredient(ings, colIng3, colQty3, y)
				if #ings > 0 then
					local rqty = tokenToNumber(cell(colRqty, y), 1)
					if rqty < 1 then
						rqty = 1
					end
					local successSnd = upperResref(cell(colSuccessSnd, y))
					if successSnd == "*" then
						successSnd = ""
					end
					recipes[#recipes + 1] = {
						ingredients = ings,
						result = result,
						rqty = rqty,
						success = tokenToNumber(cell(colSuccess, y), -1),
						successSnd = successSnd,
					}
				end
			end
		end
		return recipes
	end

	local function selectedBag(rows)
		local bag = {}
		for i = 1, #rows do
			local row = rows[i]
			local n = row.count or 0
			if n > 0 and row.resref ~= nil and row.resref ~= "" then
				bag[row.resref] = (bag[row.resref] or 0) + n
			end
		end
		return bag
	end

	local function recipeBag(recipe)
		local bag = {}
		for i = 1, #recipe.ingredients do
			local ing = recipe.ingredients[i]
			bag[ing.resref] = (bag[ing.resref] or 0) + ing.qty
		end
		return bag
	end

	local function bagsEqual(a, b)
		for k, v in pairs(a) do
			if (b[k] or 0) ~= v then
				return false
			end
		end
		for k, v in pairs(b) do
			if (a[k] or 0) ~= v then
				return false
			end
		end
		return true
	end

	local function matchRecipe(rows, recipes)
		local selected = selectedBag(rows)
		local any = false
		for _ in pairs(selected) do
			any = true
			break
		end
		if not any then
			return nil
		end
		for i = 1, #recipes do
			if bagsEqual(selected, recipeBag(recipes[i])) then
				return recipes[i]
			end
		end
		return nil
	end

	---------------------------------------------------------------------------
	-- Inventory listing
	---------------------------------------------------------------------------

	local function describeItem(item, header, identified)
		if header == nil then
			return ""
		end
		local strref = -1
		if identified then
			pcall(function()
				strref = header.identifiedDescription
			end)
			if type(strref) ~= "number" or strref < 0 then
				pcall(function()
					strref = header.genericDescription
				end)
			end
		else
			pcall(function()
				strref = header.genericDescription
			end)
		end
		return fetchString(strref)
	end

	local function itemDisplayName(item, header, identified)
		if header == nil then
			return itemResref(item)
		end
		local strref = -1
		if identified then
			pcall(function()
				strref = header.identifiedName
			end)
			if type(strref) ~= "number" or strref < 0 then
				pcall(function()
					strref = header.genericName
				end)
			end
		else
			pcall(function()
				strref = header.genericName
			end)
		end
		local name = fetchString(strref)
		if name == "" then
			name = itemResref(item)
		end
		return name
	end

	local function itemIcon(header, fallback)
		if header == nil then
			return fallback
		end
		local icon = ""
		pcall(function()
			icon = resrefToString(header.itemIcon)
		end)
		if icon == "" then
			icon = fallback
		end
		return icon
	end

	local function scanRows(sprite, itemType)
		local rows = {}
		if sprite == nil then
			return rows
		end
		local items = nil
		pcall(function()
			items = sprite.m_equipment.m_items
		end)
		if items == nil then
			return rows
		end

		for slot = 0, NUM_SLOTS - 1 do
			local item = slotItem(items, slot)
			if item ~= nil then
				local header = itemHeader(item)
				local typeOk = true
				if itemType ~= nil then
					local it = nil
					if header ~= nil then
						pcall(function()
							it = header.itemType
						end)
					end
					typeOk = (it == itemType)
				end
				if typeOk then
					local resref = itemResref(item)
					if resref ~= "" then
						local identified = itemIdentified(item)
						rows[#rows + 1] = {
							icon = itemIcon(header, resref),
							name = itemDisplayName(item, header, identified),
							count = 0,
							stack = itemStack(item, header),
							resref = resref,
							slot = slot,
							description = describeItem(item, header, identified),
						}
					end
				end
			end
		end
		return rows
	end

	local function selectedTotal(rows)
		local n = 0
		for i = 1, #rows do
			n = n + (rows[i].count or 0)
		end
		return n
	end

	local function refreshStatus()
		local n = selectedTotal(iiCraft.rows)
		if n == 0 then
			iiCraft.status = "Select ingredients"
		elseif n == 1 then
			iiCraft.status = "1 item selected"
		else
			iiCraft.status = n .. " items selected"
		end
	end

	local function setDescriptionFromSelection()
		if state.outcome ~= nil then
			iiCraft.description = state.outcome
			return
		end
		local idx = iiCraftSelection
		if type(idx) == "number" and iiCraft.rows[idx] ~= nil then
			local text = iiCraft.rows[idx].description
			if text == nil or text == "" then
				text = iiCraft.rows[idx].name or ""
			end
			iiCraft.description = text
			return
		end
		if #iiCraft.rows == 0 then
			iiCraft.description = "No matching items in this character's inventory."
		else
			iiCraft.description = "Choose items with + / -, then press Craft."
		end
	end

	local function rebuildRows()
		iiCraft.rows = scanRows(state.sprite, state.itemType)
		iiCraftSelection = nil
		refreshStatus()
		setDescriptionFromSelection()
	end

	-- GiveItemCreate can leave m_equipment / pRes one frame behind for brand-new stacks.
	-- Keep rescanning briefly so the result appears without closing the menu.
	local function scheduleInventoryRefresh(expectResref, expectCount)
		state.expectResref = upperResref(expectResref)
		state.expectCount = expectCount or 0
		state.rebuildFrames = 18
	end

	local function clearInventoryRefresh()
		state.rebuildFrames = 0
		state.expectResref = nil
		state.expectCount = 0
	end

	function II_Craft_StatusText()
		if state.rebuildFrames > 0 then
			state.rebuildFrames = state.rebuildFrames - 1
			local outcome = state.outcome
			rebuildRows()
			state.outcome = outcome
			setDescriptionFromSelection()
			local seen = false
			if state.expectResref ~= nil and state.expectResref ~= "" then
				seen = countResrefInInventory(state.sprite, state.expectResref) >= state.expectCount
			end
			if seen or state.rebuildFrames <= 0 then
				clearInventoryRefresh()
			end
		end
		return iiCraft.status
	end

	local function consumeSelection(sprite, rows)
		for i = 1, #rows do
			local row = rows[i]
			local take = row.count or 0
			if take > 0 then
				local items = sprite.m_equipment.m_items
				local item = slotItem(items, row.slot)
				if item == nil then
					dbg("missing item in slot " .. tostring(row.slot) .. " while consuming")
				else
					local have = itemStack(item, itemHeader(item))
					local remain = have - take
					if remain < 1 then
						destroySlot(sprite, row.slot, row.resref)
					else
						setStackCount(item, remain)
					end
				end
			end
		end
	end

	local function outcomeText(recipe, success)
		if success then
			if recipe ~= nil then
				local text = fetchString(recipe.success)
				if text ~= "" then
					return text
				end
			end
			return "The items combine successfully."
		end
		return "Nothing happens."
	end

	---------------------------------------------------------------------------
	-- Menu lifecycle
	---------------------------------------------------------------------------

	local function loadMenu()
		if type(EEex_Menu_LoadFile) ~= "function" then
			dbg("EEex_Menu_LoadFile missing; install/update EEex.")
			return false
		end
		local ok, err = pcall(function()
			EEex_Menu_LoadFile(MENU_RESREF)
		end)
		if not ok then
			dbg("failed to load " .. MENU_RESREF .. ".MENU: " .. tostring(err))
			return false
		end
		state.menuLoaded = true
		return true
	end

	local function ensureMenuLoaded()
		if state.menuLoaded then
			return true
		end
		return loadMenu()
	end

	function II_Craft_OnOpen()
		if iiCraftSelection == nil then
			setDescriptionFromSelection()
		end
	end

	function II_Craft_OnClose()
		state.outcome = nil
		clearInventoryRefresh()
	end

	function II_Craft_PlusMinusFrame(cell, rowNumber)
		local row = iiCraft.rows[rowNumber]
		if row == nil then
			return 3
		end
		if cell == 3 then
			if (row.count or 0) < (row.stack or 0) then
				return 0
			end
			return 3
		end
		if (row.count or 0) > 0 then
			return 0
		end
		return 3
	end

	function II_Craft_OnListClick()
		local idx = iiCraftSelection
		if type(idx) ~= "number" or iiCraft.rows[idx] == nil then
			return
		end
		local cell = cellNumber
		cellNumber = nil
		state.outcome = nil
		if cell == 3 then
			if II_Craft_PlusMinusFrame(3, idx) ~= 3 then
				Infinity_PlaySound("GAM_09")
				iiCraft.rows[idx].count = iiCraft.rows[idx].count + 1
			end
		elseif cell == 4 then
			if II_Craft_PlusMinusFrame(4, idx) ~= 3 then
				Infinity_PlaySound("GAM_09")
				iiCraft.rows[idx].count = iiCraft.rows[idx].count - 1
			end
		end
		refreshStatus()
		setDescriptionFromSelection()
	end

	function II_Craft_OnCraft()
		local sprite = state.sprite
		if sprite == nil then
			state.outcome = "No character is selected."
			setDescriptionFromSelection()
			return
		end

		local recipes = loadRecipes(state.recipes)
		local recipe = matchRecipe(iiCraft.rows, recipes)
		if recipe == nil then
			state.outcome = outcomeText(nil, false)
			if selectedTotal(iiCraft.rows) == 0 then
				state.outcome = "Select ingredients with + before crafting."
			elseif #recipes == 0 then
				state.outcome = "No recipes are defined."
			end
			setDescriptionFromSelection()
			return
		end

		consumeSelection(sprite, iiCraft.rows)
		-- Consume may remove stacks of the result if it was also an ingredient.
		local before = countResrefInInventory(sprite, recipe.result)
		giveItem(sprite, recipe.result, recipe.rqty)
		if recipe.successSnd ~= nil and recipe.successSnd ~= "" then
			Infinity_PlaySound(recipe.successSnd)
		end
		state.outcome = outcomeText(recipe, true)
		rebuildRows()
		scheduleInventoryRefresh(recipe.result, before + recipe.rqty)
		setDescriptionFromSelection()
	end

	function II_Craft_Open(opts)
		if type(opts) == "string" then
			opts = { recipes = opts }
		elseif type(opts) ~= "table" then
			opts = {}
		end

		if not ensureMenuLoaded() then
			announce("II_Craft_Open: menu failed to load (is II_CRAFT.MENU in override?)")
			return false
		end

		local sprite = resolveSprite()
		if sprite == nil then
			dbg("II_Craft_Open: no selected sprite")
			return false
		end

		state.sprite = sprite
		state.itemType = opts.itemType
		if type(state.itemType) ~= "number" then
			state.itemType = nil
		end
		state.recipes = opts.recipes or DEFAULT_RECIPES
		state.outcome = nil
		clearInventoryRefresh()

		if type(opts.title) == "number" then
			iiCraft.title = fetchString(opts.title)
			if iiCraft.title == "" then
				iiCraft.title = "Crafting"
			end
		elseif type(opts.title) == "string" and opts.title ~= "" then
			iiCraft.title = opts.title
		else
			iiCraft.title = "Crafting"
		end
		if type(opts.craftLabel) == "string" then
			iiCraft.craftLabel = opts.craftLabel
		end
		if type(opts.cancelLabel) == "string" then
			iiCraft.cancelLabel = opts.cancelLabel
		end

		rebuildRows()

		local already = false
		pcall(function()
			already = Infinity_IsMenuOnStack(MENU_NAME)
		end)
		if already then
			pcall(function()
				Infinity_PopMenu(MENU_NAME)
			end)
		end
		Infinity_PushMenu(MENU_NAME)
		return true
	end

	function II_Craft_Close()
		pcall(function()
			if Infinity_IsMenuOnStack(MENU_NAME) then
				Infinity_PopMenu(MENU_NAME)
			end
		end)
	end

	local function install()
		if rawget(_G, "iiEE_Craft_HookInstalled") then
			announce("already installed")
			return
		end
		if type(EEex_Menu_AddAfterMainFileLoadedListener) == "function" then
			EEex_Menu_AddAfterMainFileLoadedListener(function()
				state.menuLoaded = false
				pcall(loadMenu)
			end)
			-- UI.MENU may already be loaded when this M_ file runs; load now too.
			pcall(loadMenu)
		else
			pcall(loadMenu)
		end
		_G.iiEE_Craft_HookInstalled = true
		announce("Crafting UI installed.")
	end

	local okInstall, errInstall = pcall(install)
	if not okInstall then
		announce("install failed: " .. tostring(errInstall))
	end

end)()
