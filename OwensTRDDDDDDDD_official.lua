-- OWEN'S TRD (standalone client version)
-- Intended for use in your own Roblox experience. Client-only effects do not grant server permissions or replicate authoritative changes.
-- One standalone file. Run it as your usual client run or a LocalScript.
if game:GetService("RunService"):IsClient() then
	local Players = game:GetService("Players")
	local TweenService = game:GetService("TweenService")
	local AvatarEditorService = game:GetService("AvatarEditorService")
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	-- Logo theme: navy, royal blue, periwinkle and rose
	local BG = Color3.fromRGB(10, 29, 70) -- window and pages
	local BUTTON = Color3.fromRGB(21, 45, 98)
	local HOVER = Color3.fromRGB(34, 62, 128)
	local SELECTED = Color3.fromRGB(10, 66, 176) -- selected tab, worn item, ON
	local INPUT = Color3.fromRGB(4, 18, 50) -- text boxes, OFF
	local BORDER = Color3.fromRGB(98, 109, 192)
	local ACCENT = Color3.fromRGB(208, 130, 142) -- rose highlights
	local TEXT = Color3.fromRGB(248, 249, 252)
	local MUTED = Color3.fromRGB(188, 196, 232)
	local LOGO = "rbxthumb://type=Asset&id=99788665529537&w=420&h=420" -- minimized button image
	local WHITE = Color3.new(1, 1, 1) -- only for the color picker controls
	local CATEGORIES = { -- label, catalog type, accessory type
		{"Hats", "Hat", "Hat"}, {"Hair", "HairAccessory", "Hair"},
		{"Face", "FaceAccessory", "Face"}, {"Neck", "NeckAccessory", "Neck"},
		{"Shoulder", "ShoulderAccessory", "Shoulder"}, {"Front", "FrontAccessory", "Front"},
		{"Back", "BackAccessory", "Back"}, {"Waist", "WaistAccessory", "Waist"},
		{"Shirts", "Shirt"}, {"Pants", "Pants"},
	}
	local SKIN_PROPS = {"HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor"}
	local SKINS = {
		"FFE0C4", "F5C9A3", "EAB38A", "D99A6C", "C68642", "A86B3C",
		"8D5524", "6B3F22", "4A2C17", "FFC8DD", "CDB4DB", "BDE0FE",
	}

	---------------- appearance (local only)
	local original -- {desc, items, colors} for the current character
	local look -- customised HumanoidDescription, nil = original
	local busy = false
	local searchCache = {}
	local cast -- Character/Skin changer, set up near the end of the script

	local function humanoidOf()
		local character = player.Character
		return character and character:FindFirstChildOfClass("Humanoid"), character
	end

	local function isClothing(object)
		return object:IsA("Accessory") or object:IsA("Shirt") or object:IsA("Pants")
	end

	local function capture()
		local humanoid, character = humanoidOf()
		if not humanoid then return false end
		if original and original.character == character then return true end
		local ok, desc = pcall(function()
			local applied = humanoid:FindFirstChildOfClass("HumanoidDescription")
			return applied and applied:Clone() or Players:GetHumanoidDescriptionFromUserId(math.max(player.UserId, 1))
		end)
		if not ok then warn(desc) return false end
		original = {character = character, desc = desc, items = {}, colors = {}}
		for _, child in character:GetChildren() do
			if isClothing(child) then table.insert(original.items, child) end
			if child:IsA("BasePart") then original.colors[child] = child.Color end
		end
		return true
	end

	-- client-side AddAccessory does not weld, so weld by matching attachments
	local function weld(accessory, character)
		local handle = accessory:FindFirstChild("Handle")
		if not handle then return end
		for _, child in handle:GetChildren() do
			if child:IsA("Weld") then child:Destroy() end
		end
		local mine = handle:FindFirstChildOfClass("Attachment")
		local target, part = nil, character:FindFirstChild("Head")
		for _, found in character:GetDescendants() do
			if mine and found:IsA("Attachment") and found.Name == mine.Name and found.Parent.Parent == character then
				target, part = found, found.Parent
				break
			end
		end
		if not part then return end
		handle.Anchored, handle.CanCollide, handle.Massless = false, false, true
		local joint = Instance.new("Weld")
		joint.Name = "AccessoryWeld"
		joint.Part0, joint.Part1 = part, handle
		joint.C0 = target and target.CFrame or CFrame.new(0, part.Size.Y / 2, 0)
		joint.C1 = mine and mine.CFrame or CFrame.identity
		handle.CFrame = part.CFrame * joint.C0 * joint.C1:Inverse()
		joint.Parent = handle
	end

	local function removeHead(character)
		local copy = character:FindFirstChild("MavHead")
		if not copy then return end
		copy:Destroy()
		for object, value in original.hidden or {} do object.Transparency = value end
		original.hidden = nil
	end

	local function clearClothing(character)
		removeHead(character)
		for _, child in character:GetChildren() do
			if isClothing(child) then
				if table.find(original.items, child) then child.Parent = nil else child:Destroy() end
			end
		end
	end

	-- R6 can't build catalog heads itself, so borrow the head from an R15 copy
	local function buildModel(desc, rigType)
		if rigType ~= Enum.HumanoidRigType.R6 or desc.Head == 0 then
			return Players:CreateHumanoidModelFromDescription(desc, rigType)
		end
		local donor = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		local base = desc:Clone()
		base.Head = 0
		return Players:CreateHumanoidModelFromDescription(base, rigType), donor
	end

	-- hides the real head and welds a visual copy of the new one over it
	local function overlayHead(character, source)
		local real, head = character:FindFirstChild("Head"), source:FindFirstChild("Head")
		if not (real and head) then return nil end
		local copy = head:Clone()
		for _, object in copy:GetDescendants() do
			if object:IsA("JointInstance") or object:IsA("WeldConstraint") or object:IsA("Attachment") or object:IsA("WrapTarget") then object:Destroy() end
		end
		copy.Name = "MavHead"
		copy.Anchored, copy.CanCollide, copy.CanQuery, copy.Massless = false, false, false, true
		copy.CFrame = real.CFrame
		local hidden = {[real] = real.Transparency}
		for _, object in real:GetChildren() do
			if object:IsA("Decal") then hidden[object] = object.Transparency end
		end
		for object in hidden do object.Transparency = 1 end
		local joint = Instance.new("WeldConstraint")
		joint.Part0, joint.Part1 = real, copy
		joint.Parent = copy
		copy.Parent = character
		return hidden, copy
	end

	local function apply(desc)
		if busy then return false end
		if cast then cast.reset() end
		if not capture() then return false end
		busy = true
		local ok, err = pcall(function()
			local humanoidNow = humanoidOf()
			local model, donor = buildModel(desc, humanoidNow.RigType)
			local humanoid, character = humanoidOf()
			if character ~= original.character then
				model:Destroy()
				error("character changed")
			end
			clearClothing(character)
			for _, child in model:GetChildren() do
				if isClothing(child) then
					child.Parent = character
					if child:IsA("Accessory") then weld(child, character) end
				end
			end
			local colors = character:FindFirstChildOfClass("BodyColors")
			local source = model:FindFirstChildOfClass("BodyColors")
			for _, child in character:GetChildren() do
				local match = model:FindFirstChild(child.Name)
				if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" and match then
					child.Color = match.Color
				end
			end
			if colors and source then
				for _, prop in SKIN_PROPS do colors[prop .. "3"] = source[prop .. "3"] end
			end
			if desc.Head > 0 then
				original.hidden = overlayHead(character, donor or model)
			end
			if donor then donor:Destroy() end
			model:Destroy()
		end)
		busy = false
		if ok then look = desc:Clone() else warn("Avatar change failed: " .. tostring(err)) end
		return ok
	end

	local function restoreAll()
		if busy then return false end
		if cast and not look then cast.reset() end
		if not capture() then return false end
		local character = original.character
		clearClothing(character)
		for _, item in original.items do
			item.Parent = character
			if item:IsA("Accessory") then weld(item, character) end
		end
		for part, color in original.colors do part.Color = color end
		local colors = character:FindFirstChildOfClass("BodyColors")
		if colors then
			for _, prop in SKIN_PROPS do colors[prop .. "3"] = original.desc[prop] end
		end
		look = nil
		return true
	end

	local function current()
		if not capture() then return nil end
		return (look or original.desc):Clone()
	end

	---------------- interface
	local function tween(object, props, seconds, style)
		TweenService:Create(object, TweenInfo.new(seconds or 0.2, style or Enum.EasingStyle.Quint), props):Play()
	end
	local function make(class, props, parent)
		local object = Instance.new(class)
		for key, value in props do object[key] = value end
		object.Parent = parent
		return object
	end
	local function round(object, radius)
		make("UICorner", {CornerRadius = UDim.new(0, radius or 12)}, object)
	end
	local function outline(object)
		make("UIStroke", {Color = BORDER, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, object)
	end
	local function text(parent, value, props)
		local label = make("TextLabel", {BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextColor3 = TEXT, TextSize = 14, TextWrapped = true, Text = value}, parent)
		for key, v in props or {} do label[key] = v end
		return label
	end
	-- Hover and selected colors. "Selected" is an attribute, so hovering never overwrites it.
	local function themed(b)
		local hovered = false
		local function color()
			return b:GetAttribute("Selected") and SELECTED or hovered and HOVER or BUTTON
		end
		local function paint() tween(b, {BackgroundColor3 = color()}, 0.12) end
		b.AutoButtonColor = false
		b.BackgroundColor3 = color()
		b:GetAttributeChangedSignal("Selected"):Connect(paint)
		b.MouseEnter:Connect(function() hovered = true; paint() end)
		b.MouseLeave:Connect(function() hovered = false; paint() end)
		outline(b)
		local stroke = b:FindFirstChildOfClass("UIStroke")
		local function edge() stroke.Color = b:GetAttribute("Selected") and ACCENT or BORDER end
		b:GetAttributeChangedSignal("Selected"):Connect(edge)
		edge()
	end
	local function button(parent, value, onClick, props)
		local b = make("TextButton", {BackgroundColor3 = BUTTON, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 14, Text = value, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 42)}, parent)
		for key, v in props or {} do b[key] = v end
		round(b, 8)
		-- Skin swatches keep their own color
		if b.BackgroundColor3 == BUTTON then themed(b) else outline(b) end
		local scale = make("UIScale", {}, b)
		b.MouseEnter:Connect(function() tween(scale, {Scale = 1.02}, 0.12) end)
		b.MouseLeave:Connect(function() tween(scale, {Scale = 1}, 0.12) end)
		b.Activated:Connect(function()
			scale.Scale = 0.96
			tween(scale, {Scale = 1}, 0.2)
			onClick(b)
		end)
		return b
	end
	local function scroller(parent, props)
		local frame = make("ScrollingFrame", {BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = ACCENT, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y}, parent)
		for key, v in props do frame[key] = v end
		return frame
	end

	-- Build a self-contained client GUI; no server-created AdminUI is required.
	local gui = make("ScreenGui", {Name = "OwensTRD", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, playerGui)
	local window = make("Frame", {Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.92, 0, 0.86, 0), BackgroundColor3 = BG, BorderSizePixel = 0}, gui)
	make("UISizeConstraint", {MinSize = Vector2.new(300, 260), MaxSize = Vector2.new(660, 460)}, window)
	window.ClipsDescendants = true
	round(window, 16)
	outline(window)
	local heading = text(window, "Owen's TRD", {Position = UDim2.fromOffset(18, 8), Size = UDim2.new(1, -76, 0, 34), Font = Enum.Font.GothamBlack, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left})
	make("UIGradient", {Color = ColorSequence.new(TEXT, ACCENT)}, heading)
	make("Frame", {Position = UDim2.fromOffset(14, 47), Size = UDim2.new(1, -28, 0, 1), BackgroundColor3 = ACCENT, BorderSizePixel = 0}, window)
	local minimizeButton = make("TextButton", {Name = "MinimizeButton", Position = UDim2.new(1, -46, 0, 9), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = BUTTON, TextColor3 = TEXT, Text = "−", Font = Enum.Font.GothamMedium, TextSize = 20, BorderSizePixel = 0}, window)
	round(minimizeButton, 8)
	themed(minimizeButton)
	local tabBar = make("Frame", {Name = "TabBar", Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 0, 38), BackgroundTransparency = 1}, window)
	local holder = make("Frame", {Name = "Holder", Position = UDim2.fromOffset(14, 104), Size = UDim2.new(1, -28, 1, -116), BackgroundColor3 = BG, BorderSizePixel = 0}, window)
	round(holder, 12)
	local movePage = make("Frame", {Name = "MovePage", Position = holder.Position, Size = holder.Size, BackgroundColor3 = BG, BorderSizePixel = 0, Visible = true, ZIndex = 4}, window)
	local toolsPage = make("Frame", {Name = "ToolsPage", Position = holder.Position, Size = holder.Size, BackgroundColor3 = BG, BorderSizePixel = 0, Visible = false, ZIndex = 4}, window)
	round(movePage, 12)
	round(toolsPage, 12)
	local moveList = scroller(movePage, {Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -20)})
	local toolsList = scroller(toolsPage, {Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -20)})
	make("UIListLayout", {Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder}, moveList)
	make("UIPadding", {PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 6)}, moveList)
	make("UIListLayout", {Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder}, toolsList)
	make("UIPadding", {PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 6)}, toolsList)
	local page = make("TextButton", {Name = "AvatarPage", Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = BG, Position = holder.Position, Size = holder.Size, Visible = false, ZIndex = 5}, window)
	round(page, 12)
	-- Dragging (touch and mouse) plus the floating minimized button
	do
		local InputService = game:GetService("UserInputService")
		window.Active = true -- stop drags on the window from also turning the camera

		local bubble = make("TextButton", {Name = "RestoreButton", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(64, 64), BackgroundColor3 = BUTTON, TextColor3 = TEXT, Text = "O", Font = Enum.Font.GothamMedium, TextSize = 26, BorderSizePixel = 0, AutoButtonColor = false, Visible = false}, gui)
		round(bubble, 16)
		make("UIStroke", {Color = ACCENT, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, bubble)
		-- The whole logo, unstretched; the "O" underneath only shows if the image hasn't loaded
		local logo = make("ImageLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = LOGO, ScaleType = Enum.ScaleType.Fit}, bubble)
		round(logo, 16)
		local bubbleScale = make("UIScale", {}, bubble)
		local windowScale = make("UIScale", {}, window)

		-- Introduction: about 2.5 seconds, tap to skip
		window.Visible = false
		local intro = make("TextButton", {Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = BG, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.8, 0, 0, 160), ZIndex = 20}, gui)
		make("UISizeConstraint", {MaxSize = Vector2.new(460, 160)}, intro)
		round(intro, 16)
		local title = text(intro, "OWEN'S TRD", {Position = UDim2.fromOffset(16, 30), Size = UDim2.new(1, -32, 0, 44), Font = Enum.Font.GothamBlack, TextSize = 32, TextTransparency = 1, ZIndex = 21})
		local welcome = text(intro, "Welcome to Owen's TRD. Everything you need, organized in one place.", {Position = UDim2.fromOffset(24, 86), Size = UDim2.new(1, -48, 0, 44), TextColor3 = MUTED, TextTransparency = 1, ZIndex = 21})
		local done = false
		local function finish()
			if done then return end
			done = true
			tween(intro, {BackgroundTransparency = 1}, 0.3)
			tween(title, {TextTransparency = 1}, 0.25)
			tween(welcome, {TextTransparency = 1}, 0.25)
			task.delay(0.3, function()
				intro:Destroy()
				windowScale.Scale = 0.9
				window.Visible = true
				tween(windowScale, {Scale = 1}, 0.3)
			end)
		end
		intro.Activated:Connect(finish)
		tween(intro, {BackgroundTransparency = 0}, 0.4)
		tween(title, {TextTransparency = 0}, 0.6)
		task.delay(0.35, function()
			if not done then tween(welcome, {TextTransparency = 0}, 0.5) end
		end)
		task.delay(2.2, finish)

		-- Centre an object on a screen point, keeping all of it on screen
		local function place(object, x, y)
			local screen, half = gui.AbsoluteSize, object.AbsoluteSize / 2
			x = math.clamp(x, math.min(half.X, screen.X / 2), math.max(screen.X - half.X, screen.X / 2))
			y = math.clamp(y, math.min(half.Y, screen.Y / 2), math.max(screen.Y - half.Y, screen.Y / 2))
			object.Position = UDim2.fromOffset(x, y)
		end
		local function centreOf(object)
			return object.AbsolutePosition - gui.AbsolutePosition + object.AbsoluteSize / 2
		end

		local dragTarget, dragInput, dragStart, startCentre
		local dragged = false

		-- A window drag may only start on an area that isn't a button or a scrolling list
		local function canDragWindow(position)
			local onWindow = false
			for _, object in playerGui:GetGuiObjectsAtPosition(position.X, position.Y) do
				if object == window then
					onWindow = true
				elseif object:IsDescendantOf(window) and object ~= page and (object:IsA("GuiButton") or object:IsA("ScrollingFrame")) then
					return false
				end
			end
			return onWindow
		end
		local function onBubble(position)
			return table.find(playerGui:GetGuiObjectsAtPosition(position.X, position.Y), bubble) ~= nil
		end

		InputService.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
			if dragInput and dragInput.UserInputState ~= Enum.UserInputState.End then return end
			if bubble.Visible and onBubble(input.Position) then
				dragTarget = bubble
			elseif window.Visible and canDragWindow(input.Position) then
				dragTarget = window
			else
				return
			end
			dragInput, dragStart, startCentre, dragged = input, input.Position, centreOf(dragTarget), false
		end)
		InputService.InputChanged:Connect(function(input)
			if not dragInput then return end
			local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement
			if input ~= dragInput and not mouse then return end
			local delta = input.Position - dragStart
			if delta.Magnitude > 8 then dragged = true end -- small wobbles still count as a tap
			if dragged then place(dragTarget, startCentre.X + delta.X, startCentre.Y + delta.Y) end
		end)
		InputService.InputEnded:Connect(function(input)
			if input == dragInput or (dragInput and input.UserInputType == Enum.UserInputType.MouseButton1) then dragInput = nil end
		end)

		local bubblePlaced = false
		minimizeButton.Activated:Connect(function()
			local corner = centreOf(minimizeButton)
			window.Visible = false -- only hides the GUI; Fly, Noclip and ESP keep running
			bubble.Visible = true
			if not bubblePlaced then
				bubblePlaced = true
				place(bubble, corner.X, corner.Y)
			end
			dragged = false
			bubbleScale.Scale = 0.5
			tween(bubbleScale, {Scale = 1}, 0.25, Enum.EasingStyle.Back)
		end)
		bubble.Activated:Connect(function()
			if dragged then return end -- this was a drag, not a tap
			bubble.Visible = false
			window.Visible = true
			windowScale.Scale = 0.85
			tween(windowScale, {Scale = 1}, 0.18)
		end)

		-- Keep moved objects on screen after rotating or resizing
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			task.defer(function()
				for _, object in {window, bubble} do
					if object.Position.X.Scale == 0 then place(object, object.Position.X.Offset, object.Position.Y.Offset) end
				end
			end)
		end)
	end

	local preview = make("ViewportFrame", {Size = UDim2.new(0.35, -6, 1, -40), BackgroundColor3 = BUTTON, Ambient = Color3.fromRGB(200, 200, 200)}, page)
	round(preview)
	local world = make("WorldModel", {}, preview)
	local camera = make("Camera", {FieldOfView = 40}, preview)
	preview.CurrentCamera = camera
	local status = text(page, "", {Position = UDim2.new(0, 0, 1, -36), Size = UDim2.new(0.35, -6, 0, 36), TextSize = 12})
	local toastId = 0
	local function toast(message)
		toastId += 1
		local id = toastId
		status.Text = message
		-- The status line lives on the Avatar page, so other tabs show messages in the title bar
		heading.Text = page.Visible and "Owen's TRD" or message
		heading.TextSize = page.Visible and 22 or 15
		task.delay(2.5, function()
			if id == toastId then status.Text = ""; heading.Text = "Owen's TRD"; heading.TextSize = 22 end
		end)
	end

	---------------- preview state (separate from the real character)
	local AssetService = game:GetService("AssetService")
	local draft, headPick, skinPicked, trial
	local function blankDescription()
		local desc = Instance.new("HumanoidDescription") -- no clothing or accessories
		local grey = Color3.fromRGB(163, 162, 165) -- the default colors are black
		for _, prop in SKIN_PROPS do desc[prop] = grey end
		return desc
	end
	local function characterRig()
		local humanoid = humanoidOf()
		return humanoid and humanoid.RigType or Enum.HumanoidRigType.R15
	end
	local function compose(forRig)
		local d = draft:Clone()
		return d
	end

	local previewId = 0
	local function showPreview(desc, onFail, onDone)
		previewId += 1
		local id, forRig = previewId, characterRig()
		desc = desc or compose(forRig)
		task.spawn(function()
			local ok, model, donor = pcall(buildModel, desc, forRig)
			if id ~= previewId then
				if ok then model:Destroy() end
				if donor then donor:Destroy() end
				return
			end
			if not ok then
				warn("Preview failed: " .. tostring(model))
				toast("Couldn't load that, try again")
				if onFail then onFail() end
				return
			end
			world:ClearAllChildren()
			model.Parent = world
			model:PivotTo(CFrame.new())
			if donor then
				local _, copy = overlayHead(model, donor)
				if copy then copy.Anchored = true end
				donor:Destroy()
			end
			local loaded = 0
			for _, child in model:GetChildren() do
				if child:IsA("Accessory") then
					loaded += 1
					local handle = child:FindFirstChild("Handle")
					if handle and not handle:FindFirstChildOfClass("WrapLayer") then
						weld(child, model)
						handle.Anchored = true -- the viewport has no physics to hold it
					end
				end
			end
			if loaded < #desc:GetAccessories(true) then
				warn("Preview loaded " .. loaded .. " of " .. #desc:GetAccessories(true) .. " accessories")
				toast("Some items didn't load")
			end
			local centre, size = model:GetBoundingBox()
			local distance = math.max(size.Y, size.X * 2, 5) * 1.75
			camera.CFrame = CFrame.lookAt(centre.Position + Vector3.new(0, 0.3, -distance), centre.Position)
			if onDone then onDone() end
		end)
	end

	local chips = scroller(page, {Position = UDim2.fromScale(0.35, 0), Size = UDim2.new(0.65, 0, 0, 44), ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X})
	make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, chips)
	make("UIPadding", {PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2)}, chips)
	local content = scroller(page, {Position = UDim2.new(0.35, 0, 0, 54), Size = UDim2.new(0.65, 0, 1, -54)})
	local searchBox = make("TextBox", {Position = UDim2.new(0.35, 3, 0, 52), Size = UDim2.new(0.65, -48, 0, 34), BackgroundColor3 = INPUT, TextColor3 = TEXT, PlaceholderColor3 = MUTED, PlaceholderText = "Search by name...", Text = "", Font = Enum.Font.GothamMedium, TextSize = 13, ClearTextOnFocus = false, BorderSizePixel = 0, Visible = false}, page)
	round(searchBox, 8)
	outline(searchBox)
	local clearButton = button(page, "X", function() searchBox.Text = "" end, {Position = UDim2.new(1, -38, 0, 52), Size = UDim2.fromOffset(34, 34), Visible = false})

	local view, listing, onSearch = 0, 0, nil
	local function layout(grid)
		content:ClearAllChildren()
		content.CanvasPosition = Vector2.zero
		if grid then
			make("UIGridLayout", {CellSize = UDim2.new(0.333, -10, 0, 136), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder}, content)
		else
			make("UIListLayout", {Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder}, content)
		end
		make("UIPadding", {PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 7), PaddingTop = UDim.new(0, 3)}, content)
	end
	local function newView(grid, searchable)
		view += 1
		listing += 1
		onSearch = nil
		searchBox.Text = ""
		searchBox.Visible, clearButton.Visible = searchable == true, searchable == true
		local top = searchable and 96 or 54
		content.Size = UDim2.new(0.65, 0, 1, -top)
		content.Position = UDim2.new(0.35, 40, 0, top)
		tween(content, {Position = UDim2.new(0.35, 0, 0, top)}, 0.3)
		layout(grid)
		if trial then trial = false; showPreview() end
		return view
	end

	local wearing, wearAgain = false, false
	local function wear()
		if wearing then wearAgain = true return end
		wearing = true
		task.spawn(function()
			repeat
				wearAgain = false
				if not apply(compose(characterRig())) then toast("Couldn't wear it, check Output") end
			until not wearAgain
			wearing = false
		end)
	end

	local function change(edit, message)
		local before, hadSkin = draft, skinPicked
		draft = draft:Clone()
		edit(draft)
		trial = false
		local after = draft
		showPreview(nil, function()
			if draft == after then draft, skinPicked = before, hadSkin end
		end, wear)
		toast(message)
	end

	local function card(id, name, info, worn, onClick, kind)
		local b = button(content, "", onClick, {})
		b:SetAttribute("Selected", worn == true)
		make("ImageLabel", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 3), Size = UDim2.fromOffset(62, 62), Image = "rbxthumb://type=" .. (kind or "Asset") .. "&id=" .. id .. "&w=150&h=150"}, b)
		text(b, name, {Position = UDim2.fromOffset(3, 66), Size = UDim2.new(1, -6, 0, 28), TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd})
		text(b, info, {Position = UDim2.fromOffset(3, 95), Size = UDim2.new(1, -6, 0, 14), TextSize = 10, TextColor3 = MUTED})
		local action = text(b, worn and "Remove" or "Apply", {Position = UDim2.fromOffset(3, 111), Size = UDim2.new(1, -6, 0, 16), TextSize = 12})
		b:GetAttributeChangedSignal("Selected"):Connect(function()
			action.Text = b:GetAttribute("Selected") and "Remove" or "Apply"
		end)
		return b
	end

	local function removeAccessory(desc, id)
		local items, removed = desc:GetAccessories(true), false
		for i = #items, 1, -1 do
			if items[i].AssetId == id then
				table.remove(items, i)
				removed = true
			end
		end
		desc:SetAccessories(items, true)
		return removed
	end

	local function info(item)
		local price = item.Price and (item.Price == 0 and "Free" or "R$ " .. item.Price) or "Off sale"
		return item.CreatorName and price .. " · " .. item.CreatorName or price
	end

	-- Roblox catalog search, cached per type and keyword
	local function fetch(key, setup, query)
		local cacheKey = key .. "|" .. query
		if not searchCache[cacheKey] then
			local ok, result = pcall(function()
				local params = CatalogSearchParams.new()
				setup(params)
				params.SearchKeyword = query
				local pages = AvatarEditorService:SearchCatalog(params)
				return {pages = pages, items = table.clone(pages:GetCurrentPage())}
			end)
			if not ok then warn(result) return nil end
			searchCache[cacheKey] = result
		end
		return searchCache[cacheKey]
	end

	local function showResults(key, setup, draw)
		local mine = newView(true, true)
		local function run()
			listing += 1
			local ticket = listing
			local query = string.lower((searchBox.Text:gsub("^%s+", ""):gsub("%s+$", "")))
			task.delay(query == "" and 0 or 0.35, function()
				if ticket ~= listing or mine ~= view then return end
				layout(true)
				local loading = text(content, "Loading...")
				local result = fetch(key, setup, query)
				if ticket ~= listing or mine ~= view then return end
				loading:Destroy()
				local shown, count = {}, 0
				local function add(item)
					if shown[item.Id] then return end
					shown[item.Id] = true
					count += 1
					draw(item).LayoutOrder = count
				end
				-- partial matches among items already loaded, then Roblox's keyword results
				local browsed = searchCache[key .. "|"]
				if query ~= "" and browsed then
					for _, item in browsed.items do
						if string.find(string.lower(item.Name), query, 1, true) then add(item) end
					end
				end
				if result then for _, item in result.items do add(item) end end
				if not result then
					button(content, "Catalog unavailable. Retry", run, {LayoutOrder = 9999, TextWrapped = true})
				elseif count == 0 then
					text(content, "No results found")
				elseif not result.pages.IsFinished then
					button(content, "Load more", function(b)
						if b.Text ~= "Load more" then return end
						b.Text = "Loading..."
						local ok = pcall(function()
							result.pages:AdvanceToNextPageAsync()
							for _, item in result.pages:GetCurrentPage() do table.insert(result.items, item) end
						end)
						if ticket ~= listing or mine ~= view then return end
						if ok then run() else b.Text = "Load more" end
					end, {LayoutOrder = 9999})
				end
			end)
		end
		onSearch = run
		run()
	end
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		if onSearch then onSearch() end
	end)

	local function showCategory(category)
		showResults(category[2], function(params)
			params.AssetTypes = {Enum.AvatarAssetType[category[2]]}
		end, function(item)
			local id = item.Id
			local worn = not category[3] and draft[category[2]] == id
			for _, entry in draft:GetAccessories(true) do
				if entry.AssetId == id then worn = true end
			end
			return card(id, item.Name, info(item), worn, function(b)
				local selected = not b:GetAttribute("Selected")
				change(function(d)
					if not category[3] then
						if not selected then d[category[2]] = 0 return end
						d[category[2]] = id
						for _, other in content:GetChildren() do
							if other:IsA("TextButton") then other:SetAttribute("Selected", false) end
						end
					elseif not removeAccessory(d, id) then
						local list = d:GetAccessories(true)
						table.insert(list, {AssetId = id, AccessoryType = Enum.AccessoryType[category[3]], IsLayered = false})
						d:SetAccessories(list, true)
					end
				end, "Preview updated")
				b:SetAttribute("Selected", selected)
			end)
		end)
	end

	-- Catalog heads are sold as head bundles; the head itself is inside the bundle's outfit
	local headRequest = 0
	local function pickHead(id, done)
		headRequest += 1
		local request = headRequest
		toast("Loading head...")
		task.spawn(function()
			local ok, found = pcall(function()
				for _, item in AssetService:GetBundleDetailsAsync(id).Items do
					if item.Type == "UserOutfit" then return Players:GetHumanoidDescriptionFromOutfitId(item.Id) end
				end
				return nil
			end)
			if request ~= headRequest then return end
			if not ok or not found or found.Head == 0 then
				if not ok then warn(found) end
				toast("That head couldn't load")
				return
			end
			headPick = id
			change(function(d) d.Head, d.Face = found.Head, found.Face end, "Head changed")
			done()
		end)
	end

	local function showHeads()
		showResults("Heads", function(params)
			params.BundleTypes = {Enum.BundleType.DynamicHead}
		end, function(item)
			return card(item.Id, item.Name, info(item), headPick == item.Id, function(b)
				if b:GetAttribute("Selected") then
					headRequest += 1
					headPick = nil
					change(function(d) d.Head, d.Face = 0, 0 end, "Head removed")
					b:SetAttribute("Selected", false)
					return
				end
				pickHead(item.Id, function()
					if not b.Parent then return end
					for _, other in content:GetChildren() do
						if other:IsA("TextButton") then other:SetAttribute("Selected", false) end
					end
					b:SetAttribute("Selected", true)
				end)
			end, "BundleThumbnail")
		end)
	end

	local function showSkin()
		newView(false)
		local picked = draft.HeadColor
		local function paint(d, color)
			for _, prop in SKIN_PROPS do d[prop] = color end
		end
		local swatches = make("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 70), LayoutOrder = 1}, content)
		make("UIGridLayout", {CellSize = UDim2.new(1 / 6, -6, 0, 30), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder}, swatches)
		for i, hex in SKINS do
			local color = Color3.fromHex(hex)
			button(swatches, "", function()
				picked = color
				local d = compose(characterRig())
				paint(d, color)
				trial = true
				showPreview(d)
				toast("Previewing, tap Apply to keep")
			end, {BackgroundColor3 = color, LayoutOrder = i})
		end
		button(content, "Apply skin color", function()
			skinPicked = true
			change(function(d) paint(d, picked) end, "Skin color applied")
		end, {LayoutOrder = 2})
		button(content, "Use my skin color", function()
			if not capture() then toast("Still loading...") return end
			skinPicked = true
			change(function(d)
				for _, prop in SKIN_PROPS do d[prop] = original.desc[prop] end
			end, "Skin copied")
		end, {LayoutOrder = 3})
	end

	local function blank()
		draft, headPick, skinPicked, trial = blankDescription(), nil, false, false
		headRequest += 1
		showPreview()
	end

	local function showReset()
		newView(false)
		button(content, "Blank Avatar", function()
			blank()
			toast("Preview set to blank avatar")
		end, {LayoutOrder = 1})
		button(content, "Restore my original avatar", function()
			toast(restoreAll() and "Original avatar restored" or "Still loading...")
		end, {LayoutOrder = 3})
	end

	local order = 0
	local function chip(label, onClick)
		order += 1
		return button(chips, label, onClick, {Size = UDim2.fromOffset(86, 34), TextSize = 13, LayoutOrder = order})
	end
	chip("Heads", showHeads)
	for _, category in CATEGORIES do
		chip(category[1], function() showCategory(category) end)
	end
	chip("Skin", showSkin)
	chip("Reset", showReset)

	-- Standalone client controls. These affect only this client; they do not grant server admin rights.
	local RunService = game:GetService("RunService")
	local flying, noclipping = false, false
	local noclipOriginal = {}
	local UserInputService = game:GetService("UserInputService")
	local flyConnection, clipConnection
	local bodyVelocity, bodyGyro
	local function stopFly()
		flying = false
		if flyConnection then flyConnection:Disconnect(); flyConnection = nil end
		if bodyVelocity then bodyVelocity:Destroy(); bodyVelocity = nil end
		if bodyGyro then bodyGyro:Destroy(); bodyGyro = nil end
	end
	local function startFly()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid then toast("Character is not ready") return end
		stopFly()
		flying = true
		bodyVelocity = Instance.new("BodyVelocity")
		bodyVelocity.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		bodyVelocity.Velocity = Vector3.zero
		bodyVelocity.Parent = root
		bodyGyro = Instance.new("BodyGyro")
		bodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
		bodyGyro.P = 1e4
		bodyGyro.Parent = root
		flyConnection = RunService.RenderStepped:Connect(function(dt)
			if not flying or not root.Parent then stopFly() return end
			local camera = workspace.CurrentCamera
			local direction = Vector3.zero
			-- Joystick input, re-aimed along the camera so tilting up or down climbs or dives
			local move = humanoid.MoveDirection
			if camera and move.Magnitude > 0 then
				local right = camera.CFrame.RightVector
				local flatRight = Vector3.new(right.X, 0, right.Z).Unit
				local flatForward = Vector3.yAxis:Cross(flatRight)
				direction += camera.CFrame.LookVector * move:Dot(flatForward) + right * move:Dot(flatRight)
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.yAxis end
			if direction.Magnitude > 1 then direction = direction.Unit end
			-- Ease toward the target speed; with no input the target is zero, so you hover
			bodyVelocity.Velocity = bodyVelocity.Velocity:Lerp(direction * 55, 1 - math.exp(-12 * dt))
			if camera then bodyGyro.CFrame = camera.CFrame end
		end)
	end
	local function setNoclip(enabled)
		noclipping = enabled
		if clipConnection then clipConnection:Disconnect(); clipConnection = nil end
		if enabled then
			clipConnection = RunService.Stepped:Connect(function()
				local character = player.Character
				if character then for _, part in character:GetDescendants() do if part:IsA("BasePart") then if noclipOriginal[part] == nil then noclipOriginal[part] = part.CanCollide end; part.CanCollide = false end end end
			end)
		else
			for part, originalCollision in noclipOriginal do if part and part.Parent then part.CanCollide = originalCollision end; noclipOriginal[part] = nil end
		end
	end
	button(moveList, "Toggle Fly", function() if flying then stopFly(); toast("Fly disabled") else startFly(); if flying then toast("Fly enabled") end end end, {LayoutOrder = 1})
	button(moveList, "Toggle Noclip", function() setNoclip(not noclipping); toast(noclipping and "Noclip enabled" or "Noclip disabled") end, {LayoutOrder = 2})
	button(moveList, "Stop Movement", function() stopFly(); setNoclip(false); toast("Movement controls stopped") end, {LayoutOrder = 6})

	-- Adjustable WalkSpeed and JumpPower
	do
		local function statCard(order, label, property, default, limit, step)
			local value, enabled = default, false
			local humanoid, original, originalUseJumpPower, watcher

			local card = make("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 86), LayoutOrder = order}, moveList)
			local toggle = button(card, label, function() end, {Size = UDim2.new(1, 0, 0, 40)})
			local pill = text(toggle, "OFF", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(42, 22), BackgroundTransparency = 0, BackgroundColor3 = INPUT, TextColor3 = TEXT, TextSize = 12})
			round(pill, 11)
			local box = make("TextBox", {Position = UDim2.new(0.18, 3, 0, 48), Size = UDim2.new(0.34, -6, 0, 36), BackgroundColor3 = INPUT, TextColor3 = TEXT, PlaceholderColor3 = MUTED, Font = Enum.Font.GothamMedium, TextSize = 14, Text = tostring(default), ClearTextOnFocus = false, BorderSizePixel = 0}, card)
			round(box, 8)
			outline(box)

			local function release()
				if watcher then watcher:Disconnect(); watcher = nil end
				if humanoid and humanoid.Parent then
					humanoid[property] = original
					if property == "JumpPower" then humanoid.UseJumpPower = originalUseJumpPower end
				end
				humanoid = nil
			end
			local function hold()
				release()
				humanoid = humanoidOf()
				if not humanoid then return end
				original = humanoid[property]
				if property == "JumpPower" then
					originalUseJumpPower = humanoid.UseJumpPower
					humanoid.UseJumpPower = true
				end
				humanoid[property] = value
				-- If the game changes it, remember that as the normal value and keep yours
				local held = humanoid
				watcher = held:GetPropertyChangedSignal(property):Connect(function()
					if math.abs(held[property] - value) > 0.01 then
						original = held[property]
						held[property] = value
					end
				end)
			end
			local function show()
				box.Text = tostring(value)
				pill.Text = enabled and "ON" or "OFF"
				pill.BackgroundColor3 = enabled and SELECTED or INPUT
			end
			local function setValue(number)
				if number and number == number then value = math.clamp(math.floor(number + 0.5), 0, limit) end
				if enabled then hold() end
				show()
				toast(label .. " set to " .. value .. (enabled and "" or " (OFF)"))
			end

			toggle.Activated:Connect(function()
				enabled = not enabled
				if enabled then hold() else release() end
				show()
				toast(label .. (enabled and " enabled" or " disabled"))
			end)
			box.FocusLost:Connect(function() setValue(tonumber(box.Text)) end)
			local function small(name, x, width, onClick)
				button(card, name, onClick, {Position = UDim2.new(x, 0, 0, 48), Size = UDim2.new(width, -3, 0, 36)})
			end
			small("−", 0, 0.18, function() setValue(value - step) end)
			small("+", 0.52, 0.18, function() setValue(value + step) end)
			small("Reset", 0.72, 0.28, function()
				enabled, value = false, default
				release()
				show()
				toast(label .. " reset")
			end)

			player.CharacterAdded:Connect(function(character)
				character:WaitForChild("Humanoid")
				if enabled and player.Character == character then hold() end
			end)
		end
		statCard(3, "WalkSpeed", "WalkSpeed", 16, 200, 4)
		statCard(4, "JumpPower", "JumpPower", 50, 300, 10)
	end

	local espEnabled = {Statue = false, Bag = false}
	local espObjects = {Statue = {}, Bag = {}}
	local ESP_SCRIPTS = {Statue = "StatueScript", Bag = "BagScript"}
	local ESP_COLORS = {Statue = Color3.fromRGB(255, 220, 0), Bag = Color3.fromRGB(0, 220, 255)}
	local espSources = {Statue = {}, Bag = {}} -- identifier script -> what it is currently marking

	local function findESPTarget(source)
		local holder = source.Parent
		while holder and holder ~= workspace do
			if holder:IsA("Model") or (holder:IsA("BasePart") and not holder:IsA("Terrain")) then return holder end
			holder = holder.Parent
		end
		return nil
	end

	local ESP_LABELS = {Statue = "STATUE", Bag = "BAG"}

	-- Name tag that floats above the target; returns the tag and a connection to clean up
	local function makeESPLabel(kind, target)
		local tag = Instance.new("BillboardGui")
		tag.Name = "OwensTRD" .. kind .. "Label"
		tag.Size = UDim2.fromOffset(100, 24) -- pixel size, so it stays readable far away
		tag.AlwaysOnTop = true
		tag.MaxDistance = 1000
		tag.LightInfluence = 0
		text(tag, ESP_LABELS[kind], {Size = UDim2.fromScale(1, 1), TextSize = 18, TextColor3 = ESP_COLORS[kind], TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0})

		local function place()
			local part
			if target:IsA("BasePart") then
				part = target
			else
				part = target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
			end
			tag.Adornee = part
			tag.Enabled = part ~= nil
			if not part then return end
			local cf, size
			if target:IsA("BasePart") then
				cf, size = target.CFrame, target.Size
			else
				cf, size = target:GetBoundingBox()
			end
			local halfHeight = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
			tag.StudsOffsetWorldSpace = Vector3.new(cf.X, cf.Y + halfHeight + 1.5, cf.Z) - part.Position
		end

		place()
		tag.Parent = target
		-- Parts can stream in or be swapped out after the object appears
		local added = target.DescendantAdded:Connect(function(child)
			if child:IsA("BasePart") then task.defer(place) end
		end)
		local removed = target.DescendantRemoving:Connect(function(child)
			if child == tag.Adornee then task.defer(place) end
		end)
		return tag, {added, removed}
	end

	local function untrackESP(kind, source)
		local record = espSources[kind][source]
		if not record then return end
		espSources[kind][source] = nil
		record.connection:Disconnect()
		local mark = record.target and espObjects[kind][record.target]
		if mark then
			mark.count -= 1
			if mark.count <= 0 then
				mark.highlight:Destroy()
				mark.label:Destroy()
				for _, connection in mark.connections do connection:Disconnect() end
				espObjects[kind][record.target] = nil
			end
		end
	end

	local function trackESP(kind, source)
		if not espEnabled[kind] or espSources[kind][source] or not source:IsDescendantOf(workspace) then return end
		local target = findESPTarget(source)
		local record = {target = target}
		-- Fires when the script or anything above it is moved, removed or destroyed
		record.connection = source.AncestryChanged:Connect(function()
			untrackESP(kind, source)
			trackESP(kind, source)
		end)
		espSources[kind][source] = record
		if not target then return end
		local mark = espObjects[kind][target]
		if not mark then
			local h = Instance.new("Highlight")
			h.Name = "OwensTRD" .. kind .. "ESP"
			h.Adornee = target
			h.FillColor = ESP_COLORS[kind]
			h.OutlineColor = ESP_COLORS[kind]
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Parent = target
			mark = {highlight = h, count = 0}
			mark.label, mark.connections = makeESPLabel(kind, target)
			espObjects[kind][target] = mark
		end
		mark.count += 1
	end

	local function clearLocalESP(kind)
		for source in espSources[kind] do untrackESP(kind, source) end
	end
	local function refreshLocalESP(kind)
		for _, object in workspace:GetDescendants() do
			if object:IsA("LuaSourceContainer") and object.Name == ESP_SCRIPTS[kind] then trackESP(kind, object) end
		end
	end
	local espIndicators = {}
	local function updateESPIndicator(kind)
		local pill = espIndicators[kind]
		pill.Text = espEnabled[kind] and "ON" or "OFF"
		pill.BackgroundColor3 = espEnabled[kind] and SELECTED or INPUT
	end
	local function toggleLocalESP(kind)
		espEnabled[kind] = not espEnabled[kind]
		if espEnabled[kind] then refreshLocalESP(kind); toast(kind .. " ESP enabled") else clearLocalESP(kind); toast(kind .. " ESP disabled") end
		updateESPIndicator(kind)
	end
	workspace.DescendantAdded:Connect(function(object)
		if not object:IsA("LuaSourceContainer") then return end
		for kind, name in ESP_SCRIPTS do
			if espEnabled[kind] and object.Name == name then task.defer(trackESP, kind, object) end
		end
	end)
	for i, kind in {"Statue", "Bag"} do
		local b = button(toolsList, kind .. " ESP", function() toggleLocalESP(kind) end, {LayoutOrder = 2 * i - 1})
		local pill = text(b, "", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(42, 22), BackgroundTransparency = 0, TextColor3 = TEXT, TextSize = 12})
		round(pill, 11)
		espIndicators[kind] = pill
		updateESPIndicator(kind)
	end
	-- Set this to the exact name of the objective part if Workspace.Challenge has several touch parts
	local OBJECTIVE_PATH = {"Assets", "Challenge", "Challenge", "Build"} -- under Workspace
	local OBJECTIVE_NAME = ""
	local OBJECTIVE_HINTS = {"finish", "win", "goal", "trophy", "objective"}

	local function findObjective()
		-- Looked up fresh on every click, so new or replaced objectives are picked up
		local folder = workspace
		for _, step in OBJECTIVE_PATH do
			local parent = folder
			folder = parent:FindFirstChild(step)
			if not folder then return nil, step .. " not found in " .. parent.Name end
		end
		local parts, seen = {}, {}
		for _, object in folder:GetDescendants() do
			local part = object.Parent
			if object:IsA("TouchTransmitter") and part:IsA("BasePart") and not seen[part] then
				seen[part] = true
				table.insert(parts, part)
			end
		end
		if OBJECTIVE_NAME ~= "" then
			for _, part in parts do
				if part.Name == OBJECTIVE_NAME then return part end
			end
			return nil, "Objective \"" .. OBJECTIVE_NAME .. "\" not found"
		end
		if #parts == 0 then return nil, "No touch objective found in Build" end
		if #parts == 1 then return parts[1] end
		-- Several touch parts (some may be hazards): only pick one if exactly one is clearly named
		local matches = {}
		for _, part in parts do
			local name = string.lower(part.Name)
			for _, hint in OBJECTIVE_HINTS do
				if string.find(name, hint, 1, true) then table.insert(matches, part) break end
			end
		end
		if #matches == 1 then return matches[1] end
		for _, part in parts do print("[OwensTRD] Possible objective:", part:GetFullName()) end
		return nil, #parts .. " touch parts found, check F9 console"
	end

	local function teleportAbove(cf, size, message)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 then toast("Character is not ready") return end
		if humanoid.SeatPart then toast("Stand up first, then try again") return end

		-- Fly would hold you above the part, and Noclip would drop you through the floor
		stopFly()
		if noclipping then setNoclip(false) end

		local halfHeight = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
		local legs = humanoid.RigType == Enum.HumanoidRigType.R6 and 2 or humanoid.HipHeight
		local standHeight = root.Size.Y / 2 + legs
		local position = Vector3.new(cf.X, cf.Y + halfHeight + standHeight + 1.5, cf.Z)
		local _, yaw = root.CFrame:ToOrientation()

		local function settle()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		settle()
		root.CFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
		settle()
		task.spawn(function()
			RunService.Heartbeat:Wait()
			if root.Parent then settle() end
		end)
		toast(message)
	end

	local function goToObjective()
		local target, problem = findObjective()
		if not target then toast(problem) return end
		teleportAbove(target.CFrame, target.Size, "Moved to challenge objective")
	end

	button(toolsList, "Auto Win: Go to Challenge", goToObjective, {LayoutOrder = 5})
	do
		-- Nearest object carrying the identifier script
		local function goToMarked(kind)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root then toast("Character is not ready") return end
			local best, bestPart, bestDistance
			for _, object in workspace:GetDescendants() do
				if not object:IsA("LuaSourceContainer") or object.Name ~= ESP_SCRIPTS[kind] then continue end
				local target = findESPTarget(object)
				if not target then continue end
				local touch = target:FindFirstChildWhichIsA("TouchTransmitter", true)
				local part = touch and touch.Parent
				if not (part and part:IsA("BasePart")) then
					part = target:IsA("BasePart") and target or target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
				end
				if not part then continue end
				local distance = (part.Position - root.Position).Magnitude
				if not best or distance < bestDistance then
					best, bestPart, bestDistance = target, touch and part or nil, distance
				end
			end
			if not best then toast("No " .. kind .. " found") return end
			-- Land on the touch part if there is one, otherwise above the whole object
			local cf, size
			if bestPart then
				cf, size = bestPart.CFrame, bestPart.Size
			elseif best:IsA("Model") then
				cf, size = best:GetBoundingBox()
			else
				cf, size = best.CFrame, best.Size
			end
			teleportAbove(cf, size, "Moved to " .. kind)
		end
		button(toolsList, "Go to Statue", function() goToMarked("Statue") end, {LayoutOrder = 2})
		button(toolsList, "Go to Bag", function() goToMarked("Bag") end, {LayoutOrder = 4})
	end
	button(toolsList, "Clear ESP", function() clearLocalESP("Statue"); clearLocalESP("Bag"); espEnabled.Statue = false; espEnabled.Bag = false; updateESPIndicator("Statue"); updateESPIndicator("Bag"); toast("ESP cleared") end, {LayoutOrder = 6})

	local realLabelText -- set by the name editor so Vote Logs can ignore your local rename

	-- Client-side overhead name editor: only changes what you see
	local namePage = make("Frame", {Name = "NamePage", Position = holder.Position, Size = holder.Size, BackgroundColor3 = BG, BorderSizePixel = 0, Visible = false, ZIndex = 4}, window)
	round(namePage, 12)
	do
		local NAME_MODEL = "" -- set this if your model in Workspace.Assets isn't named after the player
		local customName, customColor
		local records = setmetatable({}, {__mode = "k"}) -- what each label looked like normally
		local cachedLabel

		local function labelIn(model)
			local head = model and model:FindFirstChild("Head")
			local nameGui = head and head:FindFirstChild("NameGUI")
			local label = nameGui and nameGui:FindFirstChild("name", true)
			return label and label:IsA("TextLabel") and label or nil
		end
		local function findLabel()
			local label = labelIn(player.Character)
			if label then return label end
			if cachedLabel and cachedLabel:IsDescendantOf(workspace) then return cachedLabel end
			local assets = workspace:FindFirstChild("Assets")
			if not assets then return nil end
			for _, object in assets:GetDescendants() do
				if object:IsA("Model") and (object.Name == NAME_MODEL or object.Name == player.Name or object.Name == player.DisplayName) then
					cachedLabel = labelIn(object)
					if cachedLabel then return cachedLabel end
				end
			end
			return nil
		end

		realLabelText = function(label)
			local record = records[label]
			if record and label.Text == record.lastText then return record.text end
			return label.Text
		end

		local function applyName()
			local label = findLabel()
			if not label then return false end
			local record = records[label]
			if not record then
				record = {text = label.Text, lastText = label.Text, color = label.TextColor3, lastColor = label.TextColor3}
				records[label] = record
			end
			-- A value we didn't write came from the game, so it becomes the new original
			if label.Text ~= record.lastText then record.text = label.Text end
			if label.TextColor3 ~= record.lastColor then record.color = label.TextColor3 end
			label.Text = customName or record.text
			label.TextColor3 = customColor or record.color
			record.lastText, record.lastColor = label.Text, label.TextColor3
			return true
		end
		local function report(message)
			toast(applyName() and message or "Name label not found yet")
		end

		-- Reapply after respawns or if the game rebuilds the name tag
		task.spawn(function()
			while gui.Parent do
				if customName or customColor then applyName() end
				task.wait(0.5)
			end
		end)

		local list = scroller(namePage, {Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -16)})
		make("UIPadding", {PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2)}, list)
		local box = make("TextBox", {Size = UDim2.new(1, -128, 0, 36), BackgroundColor3 = INPUT, TextColor3 = TEXT, PlaceholderColor3 = MUTED, Font = Enum.Font.GothamMedium, TextSize = 14, Text = "", PlaceholderText = "New name", ClearTextOnFocus = false, BorderSizePixel = 0}, list)
		round(box, 8)
		outline(box)
		local function row(value, y, onClick, props)
			local b = button(list, value, onClick, {Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, -128, 0, 36), TextSize = 13})
			for key, v in props or {} do b[key] = v end
		end
		local function setName()
			local typed = string.sub((string.gsub(box.Text, "^%s*(.-)%s*$", "%1")), 1, 40)
			if typed == "" then toast("Type a name first") return end
			customName = typed
			report("Name changed")
		end
		row("Set name", 46, setName)
		box.FocusLost:Connect(function(enterPressed) if enterPressed then setName() end end)
		row("Reset name", 92, function() customName = nil; box.Text = ""; report("Name reset") end)
		row("Reset color", 138, function() customColor = nil; report("Color reset") end)

		-- Color wheel: angle picks the hue, distance from the centre picks the strength
		local SIZE, CELL = 100, 5
		local wheel = make("TextButton", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 0), Size = UDim2.fromOffset(SIZE, SIZE), BackgroundTransparency = 1, Text = "", AutoButtonColor = false}, list)
		local radius = SIZE / 2
		for x = 0, SIZE - CELL, CELL do
			for y = 0, SIZE - CELL, CELL do
				local dx, dy = x + CELL / 2 - radius, y + CELL / 2 - radius
				local distance = math.sqrt(dx * dx + dy * dy)
				if distance <= radius then
					local hue = (math.atan2(dy, dx) / (2 * math.pi)) % 1
					make("Frame", {Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(CELL, CELL), BorderSizePixel = 0, BackgroundColor3 = Color3.fromHSV(hue, distance / radius, 1)}, wheel)
				end
			end
		end
		local marker = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2}, wheel)
		round(marker, 5)
		make("UIStroke", {Color = INPUT, Thickness = 2}, marker)

		local shade = make("TextButton", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 108), Size = UDim2.fromOffset(SIZE, 18), BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false, BorderSizePixel = 0}, list)
		round(shade, 6)
		make("UIGradient", {Color = ColorSequence.new(Color3.new(0, 0, 0), WHITE)}, shade)
		local shadeMarker = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(6, 22), BackgroundColor3 = SELECTED, BorderSizePixel = 0}, shade)
		round(shadeMarker, 3)
		outline(shadeMarker)

		local InputService = game:GetService("UserInputService")
		local hue, saturation, brightness = 0, 0, 1
		local active, activeInput
		local function pick(position)
			if active == wheel then
				local offset = Vector2.new(position.X, position.Y) - wheel.AbsolutePosition - wheel.AbsoluteSize / 2
				local half = wheel.AbsoluteSize.X / 2
				if offset.Magnitude > half then offset = offset.Unit * half end
				hue = (math.atan2(offset.Y, offset.X) / (2 * math.pi)) % 1
				saturation = offset.Magnitude / half
				marker.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
			else
				brightness = math.clamp((position.X - shade.AbsolutePosition.X) / shade.AbsoluteSize.X, 0, 1)
				shadeMarker.Position = UDim2.fromScale(brightness, 0.5)
			end
			customColor = Color3.fromHSV(hue, saturation, brightness)
			applyName()
		end
		for _, control in {wheel, shade} do
			control.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					active, activeInput = control, input
					list.ScrollingEnabled = false -- keep the page still while picking
					pick(input.Position)
				end
			end)
		end
		InputService.InputChanged:Connect(function(input)
			if active and (input == activeInput or (activeInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
				pick(input.Position)
			end
		end)
		InputService.InputEnded:Connect(function(input)
			if active and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
				active = nil
				list.ScrollingEnabled = true
				report("Name color changed")
			end
		end)
	end

	-- Vote Logs: reads only what is replicated under workspace.Rounds[round].Vote.Votes
	local votesPage = make("Frame", {Name = "VotesPage", Position = holder.Position, Size = holder.Size, BackgroundColor3 = BG, BorderSizePixel = 0, Visible = false, ZIndex = 4}, window)
	round(votesPage, 12)
	do
		local VOTER_KEYS = {"voter", "votername", "votedby", "from"}
		local TARGET_KEYS = {"target", "votedfor", "votee", "votefor", "choice", "vote"}
		local TIME_KEYS = {"timestamp", "time", "votedat"}
		local GENERIC = {value = true, vote = true, votes = true, stringvalue = true, objectvalue = true, intvalue = true, numbervalue = true, boolvalue = true, folder = true, configuration = true}

		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local ROOTS = {workspace, ReplicatedStorage, Players}
		local result = {} -- votes currently listed
		local heldCount = 0
		local byPlayer, known = {}, {} -- username/id -> character name; lowercase -> spelling
		local sources = {} -- voting folders found by the last search
		-- which way an unlabelled vote points, set by you: nil (unconfirmed), "received" or "cast"
		-- If a folder only holds names, the direction is worked out below. To force it, set "received" or "cast".
		local direction, matched = {Players = nil, Rounds = nil}, {}
		local history = {} -- every confirmed vote seen, kept after its folder disappears
		local rescan = true -- search the whole game again on the next refresh
		local connections, pending = {}, false

		text(votesPage, "VOTE LOGS", {Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 24), Font = Enum.Font.GothamBlack, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left})
		local results = scroller(votesPage, {Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -22, 1, -48)})
		make("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, results)

		-- looked up fresh every time, because the game can delete and recreate these
		local function findStore()
			local chart = workspace:FindFirstChild("Chart")
			local chartGui = chart and chart:FindFirstChild("ChartGui")
			return chartGui and chartGui:FindFirstChild("Store")
		end

		---------------- character names
		local function labelName(model)
			local head = model and model:FindFirstChild("Head")
			local nameGui = head and head:FindFirstChild("NameGUI")
			local label = nameGui and nameGui:FindFirstChild("name", true)
			if not (label and label:IsA("TextLabel")) then return nil end
			local value = realLabelText and realLabelText(label) or label.Text
			return value ~= "" and value or nil
		end

		local function indexCharacters()
			byPlayer, known = {}, {}
			local assetModels = {}
			local function learn(name)
				if name then known[string.lower(name)] = name end
			end
			local assets = workspace:FindFirstChild("Assets")
			if assets then
				for _, object in assets:GetDescendants() do
					if object:IsA("Model") then
						local name = labelName(object)
						if name then assetModels[object.Name] = name; learn(name) end
					end
				end
			end
			for _, other in Players:GetPlayers() do
				local name = labelName(other.Character) or assetModels[other.Name] or assetModels[other.DisplayName]
				learn(name)
				for _, key in {other.Name, other.DisplayName, tostring(other.UserId)} do
					byPlayer[string.lower(key)] = name or false -- false = a player with no readable character name
				end
			end
			local store = findStore()
			local roster = store and store:FindFirstChild("Players")
			for _, entry in roster and roster:GetChildren() or {} do
				local character = entry:FindFirstChild("CharacterName")
				local name = entry:GetAttribute("CharacterName") or (character and character:IsA("StringValue") and character.Value)
				if type(name) == "string" and name ~= "" then
					learn(name)
					byPlayer[string.lower(entry.Name)] = name
				elseif byPlayer[string.lower(entry.Name)] == nil and not tonumber(entry.Name) then
					learn(entry.Name)
				end
			end
		end

		-- returns character name (or nil), and whether it matched a live character
		local function resolve(ref)
			if typeof(ref) == "Instance" then
				if ref:IsA("ValueBase") then return resolve(ref.Value) end
				if ref:IsA("Player") then return resolve(ref.Name) end
				local model = ref:IsA("Model") and ref or ref:FindFirstAncestorOfClass("Model")
				local name = labelName(model)
				if name then return name, true end
				if model and Players:GetPlayerFromCharacter(model) then return nil end
				return resolve(ref.Name)
			end
			if type(ref) ~= "string" and type(ref) ~= "number" then return nil end
			local value = string.match(tostring(ref), "^%s*(.-)%s*$")
			local key = string.lower(value)
			if byPlayer[key] ~= nil then return byPlayer[key] or nil, byPlayer[key] ~= false end
			if known[key] then return known[key], true end
			if value == "" or tonumber(value) or GENERIC[key] then return nil end
			return value, false
		end

		---------------- finding voting folders
		local function isVoteName(name)
			local lower = string.lower(name)
			if string.find(lower, "devote", 1, true) then return false end
			return string.find(lower, "vote", 1, true) ~= nil or string.find(lower, "voting", 1, true) ~= nil or string.find(lower, "ballot", 1, true) ~= nil
		end
		-- only data containers: this skips GUIs, scripts, remotes, sounds and parts with similar names
		local function isData(object)
			return object:IsA("Folder") or object:IsA("Configuration") or object:IsA("Model") or object:IsA("ValueBase")
		end
		local function insideSource(object)
			for _, source in sources do
				if object == source or object:IsDescendantOf(source) then return true end
			end
			return false
		end
		local function discover()
			sources = {}
			for _, root in ROOTS do
				-- parents come before their children, so nested matches are skipped
				for _, object in root:GetDescendants() do
					if isVoteName(object.Name) and isData(object) and not insideSource(object) then table.insert(sources, object) end
				end
			end
		end

		-- full search only when needed; otherwise drop removed folders and check the known names
		local function updateSources()
			if rescan then
				rescan = false
				discover()
			else
				for i = #sources, 1, -1 do
					if not sources[i]:IsDescendantOf(game) then table.remove(sources, i) end
				end
			end
			local store = findStore()
			local rounds = store and store:FindFirstChild("Rounds")
			for _, name in {"#Vote", "#TieVote"} do
				local found = rounds and rounds:FindFirstChild(name)
				if found and not insideSource(found) then table.insert(sources, found) end
			end
		end

		---------------- reading records
		local function fieldsOf(object)
			local fields = {}
			for key, value in object:GetAttributes() do fields[string.lower(key)] = value end
			for _, child in object:GetChildren() do
				if child:IsA("ValueBase") then fields[string.lower(child.Name)] = child.Value end
			end
			return fields
		end
		local function first(fields, keys)
			for _, key in keys do
				if fields[key] ~= nil then return fields[key] end
			end
			return nil
		end

		local function roundOf(object, fields)
			local node = object
			while node and node ~= game do
				local parent = node.Parent
				if (parent and string.lower(parent.Name) == "rounds") or string.match(node.Name, "^#%d+$") or string.match(string.lower(node.Name), "^round[ _#]*%d+$") then
					return node.Name
				end
				node = parent
			end
			local value = fields.round
			return value ~= nil and tostring(value) or nil
		end

		local function addRecord(data, voter, target, fields, source)
			local when = tonumber(first(fields, TIME_KEYS))
			table.insert(data.records, {voter = voter, target = target, round = roundOf(source, fields), when = when, path = source:GetFullName(), index = #data.records + 1})
		end

		local function unread(data)
			data.unresolved += 1
		end

		-- the player's folder under Store.Players that holds this object, if any
		local function playerFolderOf(object)
			local store = findStore()
			local roster = store and store:FindFirstChild("Players")
			while roster and object and object.Parent do
				if object.Parent == roster then return object end
				object = object.Parent
			end
			return nil
		end

		-- two names with nothing saying who voted: list only once you've confirmed the direction
		local function addPair(data, ownerRef, otherRef, fields, source)
			local folder = playerFolderOf(source)
			local area = folder and "Players" or "Rounds"
			local owner, ownerLive = resolve(folder and folder.Name or ownerRef)
			local other, otherLive = resolve(otherRef)
			if not (ownerLive and otherLive) then unread(data) return end
			local when = tonumber(first(fields, TIME_KEYS))
			table.insert(data.records, {owner = owner, other = other, area = area, round = roundOf(source, fields), when = when, path = source:GetFullName()})
		end

		local readContainer

		local function readEntry(data, entry)
			local fields = fieldsOf(entry)
			local value
			if entry:IsA("ValueBase") then value = entry.Value end
			local nameRef = not GENERIC[string.lower(entry.Name)] and entry.Name or nil
			local _, nameLive = resolve(nameRef)
			local voterRef, targetRef = first(fields, VOTER_KEYS), first(fields, TARGET_KEYS)
			local isRef = type(value) == "string" or typeof(value) == "Instance" or (type(value) == "number" and byPlayer[tostring(value)] ~= nil)
			local inPlayers = playerFolderOf(entry) ~= nil

			if voterRef ~= nil and targetRef == nil and isRef then targetRef = value end
			if voterRef ~= nil and targetRef ~= nil then
				-- the game names both sides, so nothing is guessed
				local voter, target = resolve(voterRef), resolve(targetRef)
				if voter and target then addRecord(data, voter, target, fields, entry) else unread(data) end
			elseif targetRef ~= nil or voterRef ~= nil then
				addPair(data, nameRef, targetRef or voterRef, fields, entry)
			elseif isRef then
				local _, valueLive = resolve(value)
				-- in a player's folder the value is usually the other person; otherwise try the name
				addPair(data, nameRef, (inPlayers and not valueLive) and nameRef or value, fields, entry)
			elseif inPlayers and nameLive and value ~= false and type(value) ~= "number" then
				addPair(data, nil, nameRef, fields, entry)
			elseif value == nil and nameLive and #entry:GetChildren() > 0 then
				-- a folder named after a character, holding one entry per other character
				for _, child in entry:GetChildren() do
					local childValue
					if child:IsA("ValueBase") then childValue = child.Value end
					local other = (type(childValue) == "string" or typeof(childValue) == "Instance") and childValue or child.Name
					addPair(data, nameRef, other, fieldsOf(child), child)
				end
			elseif value == nil and #entry:GetChildren() > 0 then
				readContainer(data, entry) -- a grouping folder such as a day or round
			else
				-- a number is only a total: it doesn't say who voted
				if type(value) == "number" and (nameLive or inPlayers) then data.totals += 1 end
				unread(data)
			end
		end

		function readContainer(data, container)
			-- votes stored as attributes on the folder itself
			for key, value in container:GetAttributes() do
				local _, keyLive = resolve(key)
				local _, valueLive = resolve(value)
				if keyLive and valueLive then addPair(data, key, value, {}, container) end
			end
			for _, child in container:GetChildren() do
				if not isData(child) then continue end
				if isVoteName(child.Name) and not child:IsA("ValueBase") then
					readContainer(data, child)
				else
					readEntry(data, child)
				end
			end
		end

		-- entries in Store that name a voter and a target without sitting in a vote folder
		local function readStore(data)
			local store = findStore()
			for _, name in {"Players", "Rounds"} do
				local folder = store and store:FindFirstChild(name)
				for _, object in folder and folder:GetDescendants() or {} do
					if not isData(object) or insideSource(object) then continue end
					local fields = fieldsOf(object)
					if first(fields, VOTER_KEYS) ~= nil and first(fields, TARGET_KEYS) ~= nil then readEntry(data, object) end
				end
			end
		end

		-- the same vote found in two places is listed once
		local function dedupe(records)
			local seen, hasRound, unique = {}, {}, {}
			local function pairKey(r) return string.lower((r.voter or r.path) .. "\0" .. (r.target or r.path)) end
			for _, r in records do
				if r.round then hasRound[pairKey(r)] = true end
			end
			for _, r in records do
				if not r.round and hasRound[pairKey(r)] then continue end
				local key = pairKey(r) .. "\0" .. tostring(r.round) .. "\0" .. tostring(r.when)
				if not seen[key] then seen[key] = true; table.insert(unique, r) end
			end
			return unique
		end

		local function sameVote(a, b)
			if a.area ~= b.area then return false end
			local x, y = a.area and a.owner or a.voter, a.area and a.other or a.target
			local m, n = b.area and b.owner or b.voter, b.area and b.other or b.target
			return x == m and y == n and (not a.round or not b.round or a.round == b.round) and (not a.when or not b.when or a.when == b.when)
		end

		-- add newly seen votes on top, without repeating ones already held
		local function remember(records)
			local added = {}
			for _, r in records do
				local known_ = nil
				for _, list_ in {history, added} do
					for _, h in list_ do
						if sameVote(h, r) then known_ = h break end
					end
					if known_ then break end
				end
				if known_ then
					known_.round = known_.round or r.round
				else
					table.insert(added, r)
				end
			end
			table.sort(added, function(a, b)
				return (a.when or 0) > (b.when or 0)
			end)
			table.move(history, 1, #history, #added + 1)
			table.move(added, 1, #added, 1, history)
		end

		-- a reading is impossible if it has one person voting for two people in the same round
		local function possible(area, way)
			local choices = {}
			for _, h in history do
				if h.area ~= area then continue end
				local voter, target = h.owner, h.other
				if way == "received" then voter, target = h.other, h.owner end
				local key = (h.round or "") .. "\0" .. voter
				if choices[key] and choices[key] ~= target then return false end
				choices[key] = target
			end
			return true
		end

		-- work out which way name-only folders point; once found, it is kept
		local function crossCheck()
			local explicit = {}
			for _, h in history do
				if not h.area then explicit[h.voter .. "\0" .. h.target] = true end
			end
			for _, area in {"Players", "Rounds"} do
				if matched[area] then continue end
				local received, cast = 0, 0
				for _, h in history do
					if h.area ~= area then continue end
					if explicit[h.other .. "\0" .. h.owner] then received += 1 end
					if explicit[h.owner .. "\0" .. h.other] then cast += 1 end
				end
				if received > 0 and cast == 0 then matched[area] = "received"
				elseif cast > 0 and received == 0 then matched[area] = "cast"
				else
					local canReceive, canCast = possible(area, "received"), possible(area, "cast")
					if canReceive ~= canCast then matched[area] = canReceive and "received" or "cast" end
				end
			end
		end

		local function currentView()
			local view, held = {}, 0
			for _, h in history do
				if not h.area then
					table.insert(view, h)
					continue
				end
				local way = direction[h.area] or matched[h.area]
				if not way then
					held += 1
					continue
				end
				local received = way == "received"
				table.insert(view, {voter = received and h.other or h.owner, target = received and h.owner or h.other, round = h.round, when = h.when, path = h.path})
			end
			return dedupe(view), held
		end

		---------------- display
		local function draw()
			for _, child in results:GetChildren() do
				if child:IsA("GuiObject") then child:Destroy() end
			end
			for i, record in result do
				text(results, record.voter .. " voted " .. record.target .. ".", {Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left})
			end
		end

		---------------- refresh and monitoring
		local function unwatch()
			for _, connection in connections do connection:Disconnect() end
			table.clear(connections)
		end

		local refresh
		local function schedule()
			if pending then return end
			pending = true
			task.delay(0.15, function()
				pending = false
				if gui.Parent then refresh() end
			end)
		end

		local function watch()
			unwatch()
			local function on(signal, handler) table.insert(connections, signal:Connect(handler or schedule)) end
			local function relevant(object)
				local store = findStore()
				return (isVoteName(object.Name) and isData(object)) or insideSource(object) or object.Name == "Chart" or object.Name == "Store"
					or (store ~= nil and object:IsDescendantOf(store))
			end
			for _, root in ROOTS do
				on(root.DescendantAdded, function(object)
					if not relevant(object) then return end
					if isVoteName(object.Name) and not insideSource(object) then rescan = true end
					schedule()
				end)
				on(root.DescendantRemoving, function(object)
					if relevant(object) then schedule() end
				end)
			end
			local watched = table.clone(sources)
			local store = findStore()
			if store then table.insert(watched, store) end
			local hooked = {}
			for _, source in watched do
				local objects = source:GetDescendants()
				table.insert(objects, source)
				for _, object in objects do
					if hooked[object] then continue end
					hooked[object] = true
					on(object.AttributeChanged)
					if object:IsA("ValueBase") then on(object.Changed) end
				end
			end
		end

		function refresh()
			local data = {records = {}, unresolved = 0, totals = 0}
			local ok, err = pcall(function()
				indexCharacters()
				updateSources()
				for _, source in sources do
					if source:IsA("ValueBase") then readEntry(data, source) else readContainer(data, source) end
				end
				readStore(data)
			end)
			if not ok then warn("[OwensTRD] Vote Logs:", err) end
			-- whatever was read before any error is still kept
			remember(data.records)
			crossCheck()
			local view, held = currentView()
			if held ~= heldCount then
				heldCount = held
				if held > 0 then print("[OwensTRD] Vote Logs: " .. held .. " vote(s) hidden until their direction is clear") end
			end
			result = view
			draw()
			watch()
		end

		votesPage:GetPropertyChangedSignal("Visible"):Connect(function()
			if votesPage.Visible then rescan = true; refresh() end
		end)
		gui.Destroying:Connect(unwatch)
		refresh() -- start recording straight away
	end

	---------------- CHARACTER AND SKIN CHANGER (client only)
	-- Wrapped in a function so it doesn't add to the main script's local variable limit
	cast = (function()
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local BODY = {}
		for _, name in {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "UpperTorso", "LowerTorso",
			"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
			"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"} do
			BODY[name] = true
		end
		local OTHER_RIG = {Torso = "UpperTorso", UpperTorso = "Torso", LowerTorso = "Torso",
			["Left Arm"] = "LeftUpperArm", LeftUpperArm = "Left Arm", LeftLowerArm = "Left Arm", LeftHand = "Left Arm",
			["Right Arm"] = "RightUpperArm", RightUpperArm = "Right Arm", RightLowerArm = "Right Arm", RightHand = "Right Arm",
			["Left Leg"] = "LeftUpperLeg", LeftUpperLeg = "Left Leg", LeftLowerLeg = "Left Leg", LeftFoot = "Left Leg",
			["Right Leg"] = "RightUpperLeg", RightUpperLeg = "Right Leg", RightLowerLeg = "Right Leg", RightFoot = "Right Leg"}

		---------------- LOCAL SELECTION MEMORY (lasts for this session only)
		local chosenCharacter, chosenSkin -- names; chosenSkin nil = default appearance

		---------------- CLIENT CHARACTER CHANGER / CLIENT SKIN CHANGER
		local undo = {} -- steps that put your own appearance back

		local function revert()
			for i = #undo, 1, -1 do
				local ok, err = pcall(undo[i])
				if not ok then warn("[Characters] Restore step failed: " .. tostring(err)) end
			end
			table.clear(undo)
		end

		local function set(object, property, value)
			local before = object[property]
			object[property] = value
			table.insert(undo, function() object[property] = before end)
		end
		local function hide(object)
			local parent = object.Parent
			object.Parent = nil
			table.insert(undo, function()
				if not parent then return end
				object.Parent = parent
				local handle = object:IsA("Accessory") and object:FindFirstChild("Handle")
				if handle and not handle:FindFirstChildWhichIsA("JointInstance") then weld(object, parent) end
			end)
		end
		local function add(object, parent)
			object.Parent = parent
			table.insert(undo, function() object:Destroy() end)
		end

		local function isLook(object)
			return object:IsA("Accessory") or object:IsA("Shirt") or object:IsA("Pants")
				or object:IsA("ShirtGraphic") or object:IsA("BodyColors") or object:IsA("CharacterMesh")
		end
		local function partFor(character, name)
			local found = character:FindFirstChild(name) or OTHER_RIG[name] and character:FindFirstChild(OTHER_RIG[name])
			return found and found:IsA("BasePart") and found or nil
		end

		-- Which body part of the source model an extra (hair, necklace...) belongs to
		local function anchorOf(source, part)
			for _, joint in source:GetDescendants() do
				if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
					local other = joint.Part0 == part and joint.Part1 or joint.Part1 == part and joint.Part0
					if other and other.Parent == source and BODY[other.Name] then return other end
				end
			end
			local above = part.Parent
			while above and above ~= source do
				if above.Parent == source and BODY[above.Name] and above:IsA("BasePart") then return above end
				above = above.Parent
			end
			local best, distance = nil, math.huge
			for _, child in source:GetChildren() do
				if BODY[child.Name] and child:IsA("BasePart") then
					local d = (child.Position - part.Position).Magnitude
					if d < distance then best, distance = child, d end
				end
			end
			return best
		end

		local function loose(part)
			part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, false, true
		end

		-- Sorts the Clothes folder into the temporary clone. Items are told apart by class,
		-- not by name, so several objects called "2.0" are all handled.
		local function mergeClothes(source)
			local clothes = source:FindFirstChild("Clothes")
			if not clothes then return end
			local head = source:FindFirstChild("Head")
			local replaced = {} -- kinds where Clothes has already overridden the model's own
			local function replace(key, matches, parent)
				if replaced[key] then return end
				replaced[key] = true
				for _, old in parent:GetChildren() do
					if old ~= clothes and matches(old) then old:Destroy() end
				end
			end
			local function sort(container)
				for _, item in container:GetChildren() do
					if item:IsA("Shirt") or item:IsA("Pants") or item:IsA("ShirtGraphic") or item:IsA("BodyColors") then
						local class = item.ClassName
						replace(class, function(old) return old.ClassName == class end, source)
						item.Parent = source
					elseif item:IsA("Accessory") or item:IsA("CharacterMesh") then
						item.Parent = source
					elseif item:IsA("Decal") and head then
						replace("Face", function(old) return old:IsA("Decal") end, head)
						item.Parent = head
					elseif item:IsA("BasePart") then
						if BODY[item.Name] then
							replace(item.Name, function(old) return old.Name == item.Name end, source)
						end
						item.Parent = source
					elseif item:IsA("Folder") or item:IsA("Model") then
						if item:IsA("Model") and not (item:FindFirstChildWhichIsA("Accessory") or item:FindFirstChildWhichIsA("Clothing")) then
							item.Parent = source -- a hair or necklace built from parts
						else
							sort(item)
						end
					elseif not item:IsA("LuaSourceContainer") then
						warn("[Characters] Skipped " .. item.Name .. " (" .. item.ClassName .. ") in " .. source.Name .. ".Clothes")
					end
				end
			end
			sort(clothes)
			clothes:Destroy()
		end

		-- source is a temporary clone, so it is safe to take pieces from it
		local function dress(character, source)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local theirs = source:FindFirstChildOfClass("Humanoid")
			local sameRig = theirs == nil or theirs.RigType == humanoid.RigType
			if not sameRig then warn("[Characters] " .. source.Name .. " uses a different rig type, so body shapes are skipped") end

			for _, object in source:GetDescendants() do
				if object:IsA("LuaSourceContainer") then object:Destroy() end
			end

			-- Work out where the extras go before anything is moved
			local extras = {}
			for _, object in source:GetDescendants() do
				if object:IsA("BasePart") and object.Name ~= "HumanoidRootPart" and not (object.Parent == source and BODY[object.Name]) then
					local accessory = object:FindFirstAncestorWhichIsA("Accessory")
					local anchor = anchorOf(source, object)
					if anchor then
						table.insert(extras, {part = object, accessory = accessory, anchor = anchor.Name, offset = anchor.CFrame:ToObjectSpace(object.CFrame)})
					end
				end
			end

			for _, child in character:GetChildren() do
				if isLook(child) and (sameRig or not child:IsA("CharacterMesh")) then hide(child) end
			end

			-- Body parts: your own parts and joints stay, only how they look changes
			for _, mine in character:GetChildren() do
				if not (mine:IsA("BasePart") and BODY[mine.Name]) then continue end
				local theirPart = partFor(source, mine.Name)
				if not theirPart then continue end
				set(mine, "Color", theirPart.Color)
				set(mine, "Material", theirPart.Material)
				set(mine, "Transparency", theirPart.Transparency)
				if not sameRig then continue end
				if mine:IsA("MeshPart") and theirPart:IsA("MeshPart") then
					local backup = mine:Clone()
					backup:ClearAllChildren()
					local size, texture = mine.Size, mine.TextureID
					local ok, err = pcall(function()
						mine:ApplyMesh(theirPart)
						mine.TextureID, mine.Size = theirPart.TextureID, size
					end)
					if ok then
						table.insert(undo, function()
							mine:ApplyMesh(backup)
							mine.TextureID, mine.Size = texture, size
							backup:Destroy()
						end)
					else
						warn("[Characters] Skipped the shape of " .. mine.Name .. ": " .. tostring(err))
					end
				end
				for _, object in mine:GetChildren() do
					if object:IsA("DataModelMesh") or object:IsA("SurfaceAppearance") then hide(object) end
				end
				for _, object in theirPart:GetChildren() do
					if object:IsA("DataModelMesh") or object:IsA("SurfaceAppearance") then add(object:Clone(), mine) end
				end
			end

			-- Face
			local head, theirHead = character:FindFirstChild("Head"), source:FindFirstChild("Head")
			if head and theirHead then
				for _, object in head:GetChildren() do
					if object:IsA("Decal") then hide(object) end
				end
				for _, object in theirHead:GetChildren() do
					if object:IsA("Decal") then add(object:Clone(), head) end
				end
			else
				warn("[Characters] " .. source.Name .. " has no Head or you don't, so the face was skipped")
			end

			for _, kind in {"Shirt", "Pants"} do
				if not source:FindFirstChildOfClass(kind) then warn("[Characters] " .. source.Name .. " has no " .. kind) end
			end
			for _, child in source:GetChildren() do
				if isLook(child) and not child:IsA("Accessory") and (sameRig or not child:IsA("CharacterMesh")) then add(child, character) end
			end

			-- Accessories that have a matching attachment use your script's weld()
			local welded = {}
			for _, child in source:GetChildren() do
				if not child:IsA("Accessory") then continue end
				local handle = child:FindFirstChild("Handle")
				local attachment = handle and handle:FindFirstChildOfClass("Attachment")
				if not attachment then continue end
				for _, found in character:GetDescendants() do
					if found:IsA("Attachment") and found.Name == attachment.Name and found.Parent.Parent == character then
						welded[child] = true
						loose(handle)
						add(child, character)
						weld(child, character)
						break
					end
				end
			end

			-- Everything else (hair, necklaces, loose parts) keeps its position from the source model
			local folder = Instance.new("Folder")
			folder.Name = "CastExtras"
			add(folder, character)
			local pieces = {}
			for _, extra in extras do
				if extra.accessory and welded[extra.accessory] then continue end
				if extra.offset.Position.Magnitude > 8 then warn("[Characters] Skipped " .. extra.part.Name .. ": too far from the body to place") continue end
				local target = partFor(character, extra.anchor)
				if not target then warn("[Characters] No place for " .. extra.part.Name) continue end
				table.insert(pieces, {part = extra.part:Clone(), target = target, offset = extra.offset})
			end
			for _, piece in pieces do
				local part = piece.part
				for _, object in part:GetDescendants() do
					if object:IsA("JointInstance") or object:IsA("WeldConstraint") or object:IsA("BasePart") then object:Destroy() end
				end
				loose(part)
				part.CFrame = piece.target.CFrame * piece.offset
				part.Parent = folder
				local joint = Instance.new("WeldConstraint")
				joint.Part0, joint.Part1 = piece.target, part
				joint.Parent = part
			end

			-- Hide clothing the game loads in late, so it doesn't stack on top
			local ours = {}
			for _, child in character:GetChildren() do ours[child] = true end
			local watcher = character.ChildAdded:Connect(function(child)
				if isLook(child) and not ours[child] then
					task.defer(function()
						if child.Parent == character then hide(child) end
					end)
				end
			end)
			table.insert(undo, function() watcher:Disconnect() end)
		end

		---------------- CHARACTER AND SKIN UI
		local castPage = make("Frame", {Name = "CharactersPage", Position = holder.Position, Size = holder.Size, BackgroundColor3 = BG, BorderSizePixel = 0, Visible = false, ZIndex = 4}, window)
		round(castPage, 12)
		local function section(title, y)
			text(castPage, title, {Position = UDim2.new(0, 12, y, 0), Size = UDim2.new(1, -24, 0, 18), Font = Enum.Font.GothamBlack, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left})
			local list = scroller(castPage, {Position = UDim2.new(0, 8, y, 20), Size = UDim2.new(1, -16, 0.5, -24)})
			make("UIGridLayout", {CellSize = UDim2.new(0.333, -8, 0, 34), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder}, list)
			make("UIPadding", {PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 7)}, list)
			return list
		end
		local characterList = section("CHARACTERS", 0)
		local skinList = section("SKINS", 0.5)

		local notice = text(castPage, "", {Position = UDim2.new(0, 14, 0, 22), Size = UDim2.new(1, -28, 0.5, -26), TextColor3 = MUTED, TextSize = 12, Visible = false})
		local characterButtons, skinButtons = {}, {} -- name -> button
		local function highlight()
			for name, b in characterButtons do b:SetAttribute("Selected", name == chosenCharacter) end
			for name, b in skinButtons do b:SetAttribute("Selected", chosenCharacter ~= nil and name == (chosenSkin or false)) end
		end
		local function clear(list, buttons)
			for _, child in list:GetChildren() do
				if child:IsA("GuiObject") then child:Destroy() end
			end
			table.clear(buttons)
		end
		local function entry(list, label, order, onClick)
			return button(list, label, onClick, {LayoutOrder = order, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd})
		end

		local function folder()
			local access = ReplicatedStorage:FindFirstChild("AccessProducts")
			return access and access:FindFirstChild("Characters")
		end
		local function isCharacter(object)
			return object:IsA("Model") or object:FindFirstChild("Clothes") ~= nil or object:FindFirstChild("Skins") ~= nil
		end
		local function findCharacter(name)
			for _, child in folder() and folder():GetChildren() or {} do
				if child.Name == name and isCharacter(child) then return child end
			end
			return nil
		end
		local function findSkin(model, name)
			local skins = model:FindFirstChild("Skins")
			local skin = skins and skins:FindFirstChild(name)
			local source = skin and skin:FindFirstChild("CharacterModel")
			return source and source:IsA("Model") and source or nil
		end

		local refreshSkins -- defined below

		local function show(characterName, skinName, quiet)
			local model = findCharacter(characterName)
			if not model then warn("[Characters] Missing character: " .. characterName) toast("That character is gone") return end
			local source = model
			if skinName then
				source = findSkin(model, skinName)
				if not source then warn("[Characters] Missing CharacterModel in skin " .. skinName) toast("Invalid or missing CharacterModel") return end
			end
			while busy do task.wait() end -- let an Avatar tab change finish first
			local humanoid, character = humanoidOf()
			if not humanoid or not capture() then toast("Character is not ready") return end
			if look then restoreAll() end -- take off the Avatar tab look first
			revert()
			local ok, err = pcall(function()
				local copy = source:Clone()
				assert(copy, "model can't be cloned (check Archivable)")
				copy.Name = characterName
				local skins = copy:FindFirstChild("Skins")
				if skins then skins:Destroy() end
				mergeClothes(copy)
				dress(character, copy)
				copy:Destroy()
			end)
			if not ok then
				revert()
				warn("[Characters] Couldn't apply " .. characterName .. ": " .. tostring(err))
				toast("Couldn't apply it, check Output")
				return
			end
			local changed = chosenCharacter ~= characterName
			chosenCharacter, chosenSkin = characterName, skinName
			if changed then refreshSkins() end
			highlight()
			if not quiet then
				toast(skinName and "Skin applied: " .. skinName or changed and "Character applied: " .. characterName or "Default appearance restored")
			end
		end

		---------------- AUTOMATIC CHARACTER/SKIN REFRESH
		local skinWatch, folderWatch = {}, {}
		local function disconnect(list)
			for _, connection in list do connection:Disconnect() end
			table.clear(list)
		end
		local queued = {}
		local function later(callback)
			if queued[callback] then return end
			queued[callback] = true
			task.defer(function()
				queued[callback] = nil
				callback()
			end)
		end

		function refreshSkins()
			disconnect(skinWatch)
			clear(skinList, skinButtons)
			local model = chosenCharacter and findCharacter(chosenCharacter)
			if not model then text(skinList, "Pick a character", {TextColor3 = MUTED, TextSize = 12}) return end
			local function watch(object)
				table.insert(skinWatch, object.ChildAdded:Connect(function() later(refreshSkins) end))
				table.insert(skinWatch, object.ChildRemoved:Connect(function() later(refreshSkins) end))
			end
			watch(model)
			skinButtons[false] = entry(skinList, "Default / No Skin", 0, function() show(model.Name, nil) end)
			local skins = model:FindFirstChild("Skins")
			local count = 0
			if skins then
				watch(skins)
				local children = skins:GetChildren()
				table.sort(children, function(a, b) return a.Name < b.Name end)
				for _, skin in children do
					if not skin:IsA("Folder") then continue end
					watch(skin)
					if findSkin(model, skin.Name) then
						count += 1
						skinButtons[skin.Name] = entry(skinList, skin.Name, count, function() show(model.Name, skin.Name) end)
					else
						warn("[Characters] Skipped skin " .. skin.Name .. " (" .. model.Name .. "): no CharacterModel")
					end
				end
			end
			if count == 0 then text(skinList, "No skins available", {TextColor3 = MUTED, TextSize = 12, LayoutOrder = 1}) end
			highlight()
		end

		local function refreshCharacters()
			disconnect(folderWatch)
			clear(characterList, characterButtons)
			-- Characters can be added or removed inside AccessProducts at any time
			local access = ReplicatedStorage:FindFirstChild("AccessProducts")
			if access then
				local function changed(child)
					if child.Name == "Characters" then later(refreshCharacters) end
				end
				table.insert(folderWatch, access.ChildAdded:Connect(changed))
				table.insert(folderWatch, access.ChildRemoved:Connect(changed))
			end
			local characters = folder()
			if characters then
				table.insert(folderWatch, characters.ChildAdded:Connect(function() later(refreshCharacters) end))
				table.insert(folderWatch, characters.ChildRemoved:Connect(function() later(refreshCharacters) end))
				local children = characters:GetChildren()
				table.sort(children, function(a, b) return a.Name < b.Name end)
				for i, model in children do
					if isCharacter(model) and not characterButtons[model.Name] then
						local name = model.Name
						characterButtons[name] = entry(characterList, name, i, function() show(name, nil) end)
					end
				end
			end
			local empty = next(characterButtons) == nil
			notice.Visible = empty
			if empty then
				if not access then
					notice.Text = "AccessProducts was not found in ReplicatedStorage"
				elseif not characters then
					notice.Text = "AccessProducts was found, but it has no Characters inside"
				else
					local children = characters:GetChildren()
					notice.Text = #children == 0 and "Characters is empty on your client"
						or "Characters has " .. #children .. " items, but none look like characters. First: " .. children[1].Name .. " (" .. children[1].ClassName .. ")"
				end
				warn("[Characters] " .. notice.Text)
			end
			highlight()
			refreshSkins()
		end
		ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name == "AccessProducts" then later(refreshCharacters) end
		end)
		ReplicatedStorage.ChildRemoved:Connect(function(child)
			if child.Name == "AccessProducts" then later(refreshCharacters) end
		end)
		refreshCharacters()

		return {
			page = castPage,
			-- the Avatar tab is taking over: put your own look back and forget the pick
			reset = function()
				revert()
				chosenCharacter, chosenSkin = nil, nil
				highlight()
				refreshSkins()
			end,
			---------------- RESPAWN HANDLING
			respawn = function(character)
				if not chosenCharacter or player.Character ~= character then return end
				table.clear(undo) -- the old body is gone, nothing to put back on it
				if not findCharacter(chosenCharacter) then
					warn("[Characters] Saved character no longer exists: " .. chosenCharacter)
					chosenCharacter, chosenSkin = nil, nil
					highlight()
					refreshSkins()
					return
				end
				if chosenSkin and not findSkin(findCharacter(chosenCharacter), chosenSkin) then
					warn("[Characters] Saved skin is gone, using the default: " .. chosenSkin)
					chosenSkin = nil
				end
				show(chosenCharacter, chosenSkin, true)
			end,
		}
	end)()

	local moveTab, toolsTab, nameTab, votesTab, avatarTab, castTab
	local function showMain(which)
		page.Visible = false
		movePage.Visible = which == "Move"
		toolsPage.Visible = which == "Tools"
		namePage.Visible = which == "Name"
		votesPage.Visible = which == "Votes"
		cast.page.Visible = which == "Cast"
		for name, tab in {Move = moveTab, Tools = toolsTab, Name = nameTab, Votes = votesTab, Cast = castTab} do
			tab:SetAttribute("Selected", which == name)
		end
		if avatarTab then avatarTab:SetAttribute("Selected", false) end
	end
	moveTab = button(tabBar, "Move", function() showMain("Move") end, {Size = UDim2.new(0.33, -6, 1, 0), Position = UDim2.new(0, 3, 0, 0)})
	moveTab:SetAttribute("Selected", true)
	toolsTab = button(tabBar, "Tools", function() showMain("Tools") end, {Size = UDim2.new(0.33, -6, 1, 0), Position = UDim2.new(0.33, 3, 0, 0)})
	nameTab = button(tabBar, "Name", function() showMain("Name") end)
	votesTab = button(tabBar, "Vote Logs", function() showMain("Votes") end)
	castTab = button(tabBar, "Characters", function() showMain("Cast") end)
	local serverTabs = {moveTab, toolsTab, nameTab, votesTab, castTab}
	local count = #serverTabs + 1

	local function openAvatar()
		if page.Visible then return end
		movePage.Visible, toolsPage.Visible, namePage.Visible, votesPage.Visible = false, false, false, false
		cast.page.Visible = false
		for _, tab in serverTabs do tab:SetAttribute("Selected", false) end
		avatarTab:SetAttribute("Selected", true)
		page.Position = holder.Position + UDim2.fromScale(0.25, 0)
		page.Visible = true
		tween(page, {Position = holder.Position}, 0.3)
		blank() -- every visit starts from an empty avatar
		showCategory(CATEGORIES[1])
	end
	avatarTab = button(tabBar, "Avatar", openAvatar, {Size = UDim2.new(1 / count, -6, 1, 0), Position = UDim2.new((count - 1) / count, 3, 0, 0)})

	for i, tab in serverTabs do
		tab.Size = UDim2.new(1 / count, -6, 1, 0)
		tab.Position = UDim2.new((i - 1) / count, 3, 0, 0)
	end
	for _, tab in {moveTab, toolsTab, nameTab, votesTab, castTab, avatarTab} do -- six tabs: shrink text to fit narrow screens
		tab.TextScaled = true
		make("UITextSizeConstraint", {MaxTextSize = 15, MinTextSize = 9}, tab)
	end
	-- Move page is the default standalone view.

	-- keep the custom look after respawning
	player.CharacterAdded:Connect(function(character)
		stopFly()
		if noclipping then setNoclip(false) end
		character:WaitForChild("Humanoid")
		task.wait(1.5) -- let the normal appearance arrive first
		if original and original.character ~= character then original = nil end
		if look then apply(look:Clone()) end
		cast.respawn(character)
	end)
	return
end
