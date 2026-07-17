return function(UI)
	return function(mainGui, globalConnections, RunService)
		local Players = game:GetService("Players")
		local UserInputService = game:GetService("UserInputService")
		
		-- States
		local camPosition = Vector3.new(0, 10, 0)
		local camRotationX = 0 -- Yaw
		local camRotationY = 0 -- Pitch
		local currentSpeed = 5
		local currentFov = 70
		
		local attachMode = "Free" -- "Free", "Head", "Inspected"
		local attachOffset = Vector3.new(0, 3, 5)
		local keysActive = true
		
		-- Movement flags
		local moveFwd, moveBwd, moveLeft, moveRight, moveUp, moveDown = false, false, false, false, false, false
		local rotLeft, rotRight, rotUp, rotDown = false, false, false, false
		local characterPartMaps = {}
		
		local function getCharacterModel(part)
			local current = part
			while current and current ~= workspace do
				if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
					return current
				end
				current = current.Parent
			end
			return nil
		end
		
		-- Physical Simple Action Camera Part in Workspace
		local cameraPart = nil
		
		local function spawnCameraPart()
			if cameraPart then cameraPart:Destroy() end
			
			cameraPart = Instance.new("Part")
			cameraPart.Name = "ActionCamera_Part"
			cameraPart.Size = Vector3.new(1.2, 0.8, 1.2)
			cameraPart.Color = Color3.fromRGB(90, 90, 95)
			cameraPart.Material = Enum.Material.SmoothPlastic
			cameraPart.Anchored = true
			cameraPart.CanCollide = false
			cameraPart.Parent = workspace
			
			-- Add a simple decal on front to indicate facing direction
			local faceDecal = Instance.new("Decal")
			faceDecal.Face = Enum.NormalId.Front
			faceDecal.Texture = "rbxassetid://10848316335" -- simple lens icon
			faceDecal.Transparency = 0.5
			faceDecal.Parent = cameraPart
		end
		
		local function destroyCameraPart()
			if cameraPart then
				cameraPart:Destroy()
				cameraPart = nil
			end
		end
		
		-- Position initialization
		local function initPosition()
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				camPosition = (root.CFrame * CFrame.new(0, 2, -5)).Position
				camRotationX = root.Orientation.Y
				camRotationY = 0
			else
				camPosition = Vector3.new(0, 15, 0)
			end
		end
		initPosition()
		
		-- Viewport setup
		local vpFrame = UI("ViewportFrame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = Color3.new(0.02, 0.02, 0.02),
			BorderSizePixel = 0,
			Ambient = Color3.new(0.8, 0.8, 0.8),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(0, -1, -1)
		})
		
		local vpCamera = Instance.new("Camera")
		vpCamera.CameraType = Enum.CameraType.Scriptable
		vpCamera.FieldOfView = currentFov
		vpCamera.Parent = vpFrame
		vpFrame.CurrentCamera = vpCamera
		
		local worldFolder = UI("Folder", { Name = "WorldClone", Parent = vpFrame })
		local clones = {}
		
		local function clearClones()
			worldFolder:ClearAllChildren()
			table.clear(clones)
			table.clear(characterPartMaps)
		end
		
		-- Spatial partition cloner
		local lastSyncTime = 0
		local function syncWorld(cameraPos)
			local overlapParams = OverlapParams.new()
			overlapParams.FilterType = Enum.RaycastFilterType.Exclude
			local filterList = {}
			if cameraPart then table.insert(filterList, cameraPart) end
			overlapParams.FilterDescendantsInstances = filterList
			
			local success, parts = pcall(function()
				return workspace:GetPartBoundsInRadius(cameraPos, 150, overlapParams)
			end)
			
			if not success or not parts then return end
			
			local partSet = {}
			for _, part in ipairs(parts) do
				if part:IsA("BasePart") and part.Transparency < 1 and part.Name ~= "Terrain" then
					local charModel = getCharacterModel(part)
					local targetToClone = charModel or part
					
					partSet[targetToClone] = true
					if not clones[targetToClone] then
						pcall(function()
							local originalArchivable = targetToClone.Archivable
							targetToClone.Archivable = true
							local clone = targetToClone:Clone()
							targetToClone.Archivable = originalArchivable
							
							if clone then
								for _, desc in ipairs(clone:GetDescendants()) do
									if desc:IsA("LuaSourceContainer") or desc:IsA("Sound") or desc:IsA("Constraint") or desc:IsA("BodyMover") then
										desc:Destroy()
									end
								end
								if clone:IsA("BasePart") then
									clone.CanCollide = false
									clone.Anchored = true
								end
								for _, desc in ipairs(clone:GetDescendants()) do
									if desc:IsA("BasePart") then
										desc.CanCollide = false
										desc.Anchored = true
									end
								end
								
								if charModel then
									local originalParts = {}
									local clonedParts = {}
									for _, desc in ipairs(charModel:GetDescendants()) do
										if desc:IsA("BasePart") then
											table.insert(originalParts, desc)
										end
									end
									for _, desc in ipairs(clone:GetDescendants()) do
										if desc:IsA("BasePart") then
											table.insert(clonedParts, desc)
										end
									end
									
									local pMap = {}
									for i = 1, #originalParts do
										local oPart = originalParts[i]
										local cPart = clonedParts[i]
										if oPart and cPart then
											pMap[oPart] = cPart
										end
									end
									characterPartMaps[charModel] = pMap
								end
								
								clone.Parent = worldFolder
								clones[targetToClone] = clone
							end
						end)
					end
				end
			end
			
			-- Clean up far/destroyed parts
			for item, clone in pairs(clones) do
				if not partSet[item] or item.Parent == nil then
					if item:IsA("Model") then
						characterPartMaps[item] = nil
					end
					clone:Destroy()
					clones[item] = nil
				end
			end
		end
		
		-- UI Overlay Details
		local cctvLabel = UI("TextLabel", { Size = UDim2.new(0, 120, 0, 15), Position = UDim2.new(0, 10, 0, 6), BackgroundTransparency = 1, Text = "CAM 01 - ACTION CAM", TextColor3 = Color3.fromRGB(50, 255, 50), Font = Enum.Font.Code, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left })
		local timeLabel = UI("TextLabel", { Size = UDim2.new(0, 80, 0, 15), Position = UDim2.new(1, -90, 0, 6), BackgroundTransparency = 1, Text = "LIVE", TextColor3 = Color3.fromRGB(50, 255, 50), Font = Enum.Font.Code, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right })
		local infoLabel = UI("TextLabel", { Size = UDim2.new(1, -20, 0, 15), Position = UDim2.new(0, 10, 1, -22), BackgroundTransparency = 1, Text = "FOV: 70 | SPD: 5 | FREE", TextColor3 = Color3.fromRGB(50, 255, 50), Font = Enum.Font.Code, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right })
		local crosshair = UI("TextLabel", { Size = UDim2.new(0, 20, 0, 20), Position = UDim2.new(0.5, -10, 0.5, -10), BackgroundTransparency = 1, Text = "[ ]", TextColor3 = Color3.fromRGB(50, 255, 50), Font = Enum.Font.Code, TextSize = 14, TextTransparency = 0.5 })
		
		local viewfinder = UI("Frame", {
			Size = UDim2.new(0, 280, 0, 210),
			Position = UDim2.new(0, 10, 0, 35),
			BackgroundColor3 = Color3.new(0.01, 0.01, 0.01),
			BorderSizePixel = 1,
			BorderColor3 = Color3.fromRGB(60, 60, 65),
			ClipsDescendants = true,
			vpFrame, cctvLabel, timeLabel, infoLabel, crosshair
		})
		UI("UICorner", { CornerRadius = UDim.new(0, 6), Parent = viewfinder })
		
		-- Helper to build control hold buttons
		local function makeHoldButton(name, startFunc, endFunc)
			local btn = UI("TextButton", {
				BackgroundColor3 = Color3.fromRGB(45, 45, 50),
				TextColor3 = Color3.new(1, 1, 1),
				Text = name,
				Font = Enum.Font.Code,
				TextSize = 10,
				BorderSizePixel = 0
			})
			UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btn })
			
			btn.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					btn.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
					startFunc()
				end
			end)
			btn.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					btn.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
					endFunc()
				end
			end)
			
			return btn
		end
		
		-- Direction and tilt buttons
		local btnFwd = makeHoldButton("Fwd", function() moveFwd = true end, function() moveFwd = false end)
		local btnBwd = makeHoldButton("Bwd", function() moveBwd = true end, function() moveBwd = false end)
		local btnLeft = makeHoldButton("Left", function() moveLeft = true end, function() moveLeft = false end)
		local btnRight = makeHoldButton("Right", function() moveRight = true end, function() moveRight = false end)
		local btnUp = makeHoldButton("Up", function() moveUp = true end, function() moveUp = false end)
		local btnDown = makeHoldButton("Down", function() moveDown = true end, function() moveDown = false end)
		
		local btnRotL = makeHoldButton("Rot L", function() rotLeft = true end, function() rotLeft = false end)
		local btnRotR = makeHoldButton("Rot R", function() rotRight = true end, function() rotRight = false end)
		local btnTiltU = makeHoldButton("Tilt U", function() rotUp = true end, function() rotUp = false end)
		local btnTiltD = makeHoldButton("Tilt D", function() rotDown = true end, function() rotDown = false end)
		
		local dpadGrid = UI("Frame", {
			Size = UDim2.new(1, -10, 0, 95),
			BackgroundTransparency = 1,
			UI("UIGridLayout", { CellSize = UDim2.new(0, 42, 0, 26), CellPadding = UDim2.new(0, 6, 0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
		})
		
		btnFwd.LayoutOrder = 2
		btnUp.LayoutOrder = 3
		btnTiltU.LayoutOrder = 4
		btnLeft.LayoutOrder = 5
		btnBwd.LayoutOrder = 6
		btnRight.LayoutOrder = 7
		btnDown.LayoutOrder = 9
		btnRotL.LayoutOrder = 10
		btnRotR.LayoutOrder = 11
		btnTiltD.LayoutOrder = 12
		
		local empty1 = UI("Frame", { BackgroundTransparency = 1, LayoutOrder = 1 })
		local empty2 = UI("Frame", { BackgroundTransparency = 1, LayoutOrder = 8 })
		
		empty1.Parent = dpadGrid
		btnFwd.Parent = dpadGrid
		btnUp.Parent = dpadGrid
		btnTiltU.Parent = dpadGrid
		btnLeft.Parent = dpadGrid
		btnBwd.Parent = dpadGrid
		btnRight.Parent = dpadGrid
		empty2.Parent = dpadGrid
		btnDown.Parent = dpadGrid
		btnRotL.Parent = dpadGrid
		btnRotR.Parent = dpadGrid
		btnTiltD.Parent = dpadGrid
		
		-- Speed Control
		local speedLbl = UI("TextLabel", { Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1, Text = "Speed: 5", TextColor3 = Color3.new(0.9, 0.9, 0.9), Font = Enum.Font.Code, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left })
		local speedSub = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "-", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local speedAdd = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.75, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "+", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = speedSub })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = speedAdd })
		
		local speedControlFrame = UI("Frame", { Size = UDim2.new(1, -10, 0, 20), BackgroundTransparency = 1, speedLbl, speedSub, speedAdd })
		
		speedSub.MouseButton1Click:Connect(function()
			currentSpeed = math.max(1, currentSpeed - 1)
			speedLbl.Text = "Speed: " .. currentSpeed
		end)
		speedAdd.MouseButton1Click:Connect(function()
			currentSpeed = math.min(50, currentSpeed + 1)
			speedLbl.Text = "Speed: " .. currentSpeed
		end)
		
		-- FOV Control
		local fovLbl = UI("TextLabel", { Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1, Text = "FOV: 70", TextColor3 = Color3.new(0.9, 0.9, 0.9), Font = Enum.Font.Code, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left })
		local fovSub = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "-", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local fovAdd = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.75, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "+", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = fovSub })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = fovAdd })
		
		local fovControlFrame = UI("Frame", { Size = UDim2.new(1, -10, 0, 20), BackgroundTransparency = 1, fovLbl, fovSub, fovAdd })
		
		fovSub.MouseButton1Click:Connect(function()
			currentFov = math.max(30, currentFov - 5)
			fovLbl.Text = "FOV: " .. currentFov
			vpCamera.FieldOfView = currentFov
		end)
		fovAdd.MouseButton1Click:Connect(function()
			currentFov = math.min(120, currentFov + 5)
			fovLbl.Text = "FOV: " .. currentFov
			vpCamera.FieldOfView = currentFov
		end)
		
		-- Keyboard Toggle
		local keyBtn = UI("TextButton", { Size = UDim2.new(1, -10, 0, 22), BackgroundColor3 = Color3.fromRGB(40, 80, 50), Text = "Keyboard controls: ON", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = keyBtn })
		keyBtn.MouseButton1Click:Connect(function()
			keysActive = not keysActive
			keyBtn.Text = "Keyboard controls: " .. (keysActive and "ON" or "OFF")
			keyBtn.BackgroundColor3 = keysActive and Color3.fromRGB(40, 80, 50) or Color3.fromRGB(80, 40, 40)
		end)
		
		-- Attachment Target Buttons
		local btnModeFree = UI("TextButton", { Size = UDim2.new(0.31, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(80, 50, 30), Text = "Free", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local btnModeHead = UI("TextButton", { Size = UDim2.new(0.31, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Head", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local btnModeTarget = UI("TextButton", { Size = UDim2.new(0.31, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Inspect", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnModeFree })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnModeHead })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnModeTarget })
		
		local modeContainer = UI("Frame", {
			Size = UDim2.new(1, -10, 0, 24),
			BackgroundTransparency = 1,
			UI("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }),
			btnModeFree, btnModeHead, btnModeTarget
		})
		
		local function updateModeButtons()
			btnModeFree.BackgroundColor3 = (attachMode == "Free") and Color3.fromRGB(80, 50, 30) or Color3.fromRGB(45, 45, 50)
			btnModeHead.BackgroundColor3 = (attachMode == "Head") and Color3.fromRGB(80, 50, 30) or Color3.fromRGB(45, 45, 50)
			btnModeTarget.BackgroundColor3 = (attachMode == "Inspected") and Color3.fromRGB(80, 50, 30) or Color3.fromRGB(45, 45, 50)
		end
		
		btnModeFree.MouseButton1Click:Connect(function() attachMode = "Free" updateModeButtons() end)
		btnModeHead.MouseButton1Click:Connect(function() attachMode = "Head" updateModeButtons() end)
		btnModeTarget.MouseButton1Click:Connect(function() attachMode = "Inspected" updateModeButtons() end)
		
		-- Offset Adjusters
		local offsetLbl = UI("TextLabel", { Size = UDim2.new(1, 0, 0, 15), BackgroundTransparency = 1, Text = "Offset: 0, 3, 5", TextColor3 = Color3.new(0.8, 0.8, 0.8), Font = Enum.Font.Code, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center })
		
		local function makeOffsetBtn(name, dx, dy, dz)
			local btn = UI("TextButton", { Size = UDim2.new(0.15, 0, 0, 18), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = name, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 9, BorderSizePixel = 0 })
			UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btn })
			btn.MouseButton1Click:Connect(function()
				attachOffset = attachOffset + Vector3.new(dx, dy, dz)
				offsetLbl.Text = string.format("Offset: %.1f, %.1f, %.1f", attachOffset.X, attachOffset.Y, attachOffset.Z)
			end)
			return btn
		end
		
		local offsetAdjustFrame = UI("Frame", {
			Size = UDim2.new(1, -10, 0, 20),
			BackgroundTransparency = 1,
			UI("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center }),
			makeOffsetBtn("X+", 1, 0, 0), makeOffsetBtn("X-", -1, 0, 0),
			makeOffsetBtn("Y+", 0, 1, 0), makeOffsetBtn("Y-", 0, -1, 0),
			makeOffsetBtn("Z+", 0, 0, 1), makeOffsetBtn("Z-", 0, 0, -1)
		})
		
		-- Quick Placement Utilities
		local btnDeploy = UI("TextButton", { Size = UDim2.new(0.48, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Deploy Here", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local btnTeleport = UI("TextButton", { Size = UDim2.new(0.48, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Go to Cam", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnDeploy })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnTeleport })
		
		local utilFrame = UI("Frame", {
			Size = UDim2.new(1, -10, 0, 24),
			BackgroundTransparency = 1,
			UI("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5) }),
			btnDeploy, btnTeleport
		})
		
		btnDeploy.MouseButton1Click:Connect(function()
			local char = Players.LocalPlayer.Character
			local head = char and char:FindFirstChild("Head")
			if head then
				camPosition = head.Position + head.CFrame.LookVector * 2
				camRotationX = head.Orientation.Y
				camRotationY = 0
				attachMode = "Free"
				updateModeButtons()
			end
		end)
		
		btnTeleport.MouseButton1Click:Connect(function()
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				root.CFrame = CFrame.new(camPosition + Vector3.new(0, 1.5, 0))
			end
		end)
		
		-- Scrolling panel assembly
		local scrollControls = UI("ScrollingFrame", {
			Size = UDim2.new(0, 150, 0, 280),
			Position = UDim2.new(0, 300, 0, 35),
			BackgroundTransparency = 1,
			ScrollBarThickness = 3,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			UI("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
			
			UI("TextLabel", { Size = UDim2.new(1, -10, 0, 12), BackgroundTransparency = 1, Text = "CAMERA POSITIONING", TextColor3 = Color3.fromRGB(150, 150, 150), Font = Enum.Font.Code, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 }),
			dpadGrid,
			speedControlFrame,
			fovControlFrame,
			keyBtn,
			
			UI("Frame", { Size = UDim2.new(1, -10, 0, 1), BackgroundColor3 = Color3.fromRGB(40, 40, 45), BorderSizePixel = 0, LayoutOrder = 7 }),
			
			UI("TextLabel", { Size = UDim2.new(1, -10, 0, 12), BackgroundTransparency = 1, Text = "ATTACHMENT", TextColor3 = Color3.fromRGB(150, 150, 150), Font = Enum.Font.Code, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 8 }),
			modeContainer,
			offsetLbl,
			offsetAdjustFrame,
			
			UI("Frame", { Size = UDim2.new(1, -10, 0, 1), BackgroundColor3 = Color3.fromRGB(40, 40, 45), BorderSizePixel = 0, LayoutOrder = 12 }),
			
			UI("TextLabel", { Size = UDim2.new(1, -10, 0, 12), BackgroundTransparency = 1, Text = "UTILITIES", TextColor3 = Color3.fromRGB(150, 150, 150), Font = Enum.Font.Code, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 13 }),
			utilFrame
		})
		
		dpadGrid.LayoutOrder = 2
		speedControlFrame.LayoutOrder = 3
		fovControlFrame.LayoutOrder = 4
		keyBtn.LayoutOrder = 5
		
		modeContainer.LayoutOrder = 9
		offsetLbl.LayoutOrder = 10
		offsetAdjustFrame.LayoutOrder = 11
		
		utilFrame.LayoutOrder = 14
		
		-- Drag viewport to look
		local isDraggingCam = false
		local lastDragPos = Vector2.new()
		
		viewfinder.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				isDraggingCam = true
				lastDragPos = Vector2.new(input.Position.X, input.Position.Y)
			end
		end)
		
		viewfinder.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				isDraggingCam = false
			end
		end)
		
		viewfinder.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement and isDraggingCam then
				local currDragPos = Vector2.new(input.Position.X, input.Position.Y)
				local delta = currDragPos - lastDragPos
				lastDragPos = currDragPos
				
				camRotationX = camRotationX - delta.X * 0.3
				camRotationY = math.clamp(camRotationY - delta.Y * 0.3, -80, 80)
			elseif input.UserInputType == Enum.UserInputType.MouseWheel then
				currentFov = math.clamp(currentFov - input.Position.Z * 5, 30, 120)
				fovLbl.Text = "FOV: " .. currentFov
				vpCamera.FieldOfView = currentFov
			end
		end)
		
		-- Window frame setup
		local frame
		local titleBar = UI("Frame", { Size = UDim2.new(1, 0, 0, 25), BackgroundColor3 = Color3.fromRGB(30, 30, 35),
			UI("TextLabel", { Size = UDim2.new(1, -60, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1, Text = "Action Camera Monitor", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }),
			UI("TextButton", { Size = UDim2.new(0, 25, 1, 0), Position = UDim2.new(1, -25, 0, 0), BackgroundColor3 = Color3.fromRGB(150, 40, 40), Text = "X", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 12, Events = { MouseButton1Click = function() frame.Visible = false clearClones() destroyCameraPart() end } }),
			(function()
				local btn
				btn = UI("TextButton", { Size = UDim2.new(0, 25, 1, 0), Position = UDim2.new(1, -50, 0, 0), BackgroundColor3 = Color3.fromRGB(40, 80, 150), Text = "-", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 12, Events = { MouseButton1Click = function()
					local collapsed = btn.Text == "-"
					btn.Text = collapsed and "+" or "-"
					frame.Size = UDim2.new(0, 460, 0, collapsed and 25 or 330)
					scrollControls.Visible = not collapsed
					viewfinder.Visible = not collapsed
				end } })
				return btn
			end)()
		})
		
		frame = UI("Frame", {
			Name = "ActionCameraFrame",
			Size = UDim2.new(0, 460, 0, 330),
			Position = UDim2.new(0.5, -230, 0.5, -165),
			BackgroundColor3 = Color3.fromRGB(20, 20, 25),
			BorderSizePixel = 1,
			BorderColor3 = Color3.fromRGB(50, 50, 55),
			Visible = false,
			Parent = mainGui,
			titleBar, viewfinder, scrollControls
		})
		UI("UICorner", { CornerRadius = UDim.new(0, 8), Parent = frame })
		UI("UICorner", { CornerRadius = UDim.new(0, 8), Parent = titleBar })
		
		-- Window dragging
		local dragging, dragStart, startPos, dragInput
		titleBar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, dragStart, startPos = true, input.Position, frame.Position
			end
		end)
		titleBar.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
		frame.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				dragInput = input
			end
		end)
		
		-- Window-focused keys listener
		table.insert(globalConnections, UserInputService.InputBegan:Connect(function(input, gp)
			if not frame.Visible or not keysActive or gp then return end
			if input.KeyCode == Enum.KeyCode.W then moveFwd = true
			elseif input.KeyCode == Enum.KeyCode.S then moveBwd = true
			elseif input.KeyCode == Enum.KeyCode.A then moveLeft = true
			elseif input.KeyCode == Enum.KeyCode.D then moveRight = true
			elseif input.KeyCode == Enum.KeyCode.Q then moveDown = true
			elseif input.KeyCode == Enum.KeyCode.E then moveUp = true
			elseif input.KeyCode == Enum.KeyCode.Left then rotLeft = true
			elseif input.KeyCode == Enum.KeyCode.Right then rotRight = true
			elseif input.KeyCode == Enum.KeyCode.Up then rotUp = true
			elseif input.KeyCode == Enum.KeyCode.Down then rotDown = true
			end
		end))
		
		table.insert(globalConnections, UserInputService.InputEnded:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.W then moveFwd = false
			elseif input.KeyCode == Enum.KeyCode.S then moveBwd = false
			elseif input.KeyCode == Enum.KeyCode.A then moveLeft = false
			elseif input.KeyCode == Enum.KeyCode.D then moveRight = false
			elseif input.KeyCode == Enum.KeyCode.Q then moveDown = false
			elseif input.KeyCode == Enum.KeyCode.E then moveUp = false
			elseif input.KeyCode == Enum.KeyCode.Left then rotLeft = false
			elseif input.KeyCode == Enum.KeyCode.Right then rotRight = false
			elseif input.KeyCode == Enum.KeyCode.Up then rotUp = false
			elseif input.KeyCode == Enum.KeyCode.Down then rotDown = false
			end
		end))
		
		-- Update loop
		table.insert(globalConnections, RunService.RenderStepped:Connect(function(dt)
			if not frame.Visible then return end
			
			if dragging and dragInput then
				local delta = dragInput.Position - dragStart
				frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
			end
			
			local targetCF = nil
			local targetName = "FREE"
			
			if attachMode == "Head" then
				targetName = "PLAYER"
				local char = Players.LocalPlayer.Character
				local head = char and char:FindFirstChild("Head")
				if head then targetCF = head.CFrame end
			elseif attachMode == "Inspected" then
				local inspected = _G.RoEditor_CurrentInspected
				if inspected and inspected.Parent then
					targetName = string.sub(inspected.Name, 1, 10)
					if inspected:IsA("BasePart") then
						targetCF = inspected.CFrame
					elseif inspected:IsA("Model") then
						targetCF = inspected:GetPivot()
					end
				else
					targetName = "NO INSPECT"
				end
			end
			
			local camCFrame
			if targetCF then
				local offsetMove = Vector3.new()
				if moveFwd then offsetMove = offsetMove + Vector3.new(0, 0, -1) end
				if moveBwd then offsetMove = offsetMove + Vector3.new(0, 0, 1) end
				if moveLeft then offsetMove = offsetMove + Vector3.new(-1, 0, 0) end
				if moveRight then offsetMove = offsetMove + Vector3.new(1, 0, 0) end
				if moveUp then offsetMove = offsetMove + Vector3.new(0, 1, 0) end
				if moveDown then offsetMove = offsetMove + Vector3.new(0, -1, 0) end
				
				if offsetMove.Magnitude > 0 then
					attachOffset = attachOffset + offsetMove.Unit * (currentSpeed * 0.5) * dt
					offsetLbl.Text = string.format("Offset: %.1f, %.1f, %.1f", attachOffset.X, attachOffset.Y, attachOffset.Z)
				end
				
				camCFrame = targetCF * CFrame.new(attachOffset) * CFrame.Angles(0, math.rad(camRotationX), 0) * CFrame.Angles(math.rad(camRotationY), 0, 0)
				camPosition = camCFrame.Position
			else
				local flyMove = Vector3.new()
				local headingCF = CFrame.Angles(0, math.rad(camRotationX), 0) * CFrame.Angles(math.rad(camRotationY), 0, 0)
				if moveFwd then flyMove = flyMove + headingCF.LookVector end
				if moveBwd then flyMove = flyMove - headingCF.LookVector end
				if moveLeft then flyMove = flyMove - headingCF.RightVector end
				if moveRight then flyMove = flyMove + headingCF.RightVector end
				if moveUp then flyMove = flyMove + Vector3.new(0, 1, 0) end
				if moveDown then flyMove = flyMove - Vector3.new(0, 1, 0) end
				
				if flyMove.Magnitude > 0 then
					camPosition = camPosition + flyMove.Unit * currentSpeed * dt
				end
				
				if rotLeft then camRotationX = camRotationX + 60 * dt end
				if rotRight then camRotationX = camRotationX - 60 * dt end
				if rotUp then camRotationY = math.clamp(camRotationY + 60 * dt, -80, 80) end
				if rotDown then camRotationY = math.clamp(camRotationY - 60 * dt, -80, 80) end
				
				camCFrame = CFrame.new(camPosition) * CFrame.Angles(0, math.rad(camRotationX), 0) * CFrame.Angles(math.rad(camRotationY), 0, 0)
			end
			
			vpCamera.CFrame = camCFrame
			
			if tick() - lastSyncTime > 0.15 then
				lastSyncTime = tick()
				syncWorld(camPosition)
			end
			
			for item, clone in pairs(clones) do
				if item.Parent then
					if item:IsA("Model") then
						local pMap = characterPartMaps[item]
						if pMap then
							for originalPart, clonedPart in pairs(pMap) do
								if originalPart.Parent and clonedPart.Parent then
									clonedPart.CFrame = originalPart.CFrame
								end
							end
						end
					else
						clone.CFrame = item.CFrame
					end
				end
			end
			
			if not cameraPart then
				spawnCameraPart()
			end
			cameraPart.CFrame = camCFrame
			
			infoLabel.Text = string.format("FOV: %d | SPD: %d | %s", currentFov, currentSpeed, string.upper(targetName))
			
			-- Render simple timestamp clock on CCTV HUD
			local timestamp = os.date("%H:%M:%S")
			timeLabel.Text = timestamp
		end))
		
		return function()
			frame.Visible = not frame.Visible
			if frame.Visible then
				frame.Parent = mainGui
				initPosition()
				spawnCameraPart()
			else
				clearClones()
				destroyCameraPart()
			end
		end
	end
end
