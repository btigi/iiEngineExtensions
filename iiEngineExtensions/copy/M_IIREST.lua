-- iiEngineExtensions component: RestAttempted() / DenyRest()
-- TRIGGER.IDS 0x4113, ACTION.IDS 489 (instant).
-- A player rest-button click runs the master script (BALDUR.BCS) immediately.
-- That covers the world screen, character record, inventory, mage book,
-- priest book, and options screen: the last four share one button function.
-- RestAttempted() is true for that pass. DenyRest() cancels the rest.
-- If the trigger is not tested, the click is cancelled.
-- Action 96 Rest(), RestParty(), and inn rests are not hooked.
-- Requires EEex; start the game with InfinityLoader.exe.

(function()

	if not EEex_Active then
		error("[iiEERestAttempt] EEex not active.\n\nDid you forget to start the game with InfinityLoader.exe?")
	end

	local TRIGGER_ID = 0x4113
	local ACTION_ID = 489

	local STATE_IDLE = 0
	local STATE_LIVE = 1

	local KIND_WORLD = 1
	local KIND_CHARACTER = 2
	local KIND_WIZ = 3
	local KIND_INFINITY = 4

	-- CInfGame master-script object id. +0x4AC is the AI-round timer: a non-zero
	-- value makes ProcessAI run pending triggers instead of skipping them.
	-- +0x3F8 is the current action id. Confirmed against ProcessAI.
	local MASTER_ID_OFFSET = 0x968C
	local AI_TIMER_OFFSET = 0x4AC
	local ACTION_ID_OFFSET = 0x3F8
	local PROCESS_AI_SLOT = 0x110

	local state = STATE_IDLE
	local denied = false
	local seen = false
	local processAIAddr = nil

	local function readU32(addr)
		local b0 = EEex_ReadU8(addr)
		local b1 = EEex_ReadU8(addr + 1)
		local b2 = EEex_ReadU8(addr + 2)
		local b3 = EEex_ReadU8(addr + 3)
		return b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
	end

	local function asSigned32(u)
		if u >= 0x80000000 then
			return u - 0x100000000
		end
		return u
	end

	local function bytesMatch(addr, bytes)
		for i = 1, #bytes do
			if EEex_ReadU8(addr + i - 1) ~= bytes[i] then
				return false
			end
		end
		return true
	end

	local function findPattern(start, size, bytes)
		local last = size - #bytes
		for off = 0, last do
			if bytesMatch(start + off, bytes) then
				return start + off
			end
		end
		return nil
	end

	-- LuaJIT %X only accepts values below 2^32. Game addresses do not fit.
	local function hexAddr(n)
		if type(n) ~= "number" then
			return tostring(n)
		end
		local hi = math.floor(n / 4294967296)
		local lo = math.floor(n % 4294967296)
		if hi == 0 then
			return string.format("%X", lo)
		end
		return string.format("%X%08X", hi, lo)
	end

	local function expectBytes(addr, name, bytes)
		for i = 1, #bytes do
			local got = EEex_ReadU8(addr + i - 1)
			local want = bytes[i]
			if got ~= want then
				error(string.format(
					"[iiEERestAttempt] Unexpected prologue at %s (0x%s) byte %d: %02X != %02X - unsupported build.",
					name, hexAddr(addr), i - 1, got, want))
			end
		end
	end

	local function writeU32(addr, value)
		value = value % 4294967296
		EEex_Write8(addr, value % 256)
		EEex_Write8(addr + 1, math.floor(value / 256) % 256)
		EEex_Write8(addr + 2, math.floor(value / 65536) % 256)
		EEex_Write8(addr + 3, math.floor(value / 16777216) % 256)
	end

	local function actionId(masterPtr)
		local low = EEex_ReadU8(masterPtr + ACTION_ID_OFFSET)
		local high = EEex_ReadU8(masterPtr + ACTION_ID_OFFSET + 1)
		return low + high * 256
	end

	-- Run the master script now. A non-zero AI timer selects the path that
	-- evaluates triggers and queues the response. DoAction then runs the
	-- queued instant actions, including DisplayString after DenyRest.
	local function evaluateMaster()
		local chitin = EEex_EngineGlobal_CBaldurChitin
		local game = chitin and chitin.m_pObjectGame
		if not game or not processAIAddr then
			print("[iiEERestAttempt] No game; rest cancelled.")
			return false
		end
		local gamePtr = EEex_UDToPtr(game)
		local masterId = asSigned32(readU32(gamePtr + MASTER_ID_OFFSET))
		if masterId == 0 or masterId == -1 then
			print("[iiEERestAttempt] Master script object missing; rest cancelled.")
			return false
		end
		local master = EEex_GameObject_Get(masterId)
		if not master then
			print("[iiEERestAttempt] Master script object missing; rest cancelled.")
			return false
		end
		local masterPtr = EEex_UDToPtr(master)
		if EEex_ReadPtr(EEex_ReadPtr(masterPtr) + PROCESS_AI_SLOT) == 0 then
			print("[iiEERestAttempt] Master script ProcessAI slot is empty; rest cancelled.")
			return false
		end
		local savedTimer = readU32(masterPtr + AI_TIMER_OFFSET)
		local savedTimerHigh = readU32(masterPtr + AI_TIMER_OFFSET + 4)
		writeU32(masterPtr + AI_TIMER_OFFSET, 1)
		local ok, err = pcall(II_Rest_CallProcessAI, masterPtr)
		if ok and seen then
			local guard = 0
			local previous = -1
			while guard < 8 do
				local id = actionId(masterPtr)
				if id == 0 or id == previous then
					break
				end
				previous = id
				local stepOk, stepErr = pcall(II_Rest_CallDoAction, masterPtr)
				if not stepOk then
					ok = false
					err = stepErr
					break
				end
				guard = guard + 1
			end
		end
		writeU32(masterPtr + AI_TIMER_OFFSET, savedTimer)
		writeU32(masterPtr + AI_TIMER_OFFSET + 4, savedTimerHigh)
		if not ok then
			error(err)
		end
		return true
	end

	-- true: swallow the click. A tested trigger that was not denied commits
	-- through the original handler before returning.
	function II_Rest_OnButton(kind, thisPtr)
		if state ~= STATE_IDLE then
			return true
		end
		state = STATE_LIVE
		denied = false
		seen = false
		local ok, ran = pcall(evaluateMaster)
		local wasDenied = denied
		local wasSeen = seen
		state = STATE_IDLE
		denied = false
		seen = false
		if not ok then
			print("[iiEERestAttempt] master script check failed: " .. tostring(ran))
			return true
		end
		if not ran or not wasSeen or wasDenied then
			return true
		end
		local commitOk, commitErr = pcall(function()
			if kind == KIND_WORLD then
				II_Rest_CallWorld(thisPtr)
			elseif kind == KIND_CHARACTER then
				II_Rest_CallCharacter(thisPtr)
			elseif kind == KIND_WIZ then
				II_Rest_CallWiz(thisPtr)
			elseif kind == KIND_INFINITY then
				II_Rest_CallInfinity()
			end
		end)
		if not commitOk then
			print("[iiEERestAttempt] rest commit failed: " .. tostring(commitErr))
		end
		return true
	end

	local function onRestAttempted(aiBase, trigger)
		if state == STATE_LIVE then
			seen = true
			return true
		end
		return false
	end

	local function onDenyRest(aiBase, curAction)
		if state == STATE_LIVE then
			denied = true
		end
		return EEex_Action_ReturnType.ACTION_DONE
	end

	local function buttonHookAssembly(kind, origLabel)
		local suffix = "_" .. tostring(kind)
		return EEex_FlattenTable({
			{[[
				#STACK_MOD(8)
				#MAKE_SHADOW_SPACE(96)
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx
			]]},
			EEex_GenLuaCall("II_Rest_OnButton", {
				["labelSuffix"] = suffix,
				["args"] = {
					function(rspOffset)
						return {
							"mov qword ptr ss:[rsp+#$(1)], #$(2) #ENDL",
							{ rspOffset, kind },
						}
					end,
					function(rspOffset)
						return { "mov qword ptr ss:[rsp+#$(1)], rcx #ENDL", { rspOffset } }
					end,
				},
				["returnType"] = EEex_LuaCallReturnType.Boolean,
			}),
			{[[
				jmp ii_rest_after]] .. suffix .. [[ #ENDL

				call_error]] .. suffix .. [[:
				xor eax, eax

				ii_rest_after]] .. suffix .. [[:
				test rax, rax
				mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
				#DESTROY_SHADOW_SPACE
				jnz ii_rest_swallow]] .. suffix .. [[ #ENDL
				jmp #L(]] .. origLabel .. [[) #ENDL

				ii_rest_swallow]] .. suffix .. [[:
				ret
			]]},
		})
	end

	local function installThisCaller(luaName, origLabel)
		EEex_JITNearAsLuaFunction(luaName, {[[
			#STACK_MOD(8)
			#MAKE_SHADOW_SPACE(48)
			mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rbx

			mov rbx, rcx
			mov edx, 1
			#ALIGN
			call #L(luaL_checkinteger)
			#ALIGN_END

			mov rcx, rax
			#ALIGN
			call #L(]] .. origLabel .. [[)
			#ALIGN_END

			xor eax, eax
			mov rbx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
			#DESTROY_SHADOW_SPACE
			ret
		]]})
	end

	local function installInfinityCaller(origLabel)
		EEex_JITNearAsLuaFunction("II_Rest_CallInfinity", {[[
			#STACK_MOD(8)
			#MAKE_SHADOW_SPACE(32)
			#ALIGN
			call #L(]] .. origLabel .. [[)
			#ALIGN_END
			xor eax, eax
			#DESTROY_SHADOW_SPACE
			ret
		]]})
	end

	-- Infinity_OnRest's second instruction is rip-relative. The shim copies those
	-- bytes into a trampoline, so the displacement has to be rewritten for the new IP.
	local function relocateRipRelativeMov(origAddr, movOffset, trampLabel)
		local tramp = EEex_Label(trampLabel)
		expectBytes(tramp + movOffset, trampLabel, { 0x48, 0x8B, 0x0D })
		local disp = asSigned32(readU32(origAddr + movOffset + 3))
		local absolute = (origAddr + movOffset + 7) + disp
		local newDisp = absolute - (tramp + movOffset + 7)
		if newDisp < -0x80000000 or newDisp > 0x7FFFFFFF then
			error("[iiEERestAttempt] Infinity_OnRest trampoline is out of disp32 range.")
		end
		-- Write32 rejects values above 2147483647, so pass the signed displacement.
		EEex_Write32(tramp + movOffset + 3, newDisp)
	end

	local function install()
		if rawget(_G, "iiEE_RestAttempt_Installed") then
			return
		end
		if EEex_Action_Private_Switch == nil then
			error("[iiEERestAttempt] EEex_Action_Private_Switch missing; install/update EEex.")
		end
		if type(EEex_Trigger_Hook_OnEvaluatingUnknown) ~= "function" then
			error("[iiEERestAttempt] EEex_Trigger_Hook_OnEvaluatingUnknown missing; install/update EEex.")
		end

		-- These functions are in function_names.db but not InfinityLoader patterns,
		-- so EEex_TryLabel does not know them. Locate them from CItem::GetAbility,
		-- which is a pattern, using the RVA deltas for each supported build.
		-- BGEE and BG2EE share these deltas.
		local getAbility = EEex_TryLabel("CItem::GetAbility")
		if not getAbility then
			error("[iiEERestAttempt] Label CItem::GetAbility missing; unsupported EEex/game build.")
		end

		local builds = {
			{ -- 2.6.6.0. ProcessAI is below GetAbility, so the delta is negative.
				world = 0xFCCE0,
				character = 0xB02C0,
				wiz = 0xD3A60,
				infinity = 0x1CF730,
				canRest = 0x73890,
				processAI = -0x98550,
			},
			{ -- 2.7.3.0
				world = 0xFD0C0,
				character = 0xB06E0,
				wiz = 0xD3E80,
				infinity = 0x1CFC10,
				canRest = 0x73890,
				processAI = -0x985A0,
			},
		}

		local worldPrologue = { 0x48, 0x89, 0x5C, 0x24, 0x08 }
		local world, character, wiz, infinity, canRest, processAI
		for _, build in ipairs(builds) do
			local candidate = getAbility + build.world
			if bytesMatch(candidate, worldPrologue) then
				world = candidate
				character = getAbility + build.character
				wiz = getAbility + build.wiz
				infinity = getAbility + build.infinity
				canRest = getAbility + build.canRest
				processAI = getAbility + build.processAI
				break
			end
		end
		if not world then
			error("[iiEERestAttempt] Could not locate rest handlers from CItem::GetAbility; unsupported game build.")
		end

		EEex_DefineAssemblyLabel("CInfGame::CanRestParty", canRest)

		-- BGEE/BG2EE 2.6.6.0 and 2.7.3.0 Win64 prologues. Infinity_OnRest's disp32 is build-specific;
		-- only the opcode form is checked, then relocated after the shim.
		expectBytes(world, "CScreenWorld::OnRestButtonClick", { 0x48, 0x89, 0x5C, 0x24, 0x08 })
		expectBytes(character, "CScreenCharacter::OnRestButtonClick", { 0x48, 0x89, 0x5C, 0x24, 0x18 })
		expectBytes(wiz, "CScreenWizSpell::OnRestButtonClick", { 0x40, 0x53, 0x48, 0x83, 0xEC, 0x30 })
		expectBytes(infinity, "Infinity_OnRest", { 0x48, 0x83, 0xEC, 0x38, 0x48, 0x8B, 0x0D })
		-- 40 53 is push rbx with a redundant REX prefix, then sub rsp, 20h.
		expectBytes(processAI, "CGameAIBase::ProcessAI", { 0x40, 0x53, 0x48, 0x83, 0xEC, 0x20 })
		-- cmp byte [rax+3FA4h], sil ; cmp dword [rbx+4ACh], esi.
		-- These are the gates that choose whether triggers run. The click forces
		-- the trigger path by setting the AI timer non-zero for one call.
		if not findPattern(processAI, 0x300, { 0x40, 0x38, 0xB0, 0xA4, 0x3F, 0x00, 0x00 })
			or not findPattern(processAI, 0x300, { 0x39, 0xB3, 0xAC, 0x04, 0x00, 0x00 }) then
			error("[iiEERestAttempt] Could not locate the ProcessAI script gates; unsupported game build.")
		end
		processAIAddr = processAI

		if type(II_Rest_CanRestParty) ~= "function" then
			EEex_JITNearAsLuaFunction("II_Rest_CanRestParty", {[[
				#STACK_MOD(8)
				#MAKE_SHADOW_SPACE(64)
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rbx

				mov rbx, rcx
				mov edx, 1
				#ALIGN
				call #L(luaL_checkinteger)
				#ALIGN_END

				mov dword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], 0
				lea rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
				xor r8d, r8d
				mov rcx, rax
				#ALIGN
				call #L(CInfGame::CanRestParty)
				#ALIGN_END

				mov edx, eax
				mov rcx, rbx
				#ALIGN
				call #L(Hardcoded_lua_pushinteger)
				#ALIGN_END

				mov eax, 1
				mov rbx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
				#DESTROY_SHADOW_SPACE
				ret
			]]})
		end

		EEex_DisableCodeProtection()

		EEex_HookShimFunctionMaintainOriginal(
			world, 5, "II_Rest_Orig_World", buttonHookAssembly(KIND_WORLD, "II_Rest_Orig_World"))
		EEex_HookShimFunctionMaintainOriginal(
			character, 5, "II_Rest_Orig_Character", buttonHookAssembly(KIND_CHARACTER, "II_Rest_Orig_Character"))
		EEex_HookShimFunctionMaintainOriginal(
			wiz, 6, "II_Rest_Orig_Wiz", buttonHookAssembly(KIND_WIZ, "II_Rest_Orig_Wiz"))
		EEex_HookShimFunctionMaintainOriginal(
			infinity, 11, "II_Rest_Orig_Infinity", buttonHookAssembly(KIND_INFINITY, "II_Rest_Orig_Infinity"))
		relocateRipRelativeMov(infinity, 4, "II_Rest_Orig_Infinity")

		installThisCaller("II_Rest_CallWorld", "II_Rest_Orig_World")
		installThisCaller("II_Rest_CallCharacter", "II_Rest_Orig_Character")
		installThisCaller("II_Rest_CallWiz", "II_Rest_Orig_Wiz")
		installInfinityCaller("II_Rest_Orig_Infinity")

		if type(II_Rest_CallProcessAI) ~= "function" then
			EEex_JITNearAsLuaFunction("II_Rest_CallProcessAI", {[[
				#STACK_MOD(8)
				#MAKE_SHADOW_SPACE(32)

				mov edx, 1
				#ALIGN
				call #L(luaL_checkinteger)
				#ALIGN_END

				mov rcx, rax
				mov rax, qword ptr [rcx]
				#ALIGN
				call qword ptr [rax+0x110]
				#ALIGN_END

				xor eax, eax
				#DESTROY_SHADOW_SPACE
				ret
			]]})
		end

		if type(II_Rest_CallDoAction) ~= "function" then
			EEex_JITNearAsLuaFunction("II_Rest_CallDoAction", {[[
				#STACK_MOD(8)
				#MAKE_SHADOW_SPACE(32)

				mov edx, 1
				#ALIGN
				call #L(luaL_checkinteger)
				#ALIGN_END

				mov rcx, rax
				mov rax, qword ptr [rcx]
				#ALIGN
				call qword ptr [rax+0xF8]
				#ALIGN_END

				xor eax, eax
				#DESTROY_SHADOW_SPACE
				ret
			]]})
		end

		EEex_EnableCodeProtection()

		local previous = EEex_Trigger_Hook_OnEvaluatingUnknown
		function EEex_Trigger_Hook_OnEvaluatingUnknown(aiBase, trigger)
			if trigger.m_triggerID == TRIGGER_ID then
				return onRestAttempted(aiBase, trigger)
			end
			return previous(aiBase, trigger)
		end

		EEex_Action_Private_Switch[ACTION_ID] = onDenyRest

		_G.iiEE_RestAttempt_Installed = true
		print("[iiEERestAttempt] RestAttempted (trigger 0x4113) / DenyRest (action 489) installed.")
	end

	if EEex_Action_Private_Switch ~= nil and type(EEex_Trigger_Hook_OnEvaluatingUnknown) == "function" then
		install()
	elseif EEex_GameState_AddInitializedListener ~= nil then
		EEex_GameState_AddInitializedListener(install)
	else
		error("[iiEERestAttempt] Cannot register RestAttempted; EEex hook tables not ready.")
	end

end)()
