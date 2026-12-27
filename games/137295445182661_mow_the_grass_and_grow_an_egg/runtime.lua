--!strict

local Runtime = {}
Runtime.__index = Runtime

local PREFIX = "MowEgg"
local eggProximityActions = { Place = true }

function Runtime.new(context: any): any
    return setmetatable({
        Context = context,
        Running = false,
        Generation = 0,
        Connections = {},
        Pending = {},
        Fallback = {},
        FieldStalls = {},
        CareLastUseAt = {},
        CareActive = false,
        LastToolUseAt = nil,
        LastToolKind = nil,
        HatchWaitSignature = nil,
        HatchWaitAt = nil,
        State = nil,
        QuestFocus = nil,
        RouteBusy = false,
        ActiveRoute = nil,
        StateConnection = nil,
        LastError = nil,
        LastErrorAt = 0,
        LastEquipAt = 0,
        Status = "Waiting for game state",
    }, Runtime)
end

function Runtime:Flag(name: string, default: any): any
    local flags = self.Context.Flags
    if not flags then return default end
    local value = flags:Get(PREFIX .. name)
    return if value == nil then default else value
end

function Runtime:NotifyError(message: string)
    local now = os.clock()
    if message ~= self.LastError or now - self.LastErrorAt > 10 then
        self.LastError = message
        self.LastErrorAt = now
        if self.Context.Notify then self.Context.Notify("Grass & Eggs", message, 5) end
    end
end

function Runtime:FindOwnerPlot(): any?
    local plotData = self.Context.PlotData
    local player = self.Context.LocalPlayer
    if not plotData or not player then return nil end
    for _, plot in plotData:GetChildren() do
        if plot:GetAttribute("OwnerId") == player.UserId then return plot end
    end
    return nil
end

function Runtime:FindOwnerModel(): any?
    local info = self:FindOwnerPlot()
    local plots = self.Context.Plots
    return if info and plots then plots:FindFirstChild(info.Name) else nil
end

function Runtime:CanAttempt(key: string, signature: string, now: number, interval: number): boolean
    local pending = self.Pending[key]
    return not pending or pending.Signature ~= signature or (interval >= 0 and now - pending.At >= interval)
end

function Runtime:MarkAttempt(key: string, signature: string, now: number)
    local old = self.Pending[key]
    if not old or old.Signature ~= signature then self.Fallback[key] = nil end
    self.Pending[key] = {
        Signature = signature,
        At = now,
        Attempts = if old and old.Signature == signature then old.Attempts + 1 else 1,
    }
end

function Runtime:Clock(): number
    return if self.Context.Clock then self.Context.Clock() else os.clock()
end

function Runtime:RouteDecision(key: string, signature: string, target: any?): boolean?
    local mode = self:Flag("Movement", "Auto")
    if mode == "Remote Only" or not target then return false end
    if mode == "Plot Hop" then return true end
    local pending = self.Pending[key]
    if not pending or pending.Signature ~= signature then return false end
    local elapsed = self:Clock() - pending.At
    if self.Fallback[key] == signature then
        return if eggProximityActions[key] and elapsed >= 5 then true else nil
    end
    if elapsed < 3 then return nil end
    return true
end

function Runtime:TryAction(key: string, signature: string, interval: number, actionName: string, ...: any): boolean
    local now = os.clock()
    if not self:CanAttempt(key, signature, now, interval) then return false end
    local result = self.Context.Remotes:FireAction(actionName, ...)
    if not result.Success then self:NotifyError(result.Message); return false end
    self:MarkAttempt(key, signature, now)
    return true
end

function Runtime:Decode(value: any): any
    if type(value) ~= "string" or value == "" then return {} end
    local service = self.Context.HttpService
    if not service then return {} end
    local ok, decoded = pcall(service.JSONDecode, service, value)
    return if ok and type(decoded) == "table" then decoded else {}
end

function Runtime:ServerNow(): number
    local world = self.Context.Workspace
    if world and type(world.GetServerTimeNow) == "function" then return world:GetServerTimeNow() end
    return os.time()
end

function Runtime:GetSnapshot(): any?
    local info = self:FindOwnerPlot()
    if not info then return nil end
    local player = self.Context.LocalPlayer
    local pen = self:Decode(info:GetAttribute("PenEggs"))
    local readyEggId = nil
    local now = self:ServerNow()
    for _, egg in pen do
        if type(egg) == "table" and type(egg.t) == "number" and egg.t <= now then
            readyEggId = egg.i
            break
        end
    end
    local selected = self:Flag("SelectedEgg", "Meadow")
    local indexSlot = nil
    if self:Flag("IndexFarm", false) then
        selected, indexSlot = self.Context.Policy.SelectIndexEgg(self.State, self.Context.Config, self:Flag("IndexEgg", "Meadow"))
    end
    local attributes = info:GetAttributes()
    return {
        Info = info,
        Model = self:FindOwnerModel(),
        PenEggs = pen,
        PenCount = #pen,
        PenCapacity = self.Context.Config.PenEggs or 6,
        ReadyEggId = readyEggId,
        EggId = attributes.Egg1,
        BaseId = attributes.Base1,
        Food = attributes.Food1 or 0,
        Tasks = self:Decode(attributes.Tasks1),
        Carry = player:GetAttribute("Carry"),
        Cash = player:GetAttribute("Cash") or 0,
        Clippings = player:GetAttribute("Clippings") or 0,
        SelectedEgg = selected,
        IndexSlot = indexSlot,
        Now = now,
    }
end

function Runtime:FindTool(kind: string): any?
    local player = self.Context.LocalPlayer
    for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
        if container then
            for _, tool in container:GetChildren() do
                if tool:IsA("Tool") and tool:GetAttribute("Kind") == kind then return tool end
            end
        end
    end
    return nil
end

function Runtime:EquipTool(kind: string): boolean
    local player = self.Context.LocalPlayer
    local character = player.Character
    if not character then return false end
    local tool = self:FindTool(kind)
    if not tool then self:NotifyError(kind .. " tool unavailable."); return false end
    if tool.Parent == character then return true end
    if not self:Flag("AutoEquipTools", true) then return false end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return false end
    local ok, err = pcall(humanoid.EquipTool, humanoid, tool)
    if not ok then self:NotifyError(tostring(err)); return false end
    task.wait(0.12)
    local equipped = tool.Parent == character
    if equipped and self.Context.Reach then self.Context.Reach:Apply(self:FindOwnerModel(), tool) end
    return equipped
end

function Runtime:GetRoot(): any?
    local character = self.Context.LocalPlayer.Character
    return if character then character:FindFirstChild("HumanoidRootPart") else nil
end

function Runtime:AtPosition(target: any?, forceHop: boolean, callback: () -> ()): boolean
    if self.RouteBusy then return false end
    local root = self:GetRoot()
    local mode = self:Flag("Movement", "Auto")
    local shouldHop = target and root and mode ~= "Remote Only" and (forceHop or mode == "Plot Hop")
    local original = if shouldHop then root.CFrame else nil
    local wait = self.Context.Wait or task.wait
    local route = { Root = root, Original = original, Cancelled = false }
    self.ActiveRoute = route
    self.RouteBusy = true
    local ok, err = pcall(function()
        if shouldHop then
            root.CFrame = target
            wait(0.18)
        end
        if self.Running and not route.Cancelled then callback() end
        if shouldHop then wait(0.18) end
    end)
    if not route.Cancelled and original and root and root.Parent then
        local restored, restoreError = pcall(function() root.CFrame = original end)
        if not restored then self:NotifyError(tostring(restoreError)) end
    end
    if self.ActiveRoute == route then self.ActiveRoute = nil end
    self.RouteBusy = false
    if not ok then self:NotifyError(tostring(err)) end
    return ok and not route.Cancelled
end

function Runtime:CancelRoute()
    local route = self.ActiveRoute
    if not route then return end
    route.Cancelled = true
    self.ActiveRoute = nil
    if route.Original and route.Root and route.Root.Parent then
        local ok, err = pcall(function() route.Root.CFrame = route.Original end)
        if not ok then self:NotifyError(tostring(err)) end
    end
end

function Runtime:UseTool(kind: string, key: string, signature: string, target: any?): boolean
    local now = self:Clock()
    local interval = self:Flag("ActionInterval", 0.46)
    local policy = self.Context.Policy
    if self.LastToolUseAt and policy and type(policy.ToolInterval) == "function" then
        local swing = math.max(0, tonumber(self.Context.LocalPlayer:GetAttribute("Buff_swing")) or 0)
        local normalInterval = policy.ToolInterval(self.LastToolKind, swing)
        if now - self.LastToolUseAt < math.max(interval / (1 + swing), normalInterval) then return false end
    end
    local hop = self:RouteDecision(key, signature, target)
    if hop == nil or not self:CanAttempt(key, signature, now, interval) then return false end
    local generation = self.Generation
    if not self:EquipTool(kind) then return false end
    if generation ~= self.Generation then return false end
    if self.Context.Reach then self.Context.Reach:Apply(self:FindOwnerModel(), self:FindTool(kind)) end
    local sent = false
    self:AtPosition(target, hop == true, function()
        sent = self:TryAction(key, signature, interval, "Use")
    end)
    if sent then
        self.LastToolUseAt = self:Clock()
        self.LastToolKind = kind
        if hop then self.Fallback[key] = signature end
    end
    return sent
end

function Runtime:SelectFarmAction(entries: {any}, now: number, options: any): any?
    local clock = self:Clock()
    local blocked = {}
    for signature, retryAt in self.FieldStalls do
        if clock < retryAt then
            blocked[signature] = true
        else
            self.FieldStalls[signature] = nil
            for _, key in { "Mow", "Sow", "WaterField" } do
                if self.Fallback[key] == signature then
                    self.Fallback[key] = nil
                    self.Pending[key] = nil
                end
            end
        end
    end
    options.BlockedSignatures = blocked
    while true do
        local action = self.Context.Policy.SelectFieldAction(entries, now, options)
        if not action then return nil end
        local key = if action.Kind == "Water" then "WaterField" else action.Kind
        local pending = self.Pending[key]
        if self.Fallback[key] ~= action.Signature or not pending or pending.Signature ~= action.Signature
            or clock - pending.At < 3 then return action end
        self.FieldStalls[action.Signature] = clock + 10
        blocked[action.Signature] = true
    end
end

function Runtime:FarmStep(snapshot: any)
    local model = snapshot.Model
    local tiles = model and model:FindFirstChild("Tiles")
    if not tiles then return end
    local entries = {}
    for _, tile in tiles:GetChildren() do
        table.insert(entries, { Instance = tile, Open = tile:GetAttribute("Open"), Grass = tile:GetAttribute("Grass"),
            T0 = tile:GetAttribute("T0"), Dur = tile:GetAttribute("Dur"), Wet = tile:GetAttribute("Wet") })
    end
    local focus = self.QuestFocus and self.QuestFocus.id
    local questFarming = self:Flag("AutoQuests", false) and (focus == "Mow" or focus == "Sow"
        or focus == "Water" or focus == "Kind" or focus == "Golden" or focus == "Rainbow"
        or focus == "Feed" or focus == "Grow" or focus == "Place" or focus == "Hatch" or focus == "Rare")
    local flags = { AutoFarm = self:Flag("AutoFarm", false), AutoQuests = questFarming,
        AutoEgg = self:Flag("AutoEgg", false), IndexFarm = self:Flag("IndexFarm", false),
        GrowthTarget = self:Flag("GrowthTarget", 3), IndexSlot = snapshot.IndexSlot }
    if not self.Context.Policy.NeedsFarm(snapshot, self.Context.Config, flags) then return end
    local action = self:SelectFarmAction(entries, snapshot.Now, {
        Focus = focus, AutoMow = self:Flag("AutoMow", true), AutoPlant = self:Flag("AutoPlant", true),
        AutoWaterQuest = self:Flag("AutoWaterQuest", true),
    })
    if not action then return end
    local center = CFrame.new(action.Tile.Instance.Position + Vector3.new(0, 5, 0))
    local key = if action.Kind == "Water" then "WaterField" else action.Kind
    self:UseTool(action.Kind, key, action.Signature, center)
end

function Runtime:IncubatorTarget(model: any, point: any): any
    local tiles = model and model:FindFirstChild("Tiles")
    local fieldCenter = Vector3.zero
    local count = 0
    if tiles then
        for _, tile in tiles:GetChildren() do
            if tile:IsA("BasePart") then
                fieldCenter += tile.Position
                count += 1
            end
        end
    end
    local direction = if count > 0 then fieldCenter / count - point.Position else Vector3.zero
    local horizontal = Vector3.new(direction.X, 0, direction.Z)
    local offset = if horizontal.Magnitude > 0.01 then horizontal.Unit * 6 else Vector3.new(0, 0, 8)
    return CFrame.lookAt(point.Position + offset + Vector3.new(0, 3, 0), point.Position)
end

function Runtime:ParkAtIncubator(target: any, pointPosition: any): boolean
    local root = self:GetRoot()
    if self:Flag("Movement", "Auto") == "Remote Only" or not root then return true end
    if (root.Position - pointPosition).Magnitude <= 9 then return true end
    local generation = self.Generation
    local ok, err = pcall(function() root.CFrame = target end)
    if not ok then self:NotifyError(tostring(err)); return false end
    local wait = self.Context.Wait or task.wait
    wait(0.18)
    return self.Running and generation == self.Generation and root.Parent ~= nil
end

function Runtime:IncubatorPrompt(snapshot: any, promptName: string, key: string, signature: string)
    local model = snapshot.Model
    local inc = model and model:FindFirstChild("Incubator1")
    local point = inc and inc:FindFirstChild("Point")
    local prompt = point and point:FindFirstChild(promptName)
    if not prompt or not prompt.Parent or not prompt.Enabled then return end
    local target = self:IncubatorTarget(model, point)
    if not self:ParkAtIncubator(target, point.Position) then return end
    if not self:CanAttempt(key, signature, self:Clock(), 1) then return end
    self:AtPosition(nil, false, function()
        local result = self.Context.Remotes:TriggerPrompt(prompt, self.Context.Environment)
        if result.Success then
            self:MarkAttempt(key, signature, self:Clock())
        else self:NotifyError(result.Message) end
    end)
end

function Runtime:CareStep(snapshot: any, taskName: string)
    if taskName == "gold" or taskName == "rain" then
        self:FarmStep(snapshot)
        return
    end
    local model = snapshot.Model
    local inc = model and model:FindFirstChild("Incubator1")
    local point = inc and inc:FindFirstChild("Point")
    if not point then return end
    local kind = if taskName == "crack" then "Mow" else "Water"
    local target = self:IncubatorTarget(model, point)
    local progress = tonumber(snapshot.Tasks[taskName]) or 0
    self.CareActive = true
    if not self:ParkAtIncubator(target, point.Position) then return end
    self:CareUse(kind, "Care" .. taskName, tostring(snapshot.EggId) .. ":" .. tostring(progress), nil)
end

function Runtime:CareUse(kind: string, key: string, signature: string, target: any?): boolean
    local now = self:Clock()
    local interval = self.Context.Policy.CareInterval(kind, self.Context.LocalPlayer:GetAttribute("Buff_swing"))
    local last = self.CareLastUseAt[kind]
    if last and now - last < interval then return false end
    if not self:UseTool(kind, key, signature, target) then return false end
    self.CareLastUseAt[kind] = self:Clock()
    return true
end

function Runtime.ChoosePenCoordinates(penEggs: {any}, minPoint: any, maxPoint: any): (number, number)
    local bestX, bestZ, bestDistance = minPoint.X, minPoint.Z, -1
    for row = 1, 2 do
        for column = 1, 4 do
            local x = minPoint.X + (maxPoint.X - minPoint.X) * column / 5
            local z = minPoint.Z + (maxPoint.Z - minPoint.Z) * row / 3
            local nearest = math.huge
            for _, egg in penEggs do
                local dx, dz = x - (egg.x or 0), z - (egg.z or 0)
                nearest = math.min(nearest, dx * dx + dz * dz)
            end
            if nearest > bestDistance then bestX, bestZ, bestDistance = x, z, nearest end
        end
    end
    return bestX, bestZ
end

function Runtime:PlaceEgg(snapshot: any)
    local model = snapshot.Model
    local origin = model and model:GetAttribute("Origin")
    if not origin then return end
    local minPoint, maxPoint = self.Context.Config.PenMin, self.Context.Config.PenMax
    local x, z = Runtime.ChoosePenCoordinates(snapshot.PenEggs, minPoint, maxPoint)
    local location = origin:PointToWorldSpace(Vector3.new(x, 8, z - 10))
    local target = CFrame.lookAt(location, origin:PointToWorldSpace(Vector3.new(x, 8, z)))
    local signature = tostring(snapshot.Carry)
    local hop = self:RouteDecision("Place", signature, target)
    if hop == nil or (not hop and not self:CanAttempt("Place", signature, self:Clock(), 5)) then return end
    self:AtPosition(target, hop == true, function()
        local result = self.Context.Remotes:FireAction("Place")
        if result.Success then
            self:MarkAttempt("Place", signature, self:Clock())
            if hop then self.Fallback.Place = signature end
        else self:NotifyError(result.Message) end
    end)
end

function Runtime:HatchPrepared(snapshot: any): boolean
    local state = self.State
    if not state then return true end
    local signature = tostring(snapshot.ReadyEggId) .. ":" .. tostring(snapshot.IndexSlot)
    local function WaitForSetup(): boolean
        if self.HatchWaitSignature ~= signature then
            self.HatchWaitSignature = signature
            self.HatchWaitAt = self:Clock()
        end
        return self:Clock() - self.HatchWaitAt >= 10
    end
    local lowIndex = self:Flag("IndexFarm", false) and snapshot.IndexSlot and snapshot.IndexSlot <= 2
    if lowIndex then
        local grass = self.Context.Policy.SelectIndexGrass(self.Context.Config.Grasses, state.grass)
        if grass and state.sel ~= grass then return WaitForSetup() end
    end
    if self:Flag("AutoBuddyOptimizer", true) and type(state.team) == "table" then
        local player = self.Context.LocalPlayer
        local attributes = if player.GetAttributes then player:GetAttributes() else {}
        local objective = if lowIndex then "LowIndex" else "Hatch"
        local desired = self.Context.Policy.SelectBuddyTeam(state, self.Context.Config.Buddies or {}, objective, attributes)
        if #desired ~= #state.team then return WaitForSetup() end
        local current = {}
        for _, buddyId in state.team do current[buddyId] = true end
        for _, buddyId in desired do
            if not current[buddyId] then return WaitForSetup() end
        end
    end
    self.HatchWaitSignature = nil
    self.HatchWaitAt = nil
    return true
end

function Runtime:EggStep(snapshot: any)
    local focus = self.QuestFocus
    local questNeedsEgg = self:Flag("AutoQuests", false) and focus
        and (focus.id == "Feed" or focus.id == "Grow" or focus.id == "Place" or focus.id == "Hatch"
            or focus.id == "Rare")
    if not self:Flag("AutoEgg", false) and not self:Flag("IndexFarm", false) and not questNeedsEgg then return end
    local selected = snapshot.SelectedEgg
    if not snapshot.Carry then self.Pending.Place = nil end
    if snapshot.EggId then self.Pending.BuyEgg = nil end
    if not snapshot.EggId then self.Pending.Take = nil; self.Pending.Feed = nil end
    local flags = { SelectedEgg = selected, GrowthTarget = self:Flag("GrowthTarget", 3), IndexSlot = snapshot.IndexSlot,
        AutoHatch = self:Flag("AutoHatch", true),
        IndexMode = self:Flag("IndexFarm", false) }
    local step = self.Context.Policy.EggStep(snapshot, self.Context.Config, flags)
    if not step then return end
    if step.Action == "Hatch" and self:Flag("AutoHatch", true) then
        if not self:HatchPrepared(snapshot) then return end
        self:TryAction("Hatch", tostring(step.EggId), 5, "Hatch", step.EggId)
    elseif step.Action == "Buy" then
        self:TryAction("BuyEgg", tostring(step.EggId), 5, "Egg", { id = step.EggId, slot = 1 })
    elseif step.Action == "Feed" then
        if snapshot.Clippings <= 0 then self:FarmStep(snapshot); return end
        self:IncubatorPrompt(snapshot, "FeedPrompt", "Feed", tostring(snapshot.EggId) .. ":" .. tostring(snapshot.Food))
    elseif step.Action == "Care" then
        if self:Flag("AutoCare", true) then self:CareStep(snapshot, step.Task) end
    elseif step.Action == "Take" then
        self:IncubatorPrompt(snapshot, "TakePrompt", "Take", tostring(snapshot.EggId) .. ":" .. tostring(snapshot.Food))
    elseif step.Action == "Place" then
        self:PlaceEgg(snapshot)
    end
end

function Runtime:QuestStep(snapshot: any)
    local quests = self:Decode(self.Context.LocalPlayer:GetAttribute("Quests"))
    if #quests == 0 then self.QuestFocus = nil; return end
    if self:Flag("AutoClaimQuests", false) or self:Flag("AutoQuests", false) then
        for index, quest in quests do
            if type(quest) == "table" and (tonumber(quest.n) or 0) >= (tonumber(quest.goal) or math.huge) then
                self:TryAction("Quest" .. index, tostring(quest.id) .. ":" .. tostring(quest.goal), 2, "Quest", index)
            end
        end
    end
    local boxes = self.State and self.State.boxes
    local spendBox = if type(self.Context.Policy.SelectSpendBox) == "function"
        then self.Context.Policy.SelectSpendBox(boxes, snapshot.Cash) else nil
    self.QuestFocus = self.Context.Policy.SelectQuest(quests, self.Context.Config,
        self.Context.LocalPlayer:GetAttribute("PetIncome"), {
            MovementQuests = self:Flag("MovementQuests", false),
            ExcludeGrassKind = self:Flag("IndexFarm", false) and snapshot.IndexSlot ~= nil and snapshot.IndexSlot <= 2,
            SpendPossible = spendBox ~= nil,
        })
    if self:Flag("AutoQuests", false) and self.QuestFocus and self.QuestFocus.id == "Spend" and spendBox then
        local signature = table.concat({ tostring(self.QuestFocus.goal), tostring(self.QuestFocus.n),
            tostring(spendBox), tostring(boxes[spendBox]) }, ":")
        self:TryAction("SpendBox", signature, 10, "BuddyBox", spendBox)
    end
    if self:Flag("AutoQuests", false) and self.QuestFocus and self.QuestFocus.id == "Spin" then
        local nextSpin = self.Context.LocalPlayer:GetAttribute("NextSpin") or 0
        if nextSpin <= snapshot.Now then self:TryAction("Spin", tostring(nextSpin), 5, "Wheel") end
    end
    if self:Flag("AutoQuests", false) and self.QuestFocus and self.QuestFocus.id == "Kind" and self.QuestFocus.g then
        local current = self.State and self.State.sel
        if current ~= self.QuestFocus.g then
            self:TryAction("QuestGrass", tostring(self.QuestFocus.g), 3, "Grass", self.QuestFocus.g)
        end
    end
    if self:Flag("AutoQuests", false) and self:Flag("MovementQuests", false) and self.QuestFocus then
        self:MovementQuestStep(snapshot)
    end
end

function Runtime:MovementQuestStep(snapshot: any)
    local focus = self.QuestFocus
    if not focus or self:Flag("Movement", "Auto") == "Remote Only" then return end
    local signature = tostring(focus.id) .. ":" .. tostring(focus.n)
    if focus.id == "Visit" then
        if not self:CanAttempt("Visit", signature, os.clock(), 3) then return end
        local choices = {}
        for _, info in self.Context.PlotData:GetChildren() do
            local ownerId = info:GetAttribute("OwnerId")
            if ownerId and ownerId ~= self.Context.LocalPlayer.UserId then
                local model = self.Context.Plots:FindFirstChild(info.Name)
                if model and model:GetAttribute("Origin") then table.insert(choices, model) end
            end
        end
        if #choices == 0 then return end
        self.VisitCursor = ((self.VisitCursor or 0) % #choices) + 1
        local origin = choices[self.VisitCursor]:GetAttribute("Origin")
        local target = origin * self.Context.Config.Spawn
        if self:AtPosition(CFrame.new(target), true, function() task.wait(0.7) end) then
            self:MarkAttempt("Visit", signature, os.clock())
        end
    elseif focus.id == "Ride" or focus.id == "Run" then
        local belt = nil
        if focus.id == "Ride" then
            local map = self.Context.Workspace:FindFirstChild("Map")
            local walkway = map and map:FindFirstChild("Walkway")
            belt = walkway and walkway:FindFirstChild("East")
        elseif self.Context.Config.Treadmill and self.Context.Config.Treadmill.on then
            local model = snapshot.Model
            local treadmill = model and model:FindFirstChild("Treadmill")
            belt = treadmill and treadmill:FindFirstChild("Belt")
        end
        if not belt or not self:CanAttempt(focus.id, signature, os.clock(), 4) then return end
        local target = CFrame.new(belt.Position + Vector3.new(0, 4, 0))
        if self:AtPosition(target, true, function() task.wait(4) end) then
            self:MarkAttempt(focus.id, signature, os.clock())
        end
    elseif focus.id == "Boss" then
        local root = self.Context.Remotes.Root
        if root and root:GetAttribute("EventKind") == "Boss" then
            self:TryAction("BossEnter", "Boss", 5, "Boss")
            self:UseTool("Mow", "BossHit", tostring(focus.n), nil)
        end
    end
end

function Runtime:ClaimIndexSets()
    if not self:Flag("AutoClaimIndex", false) or not self.State then return end
    local config = self.Context.Config
    local index, sets = self.State.index or {}, self.State.sets or {}
    for _, egg in config.Eggs do
        if not egg.hidden then
            local found = config.SetFound(egg, index)
            for _, reward in config.SetRewards(egg) do
                if found >= reward.need and not sets[reward.key] then
                    self:TryAction("Set" .. reward.key, tostring(found), 3, "ClaimSet", reward.key)
                    return
                end
            end
        end
    end
end

function Runtime:BuddyStep(snapshot: any)
    if not self:Flag("AutoBuddyOptimizer", true) or not self.State or type(self.State.team) ~= "table" then return end
    if not (self:Flag("AutoFarm", false) or self:Flag("AutoEgg", false)
        or self:Flag("IndexFarm", false) or self:Flag("AutoQuests", false)) then return end
    local activeHatch = snapshot.EggId ~= nil or snapshot.Carry ~= nil or snapshot.ReadyEggId ~= nil
    local step = if activeHatch and type(self.Context.Policy.EggStep) == "function" then
        self.Context.Policy.EggStep(snapshot, self.Context.Config, {
            SelectedEgg = snapshot.SelectedEgg, GrowthTarget = self:Flag("GrowthTarget", 3),
            IndexSlot = snapshot.IndexSlot, IndexMode = self:Flag("IndexFarm", false),
            AutoHatch = self:Flag("AutoHatch", true),
        }) else nil
    local careObjective = if self:Flag("AutoCare", true) and step and step.Action == "Care"
        then if step.Task == "crack" then "CareCrack" elseif step.Task == "water" then "CareWater" else nil
        else nil
    local objective = if careObjective then careObjective
        elseif activeHatch and self:Flag("IndexFarm", false)
        and snapshot.IndexSlot and snapshot.IndexSlot <= 2 then "LowIndex"
        elseif activeHatch then "Hatch" else "Farm"
    local player = self.Context.LocalPlayer
    local attributes = if player.GetAttributes then player:GetAttributes() else {}
    local desired = self.Context.Policy.SelectBuddyTeam(self.State, self.Context.Config.Buddies or {}, objective, attributes)
    local target = {}
    local current = {}
    for _, buddyId in desired do target[buddyId] = true end
    for _, buddyId in self.State.team do current[buddyId] = true end
    local signature = objective .. ":" .. table.concat(self.State.team, ",")
    for _, buddyId in self.State.team do
        if not target[buddyId] then
            self:TryAction("BuddyTeam", signature, -1, "BuddyEquip", buddyId)
            return
        end
    end
    if #self.State.team >= (tonumber((self.Context.Config.Buddies or {}).Slots) or 3) then return end
    for _, buddyId in desired do
        if not current[buddyId] then
            self:TryAction("BuddyTeam", signature, -1, "BuddyEquip", buddyId)
            return
        end
    end
end

function Runtime:IndexGrassStep(snapshot: any)
    if not self:Flag("IndexFarm", false) or not snapshot.IndexSlot or snapshot.IndexSlot > 2 or not self.State then return end
    local desired = self.Context.Policy.SelectIndexGrass(self.Context.Config.Grasses, self.State.grass)
    if desired and self.State.sel ~= desired then
        self:TryAction("IndexGrass", tostring(self.State.sel) .. ":" .. desired, -1, "Grass", desired)
    end
end

function Runtime:PetStep(snapshot: any)
    local pets = self:Decode(snapshot.Info:GetAttribute("Pets"))
    if self.State and type(self.State.pets) == "table" then pets = self.State.pets end
    if self:Flag("AutoMerge", false) or (self:Flag("AutoQuests", false) and self.QuestFocus and self.QuestFocus.id == "Merge") then
        local keys = self.Context.Policy.MergeKeys(pets, self.Context.Config)
        if keys[1] then
            self:TryAction("Merge", keys[1] .. ":" .. tostring(#pets), 2, "Merge", keys[1])
        end
    end
    if self:Flag("AutoEquipBest", true) then
        local equipped = self.State and self.State.eq or {}
        local signature = tostring(#pets) .. ":" .. tostring(#equipped)
        self:TryAction("EquipBest", signature, 5, "EquipBest")
    end
    if self:Flag("AutoBuddyBest", false) and not self:Flag("AutoBuddyOptimizer", true) then
        self:TryAction("BuddyBest", tostring(self.State and self.State.rebirths or 0), 20, "BuddyBest")
    end
end

function Runtime:ClaimMedals()
    if not self:Flag("AutoMedals", false) or not self.State then return end
    for _, medal in self.Context.Config.Medals do
        local earned, claimed = self.Context.Config.MedalState(medal, self.State)
        if earned > claimed then
            self:TryAction("Medal" .. medal.id, tostring(earned) .. ":" .. tostring(claimed), 3, "Medal", medal.id)
            return
        end
    end
end

function Runtime:BuyStep(snapshot: any)
    if not self.State then return end
    local config = self.Context.Config
    if self:Flag("AutoBuyTools", false) then
        local scythe = tonumber(self.State.scythe) or 1
        local nextScythe = config.Scythes[scythe + 1]
        if nextScythe and nextScythe.price <= snapshot.Cash then
            self:TryAction("ScytheMax", tostring(scythe), 2, "ScytheMax")
        end
        local can = tonumber(self.State.can) or 1
        local nextCan = config.Cans[can + 1]
        if nextCan and nextCan.price <= snapshot.Cash then
            self:TryAction("CanMax", tostring(can), 2, "CanMax")
        end
    end
    if self:Flag("AutoBuyGrass", false) then
        local owned = self.State.grass or {}
        for _, grass in config.Grasses do
            if not owned[grass.id] and grass.price <= snapshot.Cash then
                self:TryAction("BuyGrass", grass.id, 2, "Grass", grass.id)
                break
            end
        end
    end
    if self:Flag("AutoBuyField", false) and snapshot.Model then
        local field = snapshot.Model:FindFirstChild("FieldButton")
        local cap = field and field:FindFirstChild("Cap")
        local click = cap and cap:FindFirstChildOfClass("ClickDetector")
        local soil = snapshot.Info:GetAttribute("Soil") or 0
        local nextField = self.Context.Policy.NextField(config.Fields, soil, snapshot.Cash)
        if click and nextField and self:CanAttempt("Field", tostring(soil), os.clock(), 3) then
            local function activate()
                local result = self.Context.Remotes:TriggerClick(click, self.Context.Environment)
                if result.Success then self:MarkAttempt("Field", tostring(soil), os.clock())
                else self:NotifyError(result.Message) end
            end
            if cap.IsA and cap:IsA("BasePart") then
                local target = CFrame.new(cap.Position + Vector3.new(0, 5, 0))
                self:AtPosition(target, true, activate)
            else
                activate()
            end
        end
    end
end

function Runtime:RebirthStep(snapshot: any)
    if not self.State then return end
    local state = { cash = snapshot.Cash, rebirths = self.State.rebirths or 0 }
    local flags = { AutoRebirth = self:Flag("AutoRebirth", false), RebirthReserve = self:Flag("RebirthReserve", 0) }
    if self.Context.Policy.ShouldRebirth(state, self.Context.Config, flags) then
        self:TryAction("Rebirth", tostring(state.rebirths), 4, "Rebirth")
    end
end

function Runtime:AfkStep()
    local enabled = self:Flag("ForceAfk", false)
    if self.Context.Afk then
        local guarded = self.Context.Afk:SetEnabled(enabled)
        if enabled and not guarded then self.Status ..= "; AFK input guard unavailable" end
    end
    if not enabled then return end
    if self.Context.LocalPlayer:GetAttribute("Afk") ~= true then
        self:TryAction("Afk", "true", 1, "Afk", true)
    end
end

function Runtime:Tick()
    if not self.Running or self.RouteBusy then return end
    self.CareActive = false
    self:BindState()
    local snapshot = self:GetSnapshot()
    if not snapshot then self.Status = "Waiting for owned plot"; return end
    self.Status = if self.State then "Active" else "Active; index waits for State"
    self:AfkStep()
    self:QuestStep(snapshot)
    self:IndexGrassStep(snapshot)
    self:BuddyStep(snapshot)
    if self.Context.Reach then self.Context.Reach:Apply(snapshot.Model, nil) end
    self:EggStep(snapshot)
    if not self.CareActive then self:FarmStep(snapshot) end
    self:PetStep(snapshot)
    self:ClaimIndexSets()
    self:ClaimMedals()
    self:BuyStep(snapshot)
    self:RebirthStep(snapshot)
end

function Runtime:TickInterval(): number
    return if self.CareActive then 0.06 else 0.18
end

function Runtime:BindState()
    if self.StateConnection then return end
    local remotes = self.Context.Remotes
    local connection = remotes:ConnectState(function(state)
        if type(state) == "table" then self.State = state end
    end)
    if not connection then return end
    self.StateConnection = connection
    table.insert(self.Connections, connection)
    remotes:FireAction("Medals")
end

function Runtime:Start()
    if self.Running then return end
    self.Running = true
    self:BindState()
    task.spawn(function()
        while self.Running do
            local ok, err = pcall(self.Tick, self)
            if not ok then self:NotifyError(tostring(err)) end
            task.wait(self:TickInterval())
        end
    end)
end

function Runtime:Stop()
    self.Generation += 1
    self:CancelRoute()
    for _, name in { "AutoFarm", "AutoEgg", "IndexFarm", "AutoQuests", "AutoClaimQuests", "MovementQuests", "AutoMerge", "AutoEquipBest", "AutoBuddyBest", "AutoBuddyOptimizer", "AutoMedals", "AutoClaimIndex", "AutoBuyTools", "AutoBuyGrass", "AutoBuyField", "AutoRebirth", "ForceAfk", "ExpandLocalReach" } do
        if self.Context.Flags then self.Context.Flags:Set(PREFIX .. name, false) end
    end
    table.clear(self.Pending)
    table.clear(self.Fallback)
    table.clear(self.FieldStalls)
    table.clear(self.CareLastUseAt)
    self.LastToolUseAt = nil
    self.LastToolKind = nil
    self.HatchWaitSignature = nil
    self.HatchWaitAt = nil
    if self.Context.Afk then self.Context.Afk:SetEnabled(false) end
    if self.Context.Reach then self.Context.Reach:Restore() end
    self.Context.Remotes:FireAction("Afk", false)
end

function Runtime:Destroy()
    self.Running = false
    self.Generation += 1
    self:CancelRoute()
    if self.Context.Afk then self.Context.Afk:SetEnabled(false) end
    if self:Flag("ForceAfk", false) and self.Context.Remotes then
        self.Context.Remotes:FireAction("Afk", false)
    end
    for _, connection in self.Connections do
        pcall(function() connection:Disconnect() end)
    end
    self.StateConnection = nil
    table.clear(self.Connections)
    table.clear(self.Pending)
    table.clear(self.Fallback)
    table.clear(self.FieldStalls)
end

return Runtime
