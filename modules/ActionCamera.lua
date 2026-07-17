return function(UI)
	return function(mainGui, globalConnections, RunService)
		local Players = game:GetService("Players")
		local UserInputService = game:GetService("UserInputService")
		local ContextActionService = game:GetService("ContextActionService")
		local CAS_ACTION = "ActionCamera_InputSink"

		-- States
		local camPosition = Vector3.new(0, 10, 0)
		local camRotationX = 0 -- Yaw (degrees)
		local camRotationY = 0 -- Pitch (degrees)
		local currentSpeed = 5
		local currentFov = 70

		local attachMode = "Free" -- "Free", "Head", "Inspected"
		local attachOffset = Vector3.new(0, 3, 5)
		local keysActive = true
		local isActive = false -- are we currently overriding the real camera?

		-- Movement flags
		local moveFwd, moveBwd, moveLeft, moveRight, moveUp, moveDown = false, false, false, false, false, false
		local rotLeft, rotRight, rotUp, rotDown = false, false, false, false

		-- Physical camera marker Part in workspace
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
			cameraPart.CastShadow = false
			cameraPart.Parent = workspace
		end

		local function destroyCameraPart()
			if cameraPart then
				cameraPart:Destroy()
				cameraPart = nil
			end
		end

		-- Saved original camera state to restore when disabling
		local savedCamType = nil
		local savedCamCFrame = nil
		local savedCamFov = nil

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

		-- Saved humanoid state
		local savedWalkSpeed = nil
		local savedJumpPower = nil
		local savedJumpHeight = nil

		local function getHumanoid()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChildOfClass("Humanoid")
		end

		local function freezePlayer()
			local hum = getHumanoid()
			if not hum then return end
			savedWalkSpeed  = hum.WalkSpeed
			savedJumpPower  = hum.JumpPower
			savedJumpHeight = hum.JumpHeight
			hum.WalkSpeed  = 0
			hum.JumpPower  = 0
			hum.JumpHeight = 0
			-- Sink movement keys so character controller never sees them
			ContextActionService:BindActionAtPriority(
				CAS_ACTION,
				function() return Enum.ContextActionResult.Sink end,
				false,
				2001, -- above default character movement priority (2000)
				Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
				Enum.KeyCode.Q, Enum.KeyCode.E,
				Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
				Enum.KeyCode.Space
			)
		end

		local function unfreezePlayer()
			local hum = getHumanoid()
			if not hum then return end
			if savedWalkSpeed  ~= nil then hum.WalkSpeed  = savedWalkSpeed  end
			if savedJumpPower  ~= nil then hum.JumpPower  = savedJumpPower  end
			if savedJumpHeight ~= nil then hum.JumpHeight = savedJumpHeight end
			savedWalkSpeed, savedJumpPower, savedJumpHeight = nil, nil, nil
			-- Release the input sink
			pcall(function() ContextActionService:UnbindAction(CAS_ACTION) end)
			-- Clear any stuck movement flags
			moveFwd, moveBwd, moveLeft, moveRight, moveUp, moveDown = false, false, false, false, false, false
			rotLeft, rotRight, rotUp, rotDown = false, false, false, false
		end

		local function enableCamera()
			local wsCam = workspace.CurrentCamera
			savedCamType  = wsCam.CameraType
			savedCamCFrame = wsCam.CFrame
			savedCamFov   = wsCam.FieldOfView
			wsCam.CameraType = Enum.CameraType.Scriptable
			wsCam.FieldOfView = currentFov
			freezePlayer()
			isActive = true
		end

		local function disableCamera()
			if not isActive then return end
			local wsCam = workspace.CurrentCamera
			wsCam.CameraType  = savedCamType or Enum.CameraType.Custom
			wsCam.FieldOfView = savedCamFov or 70
			unfreezePlayer()
			isActive = false
		end

		-- UI
		local infoLabel = UI("TextLabel", {
			Size = UDim2.new(1, -10, 0, 15),
			Position = UDim2.new(0, 5, 0, 5),
			BackgroundTransparency = 1,
			Text = "FOV: 70 | SPD: 5 | FREE | CAM: OFF",
			TextColor3 = Color3.fromRGB(200, 200, 200),
			Font = Enum.Font.Code,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left
		})

		-- Helper to build hold buttons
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

		-- D-Pad
		local btnFwd   = makeHoldButton("Fwd",   function() moveFwd   = true end, function() moveFwd   = false end)
		local btnBwd   = makeHoldButton("Bwd",   function() moveBwd   = true end, function() moveBwd   = false end)
		local btnLeft  = makeHoldButton("Left",  function() moveLeft  = true end, function() moveLeft  = false end)
		local btnRight = makeHoldButton("Right", function() moveRight = true end, function() moveRight = false end)
		local btnUp    = makeHoldButton("Up",    function() moveUp    = true end, function() moveUp    = false end)
		local btnDown  = makeHoldButton("Down",  function() moveDown  = true end, function() moveDown  = false end)
		local btnRotL  = makeHoldButton("Rot L", function() rotLeft  = true end, function() rotLeft  = false end)
		local btnRotR  = makeHoldButton("Rot R", function() rotRight = true end, function() rotRight = false end)
		local btnTiltU = makeHoldButton("Tilt U",function() rotUp   = true end, function() rotUp   = false end)
		local btnTiltD = makeHoldButton("Tilt D",function() rotDown = true end, function() rotDown = false end)

		local dpadGrid = UI("Frame", {
			Size = UDim2.new(1, -10, 0, 95),
			BackgroundTransparency = 1,
			UI("UIGridLayout", { CellSize = UDim2.new(0, 42, 0, 26), CellPadding = UDim2.new(0, 6, 0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
		})

		local empty1 = UI("Frame", { BackgroundTransparency = 1, LayoutOrder = 1 })
		local empty2 = UI("Frame", { BackgroundTransparency = 1, LayoutOrder = 8 })

		btnFwd.LayoutOrder = 2; btnUp.LayoutOrder = 3; btnTiltU.LayoutOrder = 4
		btnLeft.LayoutOrder = 5; btnBwd.LayoutOrder = 6; btnRight.LayoutOrder = 7
		btnDown.LayoutOrder = 9; btnRotL.LayoutOrder = 10; btnRotR.LayoutOrder = 11; btnTiltD.LayoutOrder = 12

		empty1.Parent = dpadGrid; btnFwd.Parent = dpadGrid; btnUp.Parent = dpadGrid; btnTiltU.Parent = dpadGrid
		btnLeft.Parent = dpadGrid; btnBwd.Parent = dpadGrid; btnRight.Parent = dpadGrid
		empty2.Parent = dpadGrid; btnDown.Parent = dpadGrid; btnRotL.Parent = dpadGrid; btnRotR.Parent = dpadGrid; btnTiltD.Parent = dpadGrid

		-- Speed control
		local speedLbl = UI("TextLabel", { Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1, Text = "Speed: 5", TextColor3 = Color3.new(0.9, 0.9, 0.9), Font = Enum.Font.Code, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left })
		local speedSub = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "-", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local speedAdd = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.75, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "+", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = speedSub })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = speedAdd })
		local speedRow = UI("Frame", { Size = UDim2.new(1, -10, 0, 20), BackgroundTransparency = 1, speedLbl, speedSub, speedAdd })
		speedSub.MouseButton1Click:Connect(function() currentSpeed = math.max(1, currentSpeed - 1) speedLbl.Text = "Speed: " .. currentSpeed end)
		speedAdd.MouseButton1Click:Connect(function() currentSpeed = math.min(100, currentSpeed + 1) speedLbl.Text = "Speed: " .. currentSpeed end)

		-- FOV control
		local fovLbl = UI("TextLabel", { Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1, Text = "FOV: 70", TextColor3 = Color3.new(0.9, 0.9, 0.9), Font = Enum.Font.Code, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left })
		local fovSub = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "-", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local fovAdd = UI("TextButton", { Size = UDim2.new(0.22, 0, 1, 0), Position = UDim2.new(0.75, 0, 0, 0), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "+", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = fovSub })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = fovAdd })
		local fovRow = UI("Frame", { Size = UDim2.new(1, -10, 0, 20), BackgroundTransparency = 1, fovLbl, fovSub, fovAdd })
		fovSub.MouseButton1Click:Connect(function()
			currentFov = math.max(30, currentFov - 5)
			fovLbl.Text = "FOV: " .. currentFov
			if isActive then workspace.CurrentCamera.FieldOfView = currentFov end
		end)
		fovAdd.MouseButton1Click:Connect(function()
			currentFov = math.min(120, currentFov + 5)
			fovLbl.Text = "FOV: " .. currentFov
			if isActive then workspace.CurrentCamera.FieldOfView = currentFov end
		end)

		-- Keyboard controls toggle
		local keyBtn = UI("TextButton", { Size = UDim2.new(1, -10, 0, 22), BackgroundColor3 = Color3.fromRGB(40, 80, 50), Text = "Keyboard: ON", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = keyBtn })
		keyBtn.MouseButton1Click:Connect(function()
			keysActive = not keysActive
			keyBtn.Text = "Keyboard: " .. (keysActive and "ON" or "OFF")
			keyBtn.BackgroundColor3 = keysActive and Color3.fromRGB(40, 80, 50) or Color3.fromRGB(80, 40, 40)
		end)

		-- Camera toggle (actual take over / restore)
		local camToggleBtn = UI("TextButton", { Size = UDim2.new(1, -10, 0, 22), BackgroundColor3 = Color3.fromRGB(40, 40, 80), Text = "Enable Camera View: OFF", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = camToggleBtn })
		camToggleBtn.MouseButton1Click:Connect(function()
			if isActive then
				disableCamera()
				camToggleBtn.Text = "Enable Camera View: OFF"
				camToggleBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 80)
			else
				enableCamera()
				camToggleBtn.Text = "Enable Camera View: ON"
				camToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 100, 30)
			end
		end)

		-- Attachment modes
		local btnModeFree    = UI("TextButton", { Size = UDim2.new(0.31, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(80, 50, 30), Text = "Free",    TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local btnModeHead    = UI("TextButton", { Size = UDim2.new(0.31, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Head",    TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local btnModeInspect = UI("TextButton", { Size = UDim2.new(0.31, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Inspect", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnModeFree })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnModeHead })
		UI("UICorner", { CornerRadius = UDim.new(0, 4), Parent = btnModeInspect })

		local modeContainer = UI("Frame", {
			Size = UDim2.new(1, -10, 0, 24),
			BackgroundTransparency = 1,
			UI("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }),
			btnModeFree, btnModeHead, btnModeInspect
		})

		local function updateModeButtons()
			btnModeFree.BackgroundColor3    = attachMode == "Free"     and Color3.fromRGB(80, 50, 30) or Color3.fromRGB(45, 45, 50)
			btnModeHead.BackgroundColor3    = attachMode == "Head"     and Color3.fromRGB(80, 50, 30) or Color3.fromRGB(45, 45, 50)
			btnModeInspect.BackgroundColor3 = attachMode == "Inspect"  and Color3.fromRGB(80, 50, 30) or Color3.fromRGB(45, 45, 50)
		end

		btnModeFree.MouseButton1Click:Connect(function()    attachMode = "Free"    updateModeButtons() end)
		btnModeHead.MouseButton1Click:Connect(function()    attachMode = "Head"    updateModeButtons() end)
		btnModeInspect.MouseButton1Click:Connect(function() attachMode = "Inspect" updateModeButtons() end)

		-- Offset adjusters (for Head/Inspect modes)
		local offsetLbl = UI("TextLabel", { Size = UDim2.new(1, 0, 0, 15), BackgroundTransparency = 1, Text = "Offset: 0, 3, 5", TextColor3 = Color3.new(0.8, 0.8, 0.8), Font = Enum.Font.Code, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center })
		local function makeOffsetBtn(name, dx, dy, dz)
			local btn = UI("TextButton", { Size = UDim2.new(0.15, 0, 0, 18), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = name, TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 9, BorderSizePixel = 0 })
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
			makeOffsetBtn("X+", 1,0,0), makeOffsetBtn("X-", -1,0,0),
			makeOffsetBtn("Y+", 0,1,0), makeOffsetBtn("Y-", 0,-1,0),
			makeOffsetBtn("Z+", 0,0,1), makeOffsetBtn("Z-", 0,0,-1)
		})

		-- Utilities
		local btnDeploy    = UI("TextButton", { Size = UDim2.new(0.48, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Deploy Here",  TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
		local btnTeleport  = UI("TextButton", { Size = UDim2.new(0.48, 0, 0, 22), BackgroundColor3 = Color3.fromRGB(45, 45, 50), Text = "Go to Cam",    TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 10, BorderSizePixel = 0 })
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
				camPosition = head.Position + head.CFrame.LookVector * 3
				camRotationX = head.Orientation.Y
				camRotationY = 0
			end
		end)
		btnTeleport.MouseButton1Click:Connect(function()
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				root.CFrame = CFrame.new(camPosition + Vector3.new(0, 1.5, 0))
			end
		end)

		-- Scroll panel
		local scrollControls = UI("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, -30),
			Position = UDim2.new(0, 0, 0, 30),
			BackgroundTransparency = 1,
			ScrollBarThickness = 3,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(0,0,0,0),
			UI("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
			UI("UIPadding", { PaddingLeft = UDim.new(0,5), PaddingRight = UDim.new(0,5), PaddingTop = UDim.new(0,5) }),

			UI("TextLabel", { Size = UDim2.new(1,-10,0,12), BackgroundTransparency=1, Text="CAMERA VIEW", TextColor3=Color3.fromRGB(150,150,150), Font=Enum.Font.Code, TextSize=9, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=1 }),
			camToggleBtn,

			UI("TextLabel", { Size = UDim2.new(1,-10,0,12), BackgroundTransparency=1, Text="POSITIONING", TextColor3=Color3.fromRGB(150,150,150), Font=Enum.Font.Code, TextSize=9, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=3 }),
			dpadGrid,
			speedRow,
			fovRow,
			keyBtn,

			UI("Frame", { Size=UDim2.new(1,-10,0,1), BackgroundColor3=Color3.fromRGB(40,40,45), BorderSizePixel=0, LayoutOrder=9 }),

			UI("TextLabel", { Size = UDim2.new(1,-10,0,12), BackgroundTransparency=1, Text="ATTACHMENT", TextColor3=Color3.fromRGB(150,150,150), Font=Enum.Font.Code, TextSize=9, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=10 }),
			modeContainer,
			offsetLbl,
			offsetAdjustFrame,

			UI("Frame", { Size=UDim2.new(1,-10,0,1), BackgroundColor3=Color3.fromRGB(40,40,45), BorderSizePixel=0, LayoutOrder=15 }),

			UI("TextLabel", { Size = UDim2.new(1,-10,0,12), BackgroundTransparency=1, Text="UTILITIES", TextColor3=Color3.fromRGB(150,150,150), Font=Enum.Font.Code, TextSize=9, TextXAlignment=Enum.TextXAlignment.Left, LayoutOrder=16 }),
			utilFrame,
			infoLabel
		})

		camToggleBtn.LayoutOrder = 2
		dpadGrid.LayoutOrder = 4; speedRow.LayoutOrder = 5; fovRow.LayoutOrder = 6; keyBtn.LayoutOrder = 7
		modeContainer.LayoutOrder = 11; offsetLbl.LayoutOrder = 12; offsetAdjustFrame.LayoutOrder = 13
		utilFrame.LayoutOrder = 17; infoLabel.LayoutOrder = 18

		-- Window frame
		local frame
		local titleBar = UI("Frame", { Size = UDim2.new(1, 0, 0, 25), BackgroundColor3 = Color3.fromRGB(30, 30, 35),
			UI("TextLabel", { Size = UDim2.new(1, -55, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1, Text = "Action Camera", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }),
			UI("TextButton", { Size = UDim2.new(0, 25, 1, 0), Position = UDim2.new(1, -25, 0, 0), BackgroundColor3 = Color3.fromRGB(150, 40, 40), Text = "X", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 12, Events = { MouseButton1Click = function()
				disableCamera()
				destroyCameraPart()
				frame.Visible = false
			end } }),
			(function()
				local btn
				btn = UI("TextButton", { Size = UDim2.new(0, 25, 1, 0), Position = UDim2.new(1, -50, 0, 0), BackgroundColor3 = Color3.fromRGB(40, 80, 150), Text = "-", TextColor3 = Color3.new(1,1,1), Font = Enum.Font.Code, TextSize = 12, Events = { MouseButton1Click = function()
					local collapsed = btn.Text == "-"
					btn.Text = collapsed and "+" or "-"
					frame.Size = UDim2.new(0, 200, 0, collapsed and 25 or 380)
					scrollControls.Visible = not collapsed
				end } })
				return btn
			end)()
		})

		frame = UI("Frame", {
			Name = "ActionCameraFrame",
			Size = UDim2.new(0, 200, 0, 380),
			Position = UDim2.new(0.5, -100, 0.5, -190),
			BackgroundColor3 = Color3.fromRGB(20, 20, 25),
			BorderSizePixel = 1,
			BorderColor3 = Color3.fromRGB(50, 50, 55),
			Visible = false,
			Parent = mainGui,
			titleBar, scrollControls
		})
		UI("UICorner", { CornerRadius = UDim.new(0, 8), Parent = frame })
		UI("UICorner", { CornerRadius = UDim.new(0, 8), Parent = titleBar })

		-- Window drag
		local dragging, dragStart, startPos, dragInput
		titleBar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, dragStart, startPos = true, input.Position, frame.Position
			end
		end)
		titleBar.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
		end)
		frame.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement then dragInput = input end
		end)

		-- Keyboard listeners
		table.insert(globalConnections, UserInputService.InputBegan:Connect(function(input, gp)
			if not frame.Visible or not keysActive or not isActive or gp then return end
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

		-- Main update loop
		table.insert(globalConnections, RunService.RenderStepped:Connect(function(dt)
			if not frame.Visible then return end

			-- Drag window
			if dragging and dragInput then
				local delta = dragInput.Position - dragStart
				frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
			end

			-- Resolve attachment target CFrame
			local targetCF = nil
			local targetName = "FREE"

			if attachMode == "Head" then
				targetName = "PLAYER"
				local char = Players.LocalPlayer.Character
				local head = char and char:FindFirstChild("Head")
				if head then targetCF = head.CFrame end
			elseif attachMode == "Inspect" then
				local inspected = _G.RoEditor_CurrentInspected
				if inspected and inspected.Parent then
					targetName = string.sub(inspected.Name, 1, 10)
					if inspected:IsA("BasePart") then
						targetCF = inspected.CFrame
					elseif inspected:IsA("Model") then
						targetCF = inspected:GetPivot()
					end
				else
					targetName = "NO TARGET"
				end
			end

			-- Compute camera CFrame
			local camCFrame
			if targetCF then
				-- Adjust offset with movement keys when attached
				local offsetMove = Vector3.new()
				if moveFwd   then offsetMove += Vector3.new(0,0,-1) end
				if moveBwd   then offsetMove += Vector3.new(0,0,1)  end
				if moveLeft  then offsetMove += Vector3.new(-1,0,0) end
				if moveRight then offsetMove += Vector3.new(1,0,0)  end
				if moveUp    then offsetMove += Vector3.new(0,1,0)  end
				if moveDown  then offsetMove += Vector3.new(0,-1,0) end
				if offsetMove.Magnitude > 0 then
					attachOffset += offsetMove.Unit * (currentSpeed * 0.5) * dt
					offsetLbl.Text = string.format("Offset: %.1f, %.1f, %.1f", attachOffset.X, attachOffset.Y, attachOffset.Z)
				end
				if rotLeft  then camRotationX += 60 * dt end
				if rotRight then camRotationX -= 60 * dt end
				if rotUp    then camRotationY = math.clamp(camRotationY + 60 * dt, -80, 80) end
				if rotDown  then camRotationY = math.clamp(camRotationY - 60 * dt, -80, 80) end

				camCFrame = targetCF * CFrame.new(attachOffset)
					* CFrame.Angles(0, math.rad(camRotationX), 0)
					* CFrame.Angles(math.rad(camRotationY), 0, 0)
				camPosition = camCFrame.Position
			else
				-- Free fly
				local headingCF = CFrame.Angles(0, math.rad(camRotationX), 0) * CFrame.Angles(math.rad(camRotationY), 0, 0)
				local flyMove = Vector3.new()
				if moveFwd   then flyMove += headingCF.LookVector  end
				if moveBwd   then flyMove -= headingCF.LookVector  end
				if moveLeft  then flyMove -= headingCF.RightVector end
				if moveRight then flyMove += headingCF.RightVector end
				if moveUp    then flyMove += Vector3.new(0,1,0)    end
				if moveDown  then flyMove -= Vector3.new(0,1,0)    end
				if flyMove.Magnitude > 0 then
					camPosition += flyMove.Unit * currentSpeed * dt
				end
				if rotLeft  then camRotationX += 60 * dt end
				if rotRight then camRotationX -= 60 * dt end
				if rotUp    then camRotationY = math.clamp(camRotationY + 60 * dt, -80, 80) end
				if rotDown  then camRotationY = math.clamp(camRotationY - 60 * dt, -80, 80) end

				camCFrame = CFrame.new(camPosition)
					* CFrame.Angles(0, math.rad(camRotationX), 0)
					* CFrame.Angles(math.rad(camRotationY), 0, 0)
			end

			-- Move the physical marker part
			if cameraPart then
				cameraPart.CFrame = camCFrame
			end

			-- Push to real camera if active
			if isActive then
				local wsCam = workspace.CurrentCamera
				if wsCam.CameraType ~= Enum.CameraType.Scriptable then
					wsCam.CameraType = Enum.CameraType.Scriptable
				end
				wsCam.CFrame = camCFrame
				wsCam.FieldOfView = currentFov
			end

			infoLabel.Text = string.format("FOV:%d SPD:%d %s CAM:%s", currentFov, currentSpeed, targetName, isActive and "ON" or "OFF")
		end))

		-- Toggle function (called by the CCTV button in the toolbar)
		return function()
			frame.Visible = not frame.Visible
			if frame.Visible then
				frame.Parent = mainGui
				initPosition()
				spawnCameraPart()
			else
				disableCamera()
				destroyCameraPart()
			end
		end
	end
end
