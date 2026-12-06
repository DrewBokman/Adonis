--// shared flight logic, runs on the client or in BindToSimulation under server authority

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Flight = {}
Flight.__index = Flight

Flight.CONTEXT_NAME = "ADONIS_FLIGHT_INPUT"

local FLYING = "AdonisFlying"
local SPEED = "AdonisFlySpeed"
--// attributes roll back on misprediction, constraint props dont
local TARGET = "AdonisFlyTarget"
local TOGGLE_HELD = "AdonisFlyToggleHeld"

local DEADZONE = 0.2
--// speed is studs per 1/60s like the old loop
local FRAME = 1 / 60
local MAX_FRAMES = 6

export type Flight = typeof(setmetatable({} :: {
	Player: Player,
	Character: Model,
	Humanoid: Humanoid?,
	Root: BasePart,
	Position: AlignPosition,
	Gyro: AlignOrientation,
	Speed: NumberValue,
	Noclip: BoolValue,
	Context: InputContext,
	Move: InputAction,
	Look: InputAction,
	Vertical: InputAction,
	Toggle: InputAction,
	Predicted: boolean,
	AppliedFlying: boolean?,
	Connections: {RBXScriptConnection},
	Destroyed: boolean,
	OnDestroy: (() -> ())?,
}, Flight))

local function isFinite(n: number): boolean
	return n == n and n > -math.huge and n < math.huge
end

function Flight.IsServerAuthority(): boolean
	return Workspace.AuthorityMode == Enum.AuthorityMode.Server
end

--// reuse the context, destroying it while input is in flight makes the server warn
function Flight.SetupContext(player: Player, flyKey: Enum.KeyCode): InputContext
	local existing = player:FindFirstChild(Flight.CONTEXT_NAME)
	local keyboardToggle = existing and existing:FindFirstChild("Toggle") and existing.Toggle:FindFirstChild("Keyboard")
	if existing and existing:IsA("InputContext") and keyboardToggle and keyboardToggle:IsA("InputBinding") then
		keyboardToggle.KeyCode = flyKey
		existing.Enabled = true
		return existing
	elseif existing then
		existing:Destroy()
	end

	local context = Instance.new("InputContext")
	context.Name = Flight.CONTEXT_NAME
	context.Priority = 1000
	context.Sink = false

	local function addAction(name: string, actionType: Enum.InputActionType, bindings: {[string]: {[string]: any}})
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = actionType
		for bindingName, properties in bindings do
			local binding = Instance.new("InputBinding")
			binding.Name = bindingName
			for property, value in properties do
				(binding :: any)[property] = value
			end
			binding.Parent = action
		end
		action.Parent = context
	end

	addAction("Move", Enum.InputActionType.Direction2D, {
		Client = {Type = Enum.InputBindingType.Scriptable},
	})
	addAction("Look", Enum.InputActionType.Direction3D, {
		Client = {Type = Enum.InputBindingType.Scriptable},
	})
	addAction("Vertical", Enum.InputActionType.Direction1D, {
		Keyboard = {Up = Enum.KeyCode.Space, Down = Enum.KeyCode.Q},
		Gamepad = {Up = Enum.KeyCode.ButtonA, Down = Enum.KeyCode.ButtonB},
		DPad = {Up = Enum.KeyCode.DPadUp, Down = Enum.KeyCode.DPadDown},
	})
	addAction("Toggle", Enum.InputActionType.Bool, {
		Keyboard = {KeyCode = flyKey},
		Gamepad = {KeyCode = Enum.KeyCode.ButtonL3},
		Touch = {Type = Enum.InputBindingType.Scriptable},
	})

	context.Parent = player
	return context
end

function Flight.DisableContext(player: Player)
	local context = player:FindFirstChild(Flight.CONTEXT_NAME)
	if context and context:IsA("InputContext") then
		context.Enabled = false
	end
end

function Flight.new(player: Player, root: BasePart, flightScript: Instance): Flight
	local character = root.Parent :: Model
	local context = player:WaitForChild(Flight.CONTEXT_NAME) :: InputContext

	local self = setmetatable({
		Player = player,
		Character = character,
		Humanoid = character:FindFirstChildOfClass("Humanoid"),
		Root = root,
		Position = root:WaitForChild("ADONIS_FLIGHT_POSITION") :: AlignPosition,
		Gyro = root:WaitForChild("ADONIS_FLIGHT_GYRO") :: AlignOrientation,
		Speed = flightScript:WaitForChild("Speed") :: NumberValue,
		Noclip = flightScript:WaitForChild("Noclip") :: BoolValue,
		Context = context,
		Move = context:WaitForChild("Move") :: InputAction,
		Look = context:WaitForChild("Look") :: InputAction,
		Vertical = context:WaitForChild("Vertical") :: InputAction,
		Toggle = context:WaitForChild("Toggle") :: InputAction,
		Predicted = Flight.IsServerAuthority() and RunService:IsClient(),
		Connections = {},
		Destroyed = false,
	}, Flight)

	return self
end

local function facingFrom(look: any, fallback: CFrame): CFrame
	if typeof(look) ~= "Vector3" or not (isFinite(look.X) and isFinite(look.Y) and isFinite(look.Z)) or look.Magnitude < 1e-3 then
		return fallback.Rotation
	end
	look = look.Unit
	local up = if math.abs(look.Y) > 0.999 then fallback.UpVector else Vector3.yAxis
	return CFrame.lookAt(Vector3.zero, look, up)
end

local function readMove(state: any): Vector2
	if typeof(state) ~= "Vector2" or not (isFinite(state.X) and isFinite(state.Y)) or state.Magnitude < DEADZONE then
		return Vector2.zero
	end
	return if state.Magnitude > 1 then state.Unit else state
end

local function readAxis(state: any): number
	if type(state) ~= "number" or not isFinite(state) then
		return 0
	end
	return math.clamp(state, -1, 1)
end

--// client input is untrusted under server authority so validate everything
function Flight.Step(self: Flight, dt: number)
	local root, position, gyro = self.Root, self.Position, self.Gyro

	local wasFlying = root:GetAttribute(FLYING)
	local flying = if wasFlying == nil then true else wasFlying

	local toggle = self.Toggle:GetState() == true
	if toggle and not root:GetAttribute(TOGGLE_HELD) then
		flying = not flying
	end
	root:SetAttribute(TOGGLE_HELD, toggle)
	root:SetAttribute(FLYING, flying)

	if not flying then
		position.MaxForce = 0
		gyro.MaxTorque = 0
		if wasFlying ~= false then
			root:SetAttribute(SPEED, nil)
			root:SetAttribute(TARGET, nil)
			local collisionPart = self.Character:FindFirstChild("CollisionPart")
			if collisionPart and collisionPart:IsA("BasePart") then
				collisionPart.CanCollide = true
			end
		end
		return
	end

	local target = root:GetAttribute(TARGET)
	if wasFlying ~= true or typeof(target) ~= "Vector3" then
		target = root.Position
		gyro.CFrame = root.CFrame
	elseif not self.Predicted and (position.Position - target).Magnitude > 1e-3 then
		--// follow teleports that set the AlignPosition
		target = position.Position
	end
	position.MaxForce = math.huge
	gyro.MaxTorque = 9e9

	local facing = facingFrom(self.Look:GetState(), gyro.CFrame)
	local move = readMove(self.Move:GetState())
	local vertical = readAxis(self.Vertical:GetState())

	local direction = facing.RightVector * move.X + facing.UpVector * vertical + facing.LookVector * move.Y
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end

	local topSpeed = self.Speed.Value
	if not isFinite(topSpeed) then
		topSpeed = 0
	end

	local frames = math.min(dt / FRAME, MAX_FRAMES)
	local speed = root:GetAttribute(SPEED) or 1
	if direction.Magnitude > 0 then
		speed = math.min(speed + topSpeed / 25 * frames, topSpeed)
	else
		speed = 1
	end
	root:SetAttribute(SPEED, speed)

	target += direction * speed * frames
	root:SetAttribute(TARGET, target)
	position.Position = target
	gyro.CFrame = facing * CFrame.Angles(-move.Y * math.rad(speed * 7.5), 0, 0)

	if self.Noclip.Value then
		for _, part in self.Character:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end
	end
end

--// only on change so stuff like :stun isnt overridden
function Flight.Apply(self: Flight)
	local humanoid = self.Humanoid
	local flying = self.Root:GetAttribute(FLYING) ~= false
	if humanoid and flying ~= self.AppliedFlying then
		self.AppliedFlying = flying
		humanoid.PlatformStand = flying
	end
end

function Flight.Destroy(self: Flight)
	if self.Destroyed then
		return
	end
	self.Destroyed = true

	for _, connection in self.Connections do
		connection:Disconnect()
	end
	table.clear(self.Connections)

	if self.OnDestroy then
		task.spawn(self.OnDestroy)
	end

	if self.Predicted then
		return
	end

	if self.Humanoid then
		self.Humanoid.PlatformStand = false
	end
	self.Position.MaxForce = 0
	self.Gyro.MaxTorque = 0

	local collisionPart = self.Character:FindFirstChild("CollisionPart")
	if collisionPart and collisionPart:IsA("BasePart") then
		collisionPart.CanCollide = true
	end

	for _, attribute in {FLYING, SPEED, TOGGLE_HELD, TARGET} do
		self.Root:SetAttribute(attribute, nil)
	end
end

function Flight.Run(player: Player, root: BasePart, flightScript: Instance): Flight
	local self = Flight.new(player, root, flightScript)
	local connections = self.Connections

	--// old flight cleanup might not have run
	if not self.Predicted then
		for _, attribute in {FLYING, SPEED, TOGGLE_HELD, TARGET} do
			root:SetAttribute(attribute, nil)
		end
	end

	if Flight.IsServerAuthority() then
		table.insert(connections, RunService:BindToSimulation(function(dt)
			self:Step(dt)
		end, Enum.StepFrequency.Hz60))
		table.insert(connections, RunService.PostSimulation:Connect(function()
			self:Apply()
		end))
	else
		table.insert(connections, RunService.PreRender:Connect(function(dt)
			self:Step(dt)
			self:Apply()
		end))
	end

	local function stop()
		self:Destroy()
	end

	for _, instance in {flightScript, self.Position, self.Gyro, self.Speed, self.Noclip, self.Context} do
		local parent = instance.Parent
		table.insert(connections, instance.AncestryChanged:Connect(function()
			if instance.Parent ~= parent or not instance:IsDescendantOf(game) then
				stop()
			end
		end))
	end
	if self.Humanoid then
		table.insert(connections, self.Humanoid.Died:Connect(stop))
	end

	return self
end

return Flight
