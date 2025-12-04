-- This script provides methods/functions for generated brainrots to attack, get damaged, etc.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local HttpService = game:GetService('HttpService')
local TextChatService = game:GetService("TextChatService")
local TextService = game:GetService('TextService')
local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")
local BadgeService = game:GetService("BadgeService")
local PathfindingService = game:GetService("PathfindingService")

local Rarities = require(ReplicatedStorage.Modules.Rarities)
local Crates = require(ReplicatedStorage.Modules.Crates)
local Table = require(ReplicatedStorage.Modules.Table)
local AdvancedMath = require(ReplicatedStorage.Modules.AdvancedMath)
local Math = require(ReplicatedStorage.Modules.Math)
local CitizenRarities = require(ReplicatedStorage.Modules.CitizenRarities)
local GameState = require(ReplicatedStorage.Modules.GameState)
local String = require(ReplicatedStorage.Modules.String)
local SharedFunctions = require(ReplicatedStorage.Modules.SharedFunctions)
local Sound = require(ReplicatedStorage.Modules.Sound)
local Space = require(ReplicatedStorage.Modules.Space)
local AscenderOdds = require(ReplicatedStorage.Modules.AscenderOdds)

local module = {}

module.Data = GameState.Items

function module.CloneItemModel(itemName, extraParams)
	local cloned = ReplicatedStorage.Items:FindFirstChild(itemName):Clone()
	local itemData = module.GetItemData(itemName)

	if not extraParams then
		extraParams = {}
	end

	cloned:ScaleTo(0.7)

	if itemData['Type'] == "Brainrot" then
		local alignPos = ReplicatedStorage.Misc.CharacterAlign:Clone()
		local alignOri = ReplicatedStorage.Misc.CharacterOri:Clone()
		local characterHealth = ReplicatedStorage.Frames2.CharacterHealth:Clone()
		local brainrotInfo = ReplicatedStorage.Frames2.BrainrotInfo:Clone()

		local charId = extraParams['BrainrotId'] or HttpService:GenerateGUID()
		local charSize = cloned:GetExtentsSize()
		local charSizeWorldSpace = Space.GetWorldSize(cloned)

		cloned:AddTag(charId)

		for _, descendant in pairs(cloned:GetDescendants()) do
			if not descendant:IsA("BasePart") then
				continue
			end

			descendant.CollisionGroup = "Character"
			descendant.CanCollide = false
		end

		if extraParams['Variant'] then
			cloned:SetAttribute("Variant", extraParams['Variant'])
		end

		brainrotInfo.StudsOffset = Vector3.new(0,charSizeWorldSpace.Y / 2 + 3,0)
		brainrotInfo.Parent = cloned
		brainrotInfo.Adornee = cloned.PrimaryPart
		brainrotInfo.Enabled = false
		brainrotInfo.Content.ThingName.Text = itemName
		brainrotInfo.Content.Rarity.Text = itemData['Rarity']['Rarity']
		brainrotInfo.Content.DPS.Text = itemData['Stats']['Attack']..' DPS'

		SharedFunctions.SetTextColor(brainrotInfo.Content.Rarity, itemData['Rarity']['Accent'])

		local brainrotVariant = extraParams['Variant'] or 'Normal'

		characterHealth.Content.Variant.Text = brainrotVariant

		characterHealth.StudsOffset = Vector3.new(0,charSizeWorldSpace.Y / 2 + 3,0)
		characterHealth.Parent = cloned
		characterHealth.Adornee = cloned.PrimaryPart
		characterHealth.Enabled = false
		characterHealth.Content.CharName.Text = itemName

		alignOri.Attachment0 = cloned.WholePart.Attachment
		alignOri.Parent = cloned.PrimaryPart
		alignOri.Enabled = true

		alignPos.Attachment0 = cloned.WholePart.Attachment
		alignPos.Parent = cloned.PrimaryPart
		alignPos.Enabled = true

		local brainrotObject = {}

		brainrotObject['BrainrotName'] = itemName
		brainrotObject['BrainrotId'] = charId

		if RunService:IsServer() then
			local maxHealth = itemData['Stats']['Health']
			local brainrotBaseDamage = itemData['Stats']['Attack']
			local variantMult

			if extraParams['Variant'] then
				local variantData = AscenderOdds.GetVariantData(extraParams['Variant'])

				variantMult = variantData['Mult']
				maxHealth *= variantData['Mult']
			end

			brainrotObject['Health'] = maxHealth
			brainrotObject['Died'] = Instance.new('BindableEvent')
			brainrotObject['AttackerIds'] = {}

			for key, value in pairs(extraParams) do
				brainrotObject[key] = value
			end

			function brainrotObject:GetIndex()
				return table.find(GameState['ActiveCharacters'], brainrotObject)
			end	

			function brainrotObject:BackToPlot()
				local plrData = GameState.GetData2(brainrotObject['PlayerOwner'])
				local invRef = brainrotObject['InventoryBrainrot']['InventoryRef']

				local plrPlotFolder = plrData['PlotFolder']
				local basePart = plrPlotFolder:FindFirstChild("Part")
				local brainrotWorldSize = Space.GetWorldSize(cloned)
				local brainrotLevel = basePart.Position + Vector3.new(0,basePart.Size.Y / 2 + brainrotWorldSize.Y / 2,0)

				alignPos.Position = brainrotLevel
				cloned:PivotTo(CFrame.new(brainrotLevel))
			end

			function brainrotObject:Destroy()
				GameState:ChangeStateV2({"ActiveCharacters"}, brainrotObject:GetIndex(), nil)
				cloned:Destroy()
			end

			function brainrotObject:AddHealth(hp)
				local prevHp = brainrotObject['Health']
				local newHp = math.clamp(prevHp + hp, 0, maxHealth)

				GameState:ChangeStateV2({"ActiveCharacters", brainrotObject:GetIndex()}, "Health", newHp)

				if newHp == 0 and prevHp ~= 0 then
					brainrotObject['Died']:Fire()

					if brainrotObject['InventoryBrainrot'] then
						brainrotObject:BackToPlot()

					else
						local attackers = brainrotObject["AttackerIds"]
						local bestAttacker

						local alreadySent = {}

						for _, attackerObject in pairs(attackers) do
							local bId = attackerObject['BrainrotId']
							local bObj = module.GetBrainrotObject(bId)

							if not bObj then
								continue
							end

							local percentDamageDone = attackerObject['Damage'] / maxHealth * 100
							local percentMinimum = 10

							if percentDamageDone < percentMinimum then
								continue
							end

							local bestAttackerObj = module.GetBrainrotObject(bObj["BrainrotId"])
							local plrData = GameState.GetData2(bestAttackerObj['PlayerOwner'])

							plrData:UpdateTutorialProgress("KillBrainrot")

							if table.find(alreadySent, plrData['UserId']) then
								continue
							end

							if plrData:CanTakeXItems(1) then
								local brainrotValue = itemData['Value']

								if variantMult then
									brainrotValue *= variantMult
								end
								plrData:AddItem(itemName, 1, {
									['ExtraValues'] = {
										['Variant'] = brainrotVariant
									}
								})
								table.insert(alreadySent, plrData['UserId'])
								--plrData:AddMoney(brainrotValue)
							else
								print('cant take')
							end
						end

						GameState.SendEvent("RipBrainrot", Players:GetChildren(), brainrotObject['BrainrotName'], cloned:GetPivot(), brainrotObject['BrainrotId'])
						GameState:ChangeStateV2({"ActiveCharacters"}, brainrotObject:GetIndex(), nil)
						Sound.PlayAtPosition(cloned.PrimaryPart.Position, ReplicatedStorage.Sounds2.Death)

						for _, bObj in pairs(GameState['ActiveCharacters']) do
							local target = bObj['BrainrotTargeting']

							if not target then
								continue
							end

							if target['BrainrotId'] == brainrotObject['BrainrotId'] then
								bObj:FindNewBrainrotToAttack()
							end
						end

						task.wait()

						cloned:Destroy()

					end
				end
			end

			function brainrotObject:FindNewBrainrotToAttack()
				local plrOwner = brainrotObject['PlayerOwner']

				if plrOwner then
					local plrData = GameState.GetData2(plrOwner)

					if not plrData:IsTutorialComplete() then
						print('returned')
						return
					end
				end

				local validBrainrotIds = {}

				for _, brObj in pairs(GameState['ActiveCharacters']) do
					if brObj['MobBrainrot'] then
						table.insert(validBrainrotIds, brObj['BrainrotId'])
					end
				end

				local randomId = validBrainrotIds[math.random(1, #validBrainrotIds)]
				local getBData = module.GetBrainrotObject(randomId)

				brainrotObject:TargetBrainrot(randomId)
			end

			function brainrotObject:AttackBrainrot(anotherBrainrotId)
				local otherBrainrotObject = module.GetBrainrotObject(anotherBrainrotId)

				local otherBrainrotInstance = SharedFunctions.WaitForUniqueInstance(anotherBrainrotId)
				local otherPrimPart = otherBrainrotInstance.PrimaryPart

				local targetCF = otherBrainrotInstance.WholePart.CFrame * CFrame.new(0,0,7.5)
				local targetPos = targetCF.Position

				local yFacing = SharedFunctions.GetYFacingValue(targetPos, otherPrimPart.Position)
				alignOri.Enabled = true
				alignOri.CFrame = CFrame.Angles(0,yFacing,0)

				local animator = cloned.AnimationController.Animator
				local attackAnim = cloned.Animations.Attack
				local loaedAnim = animator:LoadAnimation(attackAnim)

				loaedAnim.Looped = false

				loaedAnim:Play()

				Sound:PlayOnObject(otherBrainrotInstance.PrimaryPart, ReplicatedStorage.Sounds2.Damage)

				local myVariant = brainrotObject['Variant']
				local totalDamage = -brainrotBaseDamage
				print(myVariant)
				if myVariant then
					local variantData = AscenderOdds.GetVariantData(myVariant)
					local mult = variantData['Mult']

					totalDamage *= mult
					print(totalDamage)
				end

				otherBrainrotObject:AddHealth(totalDamage)
			end

			function brainrotObject:Exists()
				return table.find(GameState['ActiveCharacters'], brainrotObject)
			end

			function brainrotObject:TargetBrainrot(anotherBrainrotId)
				local cor = coroutine.create(function()
					if not anotherBrainrotId then
						GameState:ChangeStateV2({"ActiveCharacters", brainrotObject:GetIndex()}, "BrainrotTargeting", nil)

						return
					end

					local targetObj = {
						['BrainrotId'] = anotherBrainrotId,
					}

					GameState:ChangeStateV2({"ActiveCharacters", brainrotObject:GetIndex()}, "BrainrotTargeting", targetObj)

					local otherBrainrotObject = module.GetBrainrotObject(anotherBrainrotId)

					local otherBrainrotInstance = SharedFunctions.WaitForUniqueInstance(anotherBrainrotId)
					local otherPrimPart = otherBrainrotInstance.PrimaryPart
					local allBrainrotsOn = {}

					for _, acCharObj in pairs(GameState['ActiveCharacters']) do
						local tarObj = acCharObj['BrainrotTargeting']

						if not tarObj then
							continue
						end

						if tarObj['BrainrotId'] == anotherBrainrotId then
							table.insert(allBrainrotsOn, acCharObj)
						end
					end

					local countNum = #allBrainrotsOn
					local angleInterval = 360 / countNum
					local floorPart = Workspace.Floor

					for i, obj in pairs(allBrainrotsOn) do
						local brainrotInstance = SharedFunctions.WaitForUniqueInstance(obj['BrainrotId'], true)
						local obAlignPos = brainrotInstance.MiddlePart.CharacterAlign
						local sumAngle = angleInterval * i
						local targetCF = otherBrainrotInstance.WholePart.CFrame * CFrame.Angles(0,math.rad(sumAngle),0) * CFrame.new(0,0,7.5)
						local targetPos = targetCF.Position
						local thisCharSize = brainrotInstance:GetExtentsSize()

						targetPos = Vector3.new(targetPos.X, floorPart.Position.Y + floorPart.Size.Y / 2 + thisCharSize.Y / 2, targetPos.Z)

						if obj['BrainrotId'] == brainrotObject['BrainrotId'] then
							--myTargetPos = targetPos
						end
						--print(targetPos, sumAngle, angleInterval, i)
						obAlignPos.Position = targetPos
					end

					--print('-------------------------')

					local myIndex = brainrotObject:GetIndex()

					--if brainrotObject['InventoryBrainrot'] then
					--	alignPos.Position = myTargetPos

					--	repeat
					--		task.wait()
					--	until not brainrotObject:Exists() or (cloned.WholePart.Position - alignPos.Position).Magnitude <= .5
					--end

					local function canContinue()
						if not brainrotObject:Exists() then
							return false
						end

						if brainrotObject['BrainrotTargeting'] ~= targetObj then
							return false
						end

						if not otherBrainrotObject:Exists() then
							brainrotObject:FindNewBrainrotToAttack()
							return false
						end

						return true
					end

					if not canContinue() then
						return
					end

					task.wait(1)

					if not canContinue() then
						return
					end

					local yFacing = SharedFunctions.GetYFacingValue(alignPos.Position, otherPrimPart.Position)
					alignOri.Enabled = true
					alignOri.CFrame = CFrame.Angles(0,yFacing,0)

					while true do
						if brainrotObject['InventoryBrainrot'] then
							alignPos.Position = alignPos.Position

							repeat
								task.wait()
							until not brainrotObject:Exists() or (cloned.WholePart.Position - alignPos.Position).Magnitude <= .5
						end

						if not canContinue() then
							return
						end

						--local animator = cloned.AnimationController.Animator
						--local attackAnim = cloned.Animations.Attack
						--local loaedAnim = animator:LoadAnimation(attackAnim)

						--loaedAnim.Looped = false

						--loaedAnim:Play()
						GameState.SendEvent("PlayAttack", Players:GetChildren(), brainrotObject['BrainrotId'], anotherBrainrotId)

						--Sound:PlayOnObject(otherBrainrotInstance.PrimaryPart, ReplicatedStorage.Sounds2.Damage)

						if not otherBrainrotObject['InventoryBrainrot'] then
							--task.delay(1, function()
							--	if not table.find(GameState['ActiveCharacters'], otherBrainrotObject) then
							--		return
							--	end

							--	otherBrainrotObject:AttackBrainrot(brainrotObject['BrainrotId'])
							--end)

							local _, attackerObj = Table.Find(otherBrainrotObject['AttackerIds'], function(a,b)
								if b['BrainrotId'] == brainrotObject['BrainrotId'] then
									return true
								end
							end)

							local brainrotIndex = otherBrainrotObject:GetIndex()
							--print(brainrotObject:Exists(), otherBrainrotObject:GetIndex())
							if not attackerObj then
								local attackerIndexNew = #otherBrainrotObject['AttackerIds'] + 1

								local newObj = {
									['BrainrotId'] = brainrotObject['BrainrotId'],
									['Damage'] = 0
								}

								GameState:ChangeStateV2({"ActiveCharacters", brainrotIndex, "AttackerIds"}, attackerIndexNew, newObj)
								attackerObj = newObj
							end

							local attackerIndex = table.find(otherBrainrotObject['AttackerIds'], attackerObj)
							local newDamage = attackerObj['Damage'] + brainrotBaseDamage

							GameState:ChangeStateV2({"ActiveCharacters", brainrotIndex, "AttackerIds", attackerIndex}, "Damage", newDamage)
						end

						local myVariant = brainrotObject['Variant']
						local totalDamage = -brainrotBaseDamage

						if myVariant then
							local variantData = AscenderOdds.GetVariantData(myVariant)
							local mult = variantData['Mult']

							totalDamage *= mult
						end

						otherBrainrotObject:AddHealth(totalDamage)

						task.wait(.82)
					end
				end)

				SharedFunctions:StartCoroutine(cor)
			end

			if extraParams['CreateObject'] ~= false then
				local newIndex = #GameState['ActiveCharacters'] + 1

				GameState:ChangeStateV2({"ActiveCharacters"}, newIndex, brainrotObject)
				brainrotObject:AddHealth(0)

				if extraParams['PlayerOwner'] then
					task.delay(1/60, function()
						brainrotObject:FindNewBrainrotToAttack()

					end)
				end
			end

			return cloned, brainrotObject
		else
			--if extraParams['CreateObject'] ~= false then
			--	local newIndex = #GameState['ActiveCharacters'] + 1

			--	GameState:ChangeStateV2({"ActiveCharacters"}, newIndex, brainrotObject)
			--end
		end
	end

	return cloned
end

return module
