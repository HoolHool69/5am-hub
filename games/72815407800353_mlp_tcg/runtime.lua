--!strict

local Policy = require(script.Parent.policy)
local Transactions = require(script.Parent.transactions)
local Catalog = require(script.Parent.catalog)

local Runtime = {}
Runtime.__index = Runtime

local function Failure(code: string, message: string): any
    return { Success = false, Code = code, Message = message }
end

function Runtime.new(context: any): any
    local session = context.Session or {}
    session.Ledger = session.Ledger or Transactions.new()
    local self: any = setmetatable({
        Context = context,
        Snapshot = Policy.Normalize({}),
        SnapshotRevision = 0,
        Catalog = table.clone(Catalog),
        Ledger = session.Ledger,
        RejoinRequired = session.Ledger.Pending ~= nil,
        Epoch = 0,
        Connections = {},
        Destroyed = false,
        Busy = false,
        Dirty = true,
        TradeActive = false,
        StreamActive = false,
        EventPending = nil,
        History = {},
        Stats = { Packs = 0, Sales = 0, Donations = 0, Started = os.clock() },
        LastPack = nil,
        LastAction = "Ready",
        Baseline = nil,
        PackPrices = { Moon02 = 100, Moon03 = 100 },
    }, Runtime)

    local function Listen(name: string, callback: (...any) -> ())
        local connection = context.Remotes:Connect(name, function(...: any)
            if not self.Destroyed then callback(...) end
        end)
        if connection then table.insert(self.Connections, connection) end
    end
    Listen("CollectionUpdate", function(raw: any) self:ApplySnapshot(raw) end)
    Listen("CurrencyUpdate", function(coins: any)
        if type(coins) == "number" then self.Coins = coins end
    end)
    Listen("OpenPack", function(data: any)
        if type(data) ~= "table" then return end
        self.LastPack = data
        self.Dirty = true
        if data.success then
            self.Stats.Packs += 1
            self:LearnCards(data.cards, data.packId)
            self:CheckTarget(data.cards)
        end
        self:ResolveEvent("Buy", data.success == true, data, data.reason)
    end)
    Listen("SellDuplicateResult", function(success: any, message: any)
        self.Dirty = true
        self:ResolveEvent("Sell", success == true, nil, tostring(message or ""))
    end)
    Listen("TradeLobby", function(action: any, data: any)
        if action == "Started" then self.TradeActive = true end
        if action == "Closed" then self.TradeActive = false; self.Dirty = true end
        if action == "Started" or action == "Closed" then self:Record("Trade " .. tostring(action), data) end
    end)
    Listen("StreamCareerUpdate", function(data: any)
        if type(data) ~= "table" then return end
        if data.type == "streamStartResult" then
            self.StreamActive = data.ok == true
            self:ResolveEvent("Stream", data.ok == true, data, data.reason)
        end
        self.Career = data
    end)
    Listen("LivestreamEvent", function(data: any)
        if type(data) == "table" and data.type == "donation" then
            self.Stats.Donations += math.max(0, tonumber(data.amount) or 0)
        end
    end)
    return self
end

function Runtime:Flag(name: string, fallback: any): any
    local value = self.Context.Flags:Get("MLPTCG" .. name)
    return if value == nil then fallback else value
end

function Runtime:Record(action: string, details: any?)
    self.LastAction = action
    table.insert(self.History, { Time = os.clock(), Action = action, Details = details })
    if #self.History > 80 then table.remove(self.History, 1) end
end

function Runtime:LearnCards(cards: any, series: any?)
    if type(cards) ~= "table" then return end
    for _, info in cards do
        if type(info) == "table" then
            local id = tonumber(info.id)
            if id and type(info.rarity) == "string" then
                local previous = self.Catalog[id] or {}
                self.Catalog[id] = {
                    Id = id, Name = info.name or previous.Name or tostring(id),
                    Rarity = info.rarity, Series = series or previous.Series,
                    Code = info.cardCode or previous.Code,
                }
            end
        end
    end
end

function Runtime:ApplySnapshot(raw: any)
    if type(raw) ~= "table" or type(raw.cards) ~= "table" then return end
    self.Snapshot = Policy.Normalize(raw)
    self.SnapshotRevision += 1
    if self.Snapshot.Coins ~= nil then self.Coins = self.Snapshot.Coins end
    self.Dirty = false
    self.SnapshotTime = os.clock()
end

function Runtime:GetCoins(): number?
    local value = self.Context.LocalPlayer:GetAttribute("Coins")
    return if type(value) == "number" then value else self.Coins
end

function Runtime:Read(name: string, ...: any): any
    local args = table.pack(...)
    local completed = false
    local result = nil
    task.spawn(function()
        result = self.Context.Remotes:Invoke(name, table.unpack(args, 1, args.n))
        completed = true
    end)
    local deadline = os.clock() + 10
    while not completed and not self.Destroyed and os.clock() < deadline do task.wait(0.03) end
    return if completed then result else Failure("TIMEOUT", name .. " did not respond.")
end

function Runtime:Refresh(): any
    local revision = self.SnapshotRevision
    local result = self:Read("GetCollection")
    if result.Success and type(result.Value) == "table" and type(result.Value.cards) == "table" then
        if self.SnapshotRevision == revision then self:ApplySnapshot(result.Value) end
        return result
    end
    return if result.Success then Failure("BAD_SNAPSHOT", "GetCollection returned no card counts.") else result
end

function Runtime:WaitOperation(operation: any): any
    local deadline = os.clock() + 10
    while not operation.Done and not self.Destroyed and os.clock() < deadline do task.wait(0.02) end
    if not operation.Done then
        self.Ledger:Timeout(operation)
        self:Record("Waiting for late " .. operation.Kind .. " acknowledgement")
        return Failure("UNCERTAIN", "Server result is unknown. Further economy writes are held until it arrives; rejoin if it never does.")
    end
    return operation.Result or Failure("NO_RESULT", "No transaction result.")
end

function Runtime:ResolveEvent(kind: string, success: boolean, value: any, message: any?)
    local operation = self.EventPending
    if not operation or operation.Kind ~= kind then
        self:Record("Native/unmatched " .. kind .. " result", value)
        return
    end
    if kind == "Buy" and (type(value) ~= "table" or value.packId ~= operation.Details.Argument) then
        self:Record("Unmatched pack receipt", value)
        return
    end
    if operation.ReceiptSeen then
        operation.Ambiguous = true
        self:Record("Additional " .. kind .. " receipt; attribution is uncertain")
        return
    end
    operation.ReceiptSeen = true
    if success and (kind == "Sell" or kind == "Buy") then
        -- These event protocols do not include request IDs. Check observable
        -- inventory changes as well; never equate a stale UI receipt with a write.
        task.spawn(function()
            local refreshed = self:Refresh()
            local valid = refreshed.Success and not operation.Ambiguous
            if kind == "Sell" then
                valid = valid and (self.Snapshot.Cards[tostring(operation.Details.Argument)] or 0) == operation.Details.Before - 1
            else
                local expected = {}
                if type(value.cards) ~= "table" or #value.cards == 0 then valid = false end
                for _, card in (if type(value.cards) == "table" then value.cards else {}) do
                    if type(card) ~= "table" or tonumber(card.id) == nil then valid = false; break end
                    local id = tostring(card.id)
                    expected[id] = (expected[id] or 0) + 1
                end
                for id, count in expected do
                    if (self.Snapshot.Cards[id] or 0) ~= (operation.Details.Cards[id] or 0) + count then valid = false end
                end
            end
            if not valid then
                operation.Result = Failure("UNCERTAIN", "Receipt and inventory do not agree. Further writes are held; rejoin to reconcile.")
                self.Ledger:Timeout(operation)
                operation.Done = true
                self:Record("Uncertain " .. kind .. " receipt", operation.Result)
                return
            end
            self:CompleteEvent(operation, success, value, message)
        end)
        return
    end
    self:CompleteEvent(operation, success, value, message)
end

function Runtime:CompleteEvent(operation: any, success: boolean, value: any, message: any?)
    local kind = operation.Kind
    operation.Result = { Success = success, Value = value, Message = tostring(message or (if success then "Confirmed" else "Rejected")) }
    if self.Ledger:Resolve(operation, success) then
        self.EventPending = nil
        if success and kind == "Sell" then self.Stats.Sales += 1 end
        self:Record(kind .. (if success then " confirmed" else " rejected"), operation.Result)
    end
end

function Runtime:RequestEvent(kind: string, remoteName: string, ...: any): any
    local allowed = self:CanMutate()
    if not allowed.Success then return allowed end
    local args = table.pack(...)
    local operation = self.Ledger:Begin(kind, { Argument = args[1], Before = self.Snapshot.Cards[tostring(args[1])] or 0, Cards = table.clone(self.Snapshot.Cards) })
    if not operation then return Failure("PENDING", "An economy transaction is still pending.") end
    self.EventPending = operation
    local result = self.Context.Remotes:Fire(remoteName, ...)
    if not result.Success then
        operation.Result = result
        self.Ledger:Resolve(operation, false)
        self.EventPending = nil
        return result
    end
    return self:WaitOperation(operation)
end

function Runtime:Write(name: string, ...: any): any
    local allowed = self:CanMutate()
    if not allowed.Success then return allowed end
    local operation = self.Ledger:Begin(name, {})
    if not operation then return Failure("PENDING", "An economy transaction is still pending.") end
    local args = table.pack(...)
    task.spawn(function()
        local result = self.Context.Remotes:Invoke(name, table.unpack(args, 1, args.n))
        local value = result.Value
        if not result.Success or (type(value) ~= "table" and value ~= false) then
            operation.Result = Failure("UNCERTAIN", name .. " returned no structured acknowledgement. Rejoin before further writes.")
            self.Ledger:Timeout(operation)
            operation.Done = true
            self.Dirty = true
            return
        end
        if result.Success and type(value) == "table" and type(value.ok) ~= "boolean" then
            operation.Result = Failure("UNCERTAIN", name .. " returned no success status. Rejoin before further writes.")
            self.Ledger:Timeout(operation)
            operation.Done = true
            self.Dirty = true
            return
        end
        if result.Success and (value == false or (type(value) == "table" and value.ok == false)) then
            result.Success = false
            result.Message = if type(value) == "table" then tostring(value.error or "Rejected") else "Rejected"
        end
        operation.Result = result
        self.Ledger:Resolve(operation, result.Success)
        self.Dirty = true
        self:Record(name .. (if result.Success then " confirmed" else " rejected"), result)
    end)
    return self:WaitOperation(operation)
end

function Runtime:Execute(label: string, callback: () -> any, autoFlag: string?): any
    if self.Destroyed then return Failure("UNLOADED", "Module unloaded.") end
    if self.Busy then return Failure("BUSY", "Another module operation is running.") end
    if self.Ledger.Pending then
        return if self.RejoinRequired then Failure("REJOIN_REQUIRED", "An unresolved write survived module reload. Rejoin before further economy actions.")
            else Failure("PENDING", "Waiting for the previous server acknowledgement.")
    end
    if self.TradeActive then return Failure("TRADE_ACTIVE", "Automation is paused during an active trade.") end
    self.Busy = true
    self.ActiveEpoch = self.Epoch
    self.ActiveAutoFlag = autoFlag
    local ok, result = pcall(callback)
    self.ActiveEpoch = nil
    self.ActiveAutoFlag = nil
    self.Busy = false
    if not ok then
        self:Record(label .. " failed", tostring(result))
        return Failure("ERROR", tostring(result))
    end
    return result or { Success = true, Message = label .. " complete" }
end

function Runtime:CanMutate(): any
    if self.Destroyed then return Failure("UNLOADED", "Module unloaded.") end
    if self.TradeActive then return Failure("TRADE_ACTIVE", "Automation is paused during an active trade.") end
    if self.ActiveEpoch ~= nil and self.ActiveEpoch ~= self.Epoch then return Failure("CANCELLED", "Operation cancelled before sending another request.") end
    if self.ActiveAutoFlag and self:Flag(self.ActiveAutoFlag, false) ~= true then return Failure("CANCELLED", "Automation toggle is off; no further requests will be sent.") end
    return { Success = true }
end

function Runtime:StopAutomation()
    self.Epoch += 1
    for _, key in { "AutoBuy", "AutoSell", "AutoStream", "AutoDaily", "AutoQuests", "AutoAchievements", "AutoGrading" } do
        self.Context.Flags:Set("MLPTCG" .. key, false)
    end
end

function Runtime:RefreshProtection(): any
    local refreshed = self:Refresh()
    if not refreshed.Success then return refreshed end
    local display = self:Read("GetDeskDisplay")
    if not display.Success then return display end
    if display.Value ~= nil and display.Value ~= false and tonumber(display.Value) == nil then
        return Failure("BAD_DISPLAY", "Cannot determine the protected desk card.")
    end
    self.DisplayId = tonumber(display.Value)
    return self:CanMutate()
end

function Runtime:SaleOptions(): any
    local protected = tostring(self:Flag("ProtectedIds", ""))
    if self.DisplayId then protected ..= "," .. tostring(self.DisplayId) end
    return {
        Rarities = self:Flag("SellRarities", { "R", "SR" }),
        Keep = self:Flag("KeepCopies", 1),
        ProtectFavorites = self:Flag("ProtectFavorites", true),
        Protected = protected,
    }
end

function Runtime:SellPass(): any
    local sold = 0
    local maximum = math.max(1, tonumber(self:Flag("SellBatch", 20)) or 20)
    while sold < maximum do
        local refreshed = self:RefreshProtection()
        if not refreshed.Success then return refreshed end
        local plan = Policy.PlanSales(self.Snapshot, self.Catalog, self:SaleOptions())
        if #plan == 0 then break end
        local target = tonumber(self:Flag("SellTarget", 0)) or 0
        local coins = self:GetCoins()
        if target > 0 and coins and coins >= target then break end
        local result = self:RequestEvent("Sell", "SellDuplicate", plan[1].Id)
        if not result.Success then return result end
        sold += 1
    end
    return { Success = true, Message = string.format("Sold %d copies; inventory refreshed.", sold) }
end

function Runtime:GetSelectedPack(): string
    return Policy.PickPack(self.Snapshot, self.Catalog, tostring(self:Flag("PackMode", "Selected")), tostring(self:Flag("Pack", "Moon02")))
end

function Runtime:GetPackPrice(pack: string): number
    return math.max(0, tonumber(self:Flag("PackPrice", self.PackPrices[pack] or 100)) or 100)
end

function Runtime:BuyOnce(): any
    local refreshed = self:Refresh()
    if not refreshed.Success then return refreshed end
    local pack = self:GetSelectedPack()
    local coins = self:GetCoins()
    local reserve = math.max(0, tonumber(self:Flag("CoinReserve", 0)) or 0)
    if not coins then return Failure("NO_BALANCE", "Waiting for the server coin balance.") end
    if coins < self:GetPackPrice(pack) + reserve then return Failure("LOW_BALANCE", "Coin reserve prevents another pack purchase.") end
    if self:IsOpening() then return Failure("OPENING", "Finish the current pack or enable Fast Opening.") end
    local result = self:RequestEvent("Buy", "BuyPack", pack)
    if result.Success then self:Refresh() end
    return result
end

function Runtime:SetStreaming(enabled: boolean): any
    local allowed = self:CanMutate()
    if not allowed.Success then return allowed end
    if enabled == self.StreamActive then return { Success = true, Message = "Streaming state unchanged." } end
    if enabled then
        local coins = self:GetCoins()
        if not coins or not Policy.CanStream(coins, self:GetPackPrice(self:GetSelectedPack()), tonumber(self:Flag("CoinReserve", 0)) or 0) then
            return Failure("STREAM_BUDGET", "Keep 50 coins for streaming plus pack cost and your reserve.")
        end
        return self:RequestEvent("Stream", "StreamControl", true)
    end
    local playerGui = self.Context.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    local gui = if playerGui then playerGui:FindFirstChild("LivestreamGui") else nil
    local button = if gui then gui:FindFirstChild("GoLive", true) else nil
    local result = self.Context.Remotes:StopStream(button, function() return self:Activate(button, "MouseButton1Click") end)
    if result.Success then self.StreamActive = false end
    return result
end

function Runtime:ClaimRewards(kind: string): any
    local state = self:Read(kind, "Get")
    if not state.Success or type(state.Value) ~= "table" then return state end
    local value = state.Value
    if value.ok == false then return Failure("REJECTED", tostring(value.error or "Unavailable")) end
    if kind == "DailyRewards" then
        if value.claimedToday then return { Success = true, Message = "Daily reward already claimed." } end
        return self:Write(kind, "Claim")
    end
    local claimed = 0
    for _, item in value.items or {} do
        local ready = item.claimable == true or item.completed == true
            or (tonumber(item.progress) ~= nil and tonumber(item.goal) ~= nil and tonumber(item.progress) >= tonumber(item.goal))
        if ready and not item.claimed and item.id ~= nil then
            local result = self:Write(kind, "Claim", item.id)
            if not result.Success then return result end
            claimed += 1
        end
    end
    return { Success = true, Message = string.format("Claimed %d %s rewards.", claimed, kind) }
end

function Runtime:GradingPass(): any
    local response = self:Read("Grading", "Get")
    if not response.Success then return response end
    local raw = response.Value
    if type(raw) ~= "table" or type(raw.data) ~= "table" or raw.ok == false then return Failure("GRADING_UNAVAILABLE", "No grading state returned.") end
    local refreshed = self:RefreshProtection()
    if not refreshed.Success then return refreshed end
    local options = self:SaleOptions()
    local protected = Policy.Set(options.Protected)
    for _, job in raw.data.pending or {} do
        if job.uid and tonumber(job.finishAt) and tonumber(job.finishAt) <= os.time() then
            return self:Write("Grading", "Collect", job.uid)
        end
    end
    if self:Flag("SellGraded", false) == true then
        local maximumGrade = tonumber(self:Flag("SellGradeMax", 7)) or 7
        for _, card in raw.data.graded or {} do
            local info = self.Catalog[tonumber(card.cardId)]
            if card.uid and info and Policy.Set(self:Flag("GradeRarities", { "R", "SR" }))[info.Rarity]
                and tonumber(card.grade) and tonumber(card.grade) <= maximumGrade
                and not protected[tostring(card.cardId)]
                and (options.ProtectFavorites == false or not self.Snapshot.Favorites[tostring(card.cardId)])
            then
                return self:Write("Grading", "Sell", card.uid)
            end
        end
    end
    if self:Flag("SubmitGrading", false) == true then
        local snapshot = self.Snapshot
        options.Rarities = self:Flag("GradeRarities", { "R", "SR" })
        local candidates = Policy.PlanSales(snapshot, self.Catalog, options)
        local fees = raw.data.fees or {}
        for _, entry in candidates do
            local fee = tonumber(fees[entry.Info.Rarity])
            local coins = self:GetCoins()
            local maxFee = tonumber(self:Flag("MaxGradeFee", 100)) or 100
            if fee and fee <= maxFee and coins and coins - fee >= (tonumber(self:Flag("CoinReserve", 0)) or 0) then
                return self:Write("Grading", "Submit", entry.Id)
            end
        end
    end
    return { Success = true, Message = "No grading action is due." }
end

function Runtime:CheckTarget(cards: any)
    local targets = Policy.Set(self:Flag("StopRarities", {}))
    local ids = Policy.Set(self:Flag("StopCardIds", ""))
    for _, info in (if type(cards) == "table" then cards else {}) do
        if type(info) == "table" and (targets[info.rarity] or ids[tostring(info.id)]) then
            self.Context.Flags:Set("MLPTCGAutoBuy", false)
            self.Context.Notify("Target Card Pulled", tostring(info.name or info.id) .. " — auto-buy stopped.", 8)
            break
        end
    end
end

function Runtime:IsOpening(): boolean
    local playerGui = self.Context.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    local gui = if playerGui then playerGui:FindFirstChild("PackOpeningGui") or playerGui:FindFirstChild("PackOpening") else nil
    if not gui and playerGui then
        for _, child in playerGui:GetChildren() do
            if child:IsA("ScreenGui") and child:FindFirstChild("ContinueBtn", true) then gui = child; break end
        end
    end
    return gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled
end

function Runtime:Activate(button: any, eventName: string?): boolean
    if not button then return false end
    local signal = button[eventName or "Activated"]
    local fireSignal = self.Context.Environment.firesignal or self.Context.Environment.fire_signal
    if type(fireSignal) == "function" then return pcall(fireSignal, signal) end
    local getConnections = self.Context.Environment.getconnections
    if type(getConnections) == "function" then
        local ok, connections = pcall(getConnections, signal)
        if ok and type(connections) == "table" then
            for _, connection in connections do
                local callback = nil
                pcall(function() callback = connection.Function end)
                if type(callback) == "function" and pcall(callback) then return true end
            end
        end
    end
    return false
end

function Runtime:FinishOpening(): boolean
    local playerGui = self.Context.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return false end
    for _, gui in playerGui:GetChildren() do
        if gui:IsA("ScreenGui") and gui.Enabled then
            local done = gui:FindFirstChild("ContinueBtn", true)
            if done and done:IsA("GuiButton") then
                -- The original callback also destroys the wrapper and restores
                -- camera state. Hiding the GUI alone leaves its input lock alive.
                return self:Activate(done)
            end
        end
    end
    return false
end

function Runtime:AuditSnapshot(): any
    local result = self:Refresh()
    if not result.Success then return result end
    if not self.Baseline then
        self.Baseline = self.Snapshot
        return { Success = true, Message = "Baseline captured from server counts. Repeat after a transaction to compare." }
    end
    local diff = Policy.Diff(self.Baseline, self.Snapshot)
    local lines = {}
    for id, count in diff do table.insert(lines, string.format("%s: %+d", id, count)) end
    table.sort(lines)
    self.Baseline = self.Snapshot
    return { Success = true, Message = if #lines == 0 then "No server inventory quantity changed." else table.concat(lines, "; ") }
end

function Runtime:Summary(): string
    local total, unique = 0, 0
    for _, count in self.Snapshot.Cards do total += count; unique += 1 end
    local pending = self.Ledger.Pending
    return string.format("Coins: %s | Cards: %d (%d unique) | Packs: %d | Sold: %d | Stream donations: %d | %s",
        tostring(self:GetCoins() or "syncing"), total, unique, self.Stats.Packs, self.Stats.Sales,
        self.Stats.Donations, if pending then (if self.RejoinRequired then "Rejoin required: unresolved " else "Awaiting ") .. pending.Kind else self.LastAction)
end

function Runtime:Start()
    local nextRun = { Sell = 0, Buy = 0, Daily = 0, Quests = 0, Achievements = 0, Grading = 0, Stream = 0 }
    local cursor = 1
    task.spawn(function()
        self:Refresh()
        local display = self:Read("GetDeskDisplay")
        if display.Success then self.DisplayId = tonumber(display.Value) end
        local initial = self:GetCoins()
        self.StartingCoins = initial
        while not self.Destroyed do
            if self:Flag("FastOpening", false) == true then self:FinishOpening() end
            if not self.Busy and not self.Ledger.Pending and not self.TradeActive then
                local now = os.clock()
                local jobs = {
                    { "Stream", "AutoStream", 15, function() return self:SetStreaming(true) end },
                    { "Sell", "AutoSell", 1, function() return self:SellPass() end },
                    { "Daily", "AutoDaily", 60, function() return self:ClaimRewards("DailyRewards") end },
                    { "Quests", "AutoQuests", 15, function() return self:ClaimRewards("DailyQuests") end },
                    { "Achievements", "AutoAchievements", 20, function() return self:ClaimRewards("Achievements") end },
                    { "Grading", "AutoGrading", 3, function() return self:GradingPass() end },
                    { "Buy", "AutoBuy", math.max(0.05, tonumber(self:Flag("BuyInterval", 0.25)) or 0.25), function() return self:BuyOnce() end },
                }
                for offset = 0, #jobs - 1 do
                    local index = (cursor + offset - 1) % #jobs + 1
                    local job = jobs[index]
                    if self.Destroyed then break end
                    if self:Flag(job[2], false) == true and now >= nextRun[job[1]] then
                        local result = self:Execute(job[1], job[4], job[2])
                        nextRun[job[1]] = os.clock() + job[3]
                        cursor = index % #jobs + 1
                        if not result.Success then self.LastAction = result.Message or result.Code end
                        break
                    end
                end
            end
            task.wait(0.06)
        end
    end)
end

function Runtime:Destroy()
    self.Epoch += 1
    self.Destroyed = true
    for _, connection in self.Connections do connection:Disconnect() end
    table.clear(self.Connections)
end

return Runtime
