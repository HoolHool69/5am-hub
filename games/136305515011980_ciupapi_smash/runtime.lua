--!strict

local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Policy = require(script.Parent.policy)

local Runtime = {}
Runtime.__index = Runtime
local actionName = "FiveAMCiupapiPound"

function Runtime.new(context: any): any
    local self: any = setmetatable({
        Context = context, World = context.World or workspace, Destroyed = false,
        Connections = {}, Resources = {}, Locations = {}, Highlights = {}, Prompts = {},
        Skipped = setmetatable({}, { __mode = "k" }), Target = nil, State = nil,
        PendingShop = nil, LastPound = -math.huge, PoundTicket = nil,
        LastSmash = -math.huge, LastShop = -math.huge, LastScan = -math.huge,
        Combo = 0, Rage = false, ZonesUnlocked = 0, LastError = nil,
    }, Runtime)
    local function Listen(name: string, callback: (...any) -> ())
        local connection = context.Remotes:Connect(name, function(...: any)
            if not self.Destroyed then callback(...) end
        end)
        if connection then table.insert(self.Connections, connection) end
    end
    Listen("ShopUpdate", function(action: any, data: any)
        if action == "state" and type(data) == "table" and type(data.ups) == "table" then
            self.State = data
            local pending = self.PendingShop
            if pending then
                local confirmed = pending.Kind == "rebirth" and (tonumber(data.rebirths) or 0) > pending.Before
                for _, upgrade in data.ups do
                    if pending.Kind == "buy" and upgrade.key == pending.Key and (tonumber(upgrade.level) or 0) > pending.Before then confirmed = true end
                end
                if confirmed then self.PendingShop = nil end
            end
        end
    end)
    Listen("ComboUpdate", function(combo: any, rage: any)
        self.Combo = tonumber(combo) or 0
        self.Rage = rage == true
    end)
    Listen("ZoneUpdate", function(action: any, a: any, b: any, unlocked: any)
        if action == "progress" then self.ZonesUnlocked = tonumber(unlocked) or self.ZonesUnlocked
        elseif action == "unlocked" then self.ZonesUnlocked = math.max(self.ZonesUnlocked, tonumber(b) or 0) end
    end)
    return self
end

function Runtime:Flag(name: string, default: any): any
    local value = self.Context.Flags:Get("Ciupapi" .. name)
    return if value == nil then default else value
end

function Runtime:Character(): (any?, any?)
    local character = self.Context.LocalPlayer.Character
    if not character then return nil, nil end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if humanoid and root and humanoid.Health > 0 then return humanoid, root end
    return nil, nil
end

function Runtime:Plot(): Instance?
    local plots = self.World:FindFirstChild("Plots")
    return if plots then plots:FindFirstChild("Plot_" .. tostring(self.Context.LocalPlayer.UserId)) else nil
end

function Runtime:IsActive(model: any): boolean
    local part = model and model.Parent and model:IsA("Model") and model.PrimaryPart
    if not part or not part.Parent or not part.Anchored or part.Transparency >= 1 then return false end
    local health = model:GetAttribute("Health")
    return health == nil or (type(health) == "number" and health > 0)
end

function Runtime:Scan()
    local plot = self:Plot()
    self.Resources = {}
    self.Locations = {}
    if not plot then return end
    local objects = plot:FindFirstChild("Objects")
    local _, root = self:Character()
    if objects then
        for _, model in objects:GetChildren() do
            local zoneText, kind = string.match(model.Name, "^Z(%d+)_(%a+)_")
            if zoneText and (kind == "Tree" or kind == "Rock" or kind == "Crystal") and self:IsActive(model) then
                local part = model.PrimaryPart
                local golden = model:GetAttribute("Golden") == true or model:GetAttribute("IsGolden") == true
                    or string.find(string.lower(model.Name), "gold", 1, true) ~= nil
                if not golden then
                    for _, item in model:GetDescendants() do
                        if item:IsA("Beam") or item.Name == "GoldenBeam" then golden = true; break end
                    end
                end
                table.insert(self.Resources, {
                    Model = model, Id = model.Name, Kind = kind, Zone = tonumber(zoneText), Golden = golden,
                    Active = true, Position = part.Position,
                    Distance = if root then (root.Position - part.Position).Magnitude else math.huge,
                })
            end
        end
    end
    local spawn = plot:FindFirstChild("Spawn")
    if spawn and spawn:IsA("BasePart") then self.Locations.Spawn = spawn.CFrame + Vector3.new(0, 4, 0) end
    for _, folder in plot:GetChildren() do
        local index = tonumber(string.match(folder.Name, "^Zone(%d+)$"))
        local ground = folder:FindFirstChild("Ground")
        if index and ground and ground:IsA("BasePart") then
            self.Locations["Zone " .. tostring(index)] = CFrame.new(ground.Position + Vector3.new(12, 5, 0))
            if index == 0 then self.Locations.Hub = self.Locations["Zone 0"] end
        end
    end
end

function Runtime:ChooseTarget(): (any?, boolean)
    local candidates = {}
    local options = {
        Kinds = self:Flag("Resources", { "Tree", "Rock", "Crystal" }),
        Mode = "Highest Zone",
        Zones = self:Flag("FarmZone", { "All" }),
        GoldenFirst = self:Flag("GoldenFirst", true),
    }
    local currentEligible = false
    local _, root = self:Character()
    for _, entry in self.Resources do
        if self:IsActive(entry.Model) and (self.Skipped[entry.Model] or 0) <= os.clock() then
            entry.Position = entry.Model.PrimaryPart.Position
            entry.Distance = if root then (root.Position - entry.Position).Magnitude else math.huge
            table.insert(candidates, entry)
            if self.Target and entry.Model == self.Target.Model and Policy.SelectTarget({ entry }, options) then
                currentEligible = true
            end
        end
    end
    return Policy.SelectTarget(candidates, options), currentEligible
end

function Runtime:CurrentZone(position: Vector3): number?
    local nearest, distance = nil, math.huge
    for name, destination in self.Locations do
        local zone = tonumber(string.match(name, "^Zone (%d+)$"))
        if zone then
            local offset = destination.Position - position
            local current = Vector2.new(offset.X, offset.Z).Magnitude
            if current < distance then nearest = zone; distance = current end
        end
    end
    return nearest
end

function Runtime:MoveToTarget(entry: any)
    local humanoid, root = self:Character()
    if not root or self.PoundTicket then return end
    local part = entry.Model.PrimaryPart
    local offset = Vector3.new(root.Position.X - part.Position.X, 0, root.Position.Z - part.Position.Z)
    local direction = if offset.Magnitude > 0.01 then offset.Unit else Vector3.new(0, 0, 1)
    local distance = math.max(2, tonumber(self:Flag("StandDistance", 4)) or 4)
    local point = part.Position + direction * distance
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { entry.Model.Parent, self.Context.LocalPlayer.Character }
    local result = self.World:Raycast(point + Vector3.new(0, 50, 0), Vector3.new(0, -150, 0), params)
    local y = (if result then result.Position.Y else part.Position.Y) + humanoid.HipHeight + root.Size.Y * 0.5
    local destination = Vector3.new(point.X, y, point.Z)
    if self:Flag("Movement", "Teleport") == "Walk" and self:CurrentZone(root.Position) == entry.Zone then
        humanoid:MoveTo(destination)
        self.FarmMoving = true
        if (root.Position - destination).Magnitude <= 2 then root.CFrame = CFrame.lookAt(root.Position, Vector3.new(part.Position.X, root.Position.Y, part.Position.Z)) end
    else
        root.CFrame = CFrame.lookAt(destination, Vector3.new(part.Position.X, y, part.Position.Z))
        root.AssemblyLinearVelocity = Vector3.zero
        if self.FarmMoving then humanoid:MoveTo(root.Position); self.FarmMoving = false end
    end
end

function Runtime:FinishPound(ticket: any)
    if self.PoundTicket ~= ticket then return end
    self.PoundTicket = nil
    self.Context.Remotes:Pound("land")
end

function Runtime:Pound(): any
    if self.Destroyed then return { Success = false, Message = "Module unloaded." } end
    if self.PoundTicket then return { Success = false, Message = "Ground pound is active." } end
    local cooldown = if self:Flag("NoCooldown", false) then 0 else 4
    if os.clock() - self.LastPound < cooldown then return { Success = false, Message = "Ground pound is cooling down." } end
    local humanoid, root = self:Character()
    if not root then return { Success = false, Message = "Character unavailable." } end
    if humanoid.FloorMaterial == Enum.Material.Air then return { Success = false, Message = "Land before ground pounding." } end
    local result = self.Context.Remotes:Pound("start")
    if not result.Success then return result end
    local ticket = { Root = root }
    self.PoundTicket = ticket
    self.LastPound = os.clock()
    task.spawn(function()
        local ok, message = pcall(function()
            if self:Flag("InstantPound", false) then
                RunService.Heartbeat:Wait()
            else
                humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
                local velocity = root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity = Vector3.new(velocity.X * 0.3, 72, velocity.Z * 0.3)
                local started = os.clock()
                while self.PoundTicket == ticket and not self.Destroyed and os.clock() - started < 0.5 do task.wait() end
                if self.PoundTicket ~= ticket or self.Destroyed or not root.Parent or humanoid.Health <= 0 then return end
                root.AssemblyLinearVelocity = Vector3.new(0, -140, 0)
                started = os.clock()
                repeat task.wait() until self.PoundTicket ~= ticket or self.Destroyed or not root.Parent
                    or humanoid.Health <= 0 or humanoid.FloorMaterial ~= Enum.Material.Air or os.clock() - started >= 2.5
            end
        end)
        self:FinishPound(ticket)
        if not ok then self.LastError = tostring(message) end
    end)
    return result
end

function Runtime:BuyUpgrade(key: string): any
    if self.Destroyed or self.PendingShop then return { Success = false, Message = "Waiting for shop state." } end
    local upgrade = Policy.SelectUpgrade(self.State, { key }, tonumber(self:Flag("WoodReserve", 0)) or 0)
    if not upgrade then return { Success = false, Message = "Upgrade is unavailable or unaffordable." } end
    self.PendingShop = { Kind = "buy", Key = key, Before = upgrade.level, Started = os.clock() }
    self.LastShop = os.clock()
    local result = self.Context.Remotes:Buy(key)
    if not result.Success then self.PendingShop = nil end
    return result
end

function Runtime:Rebirth(): any
    if self.Destroyed or self.PendingShop then return { Success = false, Message = "Waiting for shop state." } end
    if not Policy.CanRebirth(self.State, tonumber(self:Flag("WoodReserve", 0)) or 0) then
        return { Success = false, Message = "Not enough wood to rebirth." }
    end
    self.PendingShop = { Kind = "rebirth", Before = tonumber(self.State.rebirths) or 0, Started = os.clock() }
    self.LastShop = os.clock()
    local result = self.Context.Remotes:Rebirth()
    if not result.Success then self.PendingShop = nil end
    return result
end

function Runtime:ShopStep()
    if self.PendingShop then
        if not self.PendingShop.Notified and os.clock() - self.PendingShop.Started > 8 then
            self.PendingShop.Notified = true
            self.Context.Notify("Shop", "Purchase result is unconfirmed. Use Reset Shop Queue to pause spending and recover, or rejoin.")
            self.Context.Remotes:Sync()
        end
        return
    end
    if os.clock() - self.LastShop < 0.3 then return end
    local reserve = tonumber(self:Flag("WoodReserve", 0)) or 0
    if self:Flag("AutoRebirth", false) and Policy.CanRebirth(self.State, reserve) then self:Rebirth(); return end
    if self:Flag("AutoUpgrade", false) then
        local entry = Policy.SelectUpgrade(self.State, self:Flag("Upgrades", { "value", "swing", "reach", "move" }), reserve)
        if entry then self:BuyUpgrade(entry.key) end
    end
end

function Runtime:ResetShopQueue()
    self.Context.Flags:Set("CiupapiAutoUpgrade", false)
    self.Context.Flags:Set("CiupapiAutoRebirth", false)
    self.PendingShop = nil
    self.Context.Remotes:Sync()
    self.Context.Notify("Shop", "Queue reset and auto spending paused. The earlier request may still complete.")
end

function Runtime:Teleport(name: string): any
    self:Scan()
    local _, root = self:Character()
    local destination = self.Locations[name]
    if not root or not destination then return { Success = false, Message = "Location is not loaded." } end
    root.CFrame = destination
    root.AssemblyLinearVelocity = Vector3.zero
    self.Target = nil
    return { Success = true, Message = "Teleported." }
end

function Runtime:LocationNames(): {string}
    self:Scan()
    local result = {}
    for name in self.Locations do table.insert(result, name) end
    table.sort(result, function(a, b)
        local left, right = tonumber(string.match(a, "%d+")), tonumber(string.match(b, "%d+"))
        if left and right then return left < right end
        return a < b
    end)
    return result
end

function Runtime:NearestGate(): any
    local plot = self:Plot()
    local _, root = self:Character()
    if not plot or not root then return { Success = false, Message = "Character unavailable." } end
    local nearest, distance = nil, math.huge
    for _, item in plot:GetDescendants() do
        if item:IsA("ProximityPrompt") and item.Enabled and item.Parent:IsA("BasePart") then
            local current = (root.Position - item.Parent.Position).Magnitude
            if current < distance then nearest = item; distance = current end
        end
    end
    if not nearest then return { Success = false, Message = "No unlocked gate is loaded." } end
    root.CFrame = CFrame.new(nearest.Parent.Position + Vector3.new(0, 0, 4))
    root.AssemblyLinearVelocity = Vector3.zero
    return self.Context.Remotes:UseGate(nearest, self.Context.Environment)
end

function Runtime:PresentationStep()
    local wanted = {}
    local all = self:Flag("ResourceESP", false)
    local gold = self:Flag("GoldenESP", false)
    for _, entry in self.Resources do
        if all or (gold and entry.Golden) then
            wanted[entry.Model] = true
            local highlight = self.Highlights[entry.Model]
            if not highlight then
                highlight = Instance.new("Highlight")
                highlight.Name = "FiveAMResource"
                highlight.Adornee = entry.Model
                highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                highlight.FillTransparency = 0.65
                highlight.Parent = entry.Model
                self.Highlights[entry.Model] = highlight
            end
            highlight.FillColor = if entry.Golden then Color3.fromRGB(255, 205, 70) else Color3.fromRGB(139, 92, 246)
            highlight.OutlineColor = highlight.FillColor
        end
    end
    for model, highlight in self.Highlights do
        if not wanted[model] or not model.Parent then highlight:Destroy(); self.Highlights[model] = nil end
    end
    local plot = self:Plot()
    if plot and self:Flag("InstantGates", false) then
        for _, item in plot:GetDescendants() do
            if item:IsA("ProximityPrompt") then
                if not self.Prompts[item] then
                    self.Prompts[item] = { item.HoldDuration, item.RequiresLineOfSight, item.MaxActivationDistance }
                end
                item.HoldDuration = 0
                item.RequiresLineOfSight = false
                item.MaxActivationDistance = 32
            end
        end
    else self:RestorePrompts() end
end

function Runtime:RestorePrompts()
    for prompt, original in self.Prompts do
        if prompt.Parent then
            prompt.HoldDuration = original[1]
            prompt.RequiresLineOfSight = original[2]
            prompt.MaxActivationDistance = original[3]
        end
    end
    table.clear(self.Prompts)
end

function Runtime:Stop()
    for _, name in { "AutoFarm", "AutoSmash", "AutoPound", "AutoUpgrade", "AutoRebirth" } do
        self.Context.Flags:Set("Ciupapi" .. name, false)
    end
    self.Target = nil
    local humanoid, root = self:Character()
    if humanoid and root then humanoid:MoveTo(root.Position) end
end

function Runtime:Tick()
    if self.Destroyed then return end
    local now = os.clock()
    if now - self.LastScan >= 0.5 then
        self.LastScan = now
        self:Scan()
        self:PresentationStep()
    end
    local humanoid, root = self:Character()
    if root then
        if self.PoundTicket and self.PoundTicket.Root ~= root then self:FinishPound(self.PoundTicket) end
        if self:Flag("AutoFarm", false) then
            local timeout = tonumber(self:Flag("TargetTime", 3)) or 3
            if self.Target and now - self.TargetSince >= timeout then
                self.Skipped[self.Target.Model] = now + 2
                self.Target = nil
            end
            local nextTarget, currentEligible = self:ChooseTarget()
            if self.Target and (not nextTarget or not currentEligible
                or nextTarget.Zone ~= self.Target.Zone
                or (self:Flag("GoldenFirst", true) and nextTarget.Golden and not self.Target.Golden)) then self.Target = nil end
            if not self.Target and nextTarget then self.Target = nextTarget; self.TargetSince = now end
            if self.Target then self:MoveToTarget(self.Target)
            elseif self.FarmMoving then humanoid:MoveTo(root.Position); self.FarmMoving = false end
        else
            if self.FarmMoving then humanoid:MoveTo(root.Position); self.FarmMoving = false end
            self.Target = nil
        end
        if (self:Flag("AutoSmash", false) or (self:Flag("AutoFarm", false) and self.Target))
            and now - self.LastSmash >= math.max(0.01, tonumber(self:Flag("SmashInterval", 0.08)) or 0.08)
        then
            self.LastSmash = now
            local result = self.Context.Remotes:Smash()
            if not result.Success then self.LastError = result.Message end
        end
        if self:Flag("AutoPound", false) and now - self.LastPound >= math.max(0.03, tonumber(self:Flag("PoundInterval", 0.1)) or 0.1) then self:Pound() end
    elseif self.PoundTicket then self:FinishPound(self.PoundTicket) end
    self:ShopStep()
end

function Runtime:Start()
    self:Scan()
    self.Context.Remotes:Sync()
    ContextActionService:BindActionAtPriority(actionName, function(_name: string, state: any)
        if self.Destroyed or not self:Flag("NoCooldown", false) then return Enum.ContextActionResult.Pass end
        if state == Enum.UserInputState.Begin and not UserInputService:GetFocusedTextBox() then self:Pound() end
        return Enum.ContextActionResult.Sink
    end, false, Enum.ContextActionPriority.High.Value + 1, Enum.KeyCode.Q, Enum.KeyCode.ButtonL2)
    self.InputBound = true
    task.spawn(function()
        while not self.Destroyed do
            local ok, message = pcall(function() self:Tick() end)
            if not ok then self.LastError = tostring(message) end
            task.wait(0.03)
        end
    end)
end

function Runtime:Summary(): string
    return string.format("Wood: %s | Rebirths: %s | Combo: %d | Zones: %d | Resources: %d%s",
        tostring(self.State and self.State.wood or "syncing"), tostring(self.State and self.State.rebirths or "syncing"),
        self.Combo, self.ZonesUnlocked, #self.Resources, if self.LastError then " | " .. self.LastError else "")
end

function Runtime:Destroy()
    if self.Destroyed then return end
    self.Destroyed = true
    if self.PoundTicket then self:FinishPound(self.PoundTicket) end
    if self.InputBound then ContextActionService:UnbindAction(actionName); self.InputBound = false end
    for _, connection in self.Connections do connection:Disconnect() end
    table.clear(self.Connections)
    for _, highlight in self.Highlights do highlight:Destroy() end
    table.clear(self.Highlights)
    self:RestorePrompts()
    local humanoid, root = self:Character()
    if humanoid and root then humanoid:MoveTo(root.Position) end
end

return Runtime
