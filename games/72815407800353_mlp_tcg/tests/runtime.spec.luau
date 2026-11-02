--!strict
-- Executed in Studio by injecting the real package modules. The fake transport
-- models only the boundary; inventory decisions and the runtime are production code.
return function(Runtime: any, Remotes: any)
    local counts = { ["1"] = 3, ["2"] = 4 }
    local coinBalance = 200
    local listeners = {}
    local sends = {}
    local disconnected = 0
    local flags = { MLPTCGSellRarities = { "R", "SR" }, MLPTCGKeepCopies = 1, MLPTCGProtectFavorites = true }
    local player = {
        GetAttribute = function(_self: any, name: string) return if name == "Coins" then coinBalance else nil end,
        FindFirstChildOfClass = function() return nil end,
    }
    local transport = {
        Connect = function(_self: any, name: string, callback: any)
            listeners[name] = callback
            return { Disconnect = function() disconnected += 1 end }
        end,
        Invoke = function(_self: any, name: string, action: any)
            if name == "GetCollection" then
                return { Success = true, Value = { cards = table.clone(counts), favorites = { ["2"] = true }, coins = coinBalance } }
            end
            if name == "DailyRewards" and action == "Get" then
                return { Success = true, Value = { ok = true, claimedToday = true } }
            end
            if name == "GetDeskDisplay" then return { Success = true, Value = 0 } end
            error("Unexpected invoke " .. name)
        end,
        Fire = function(_self: any, name: string, id: any)
            table.insert(sends, { Name = name, Id = id })
            if name == "SellDuplicate" then
                assert(id == 1, "Favorite card must not be sold")
                counts[tostring(id)] -= 1
                coinBalance += 5
                listeners.SellDuplicateResult(true, "Sold")
            end
            return { Success = true }
        end,
    }
    local runtime = Runtime.new({
        Remotes = transport,
        LocalPlayer = player,
        Flags = { Get = function(_self: any, name: string) return flags[name] end, Set = function(_self: any, name: string, value: any) flags[name] = value end },
        Environment = {}, Notify = function() end,
    })
    runtime.Catalog = { [1] = { Id = 1, Name = "Test", Rarity = "R", Series = "Moon02" }, [2] = { Id = 2, Name = "Favorite", Rarity = "SR", Series = "Moon03" } }
    local sold = runtime:Execute("Sell", function() return runtime:SellPass() end)
    assert(sold.Success and counts["1"] == 1 and counts["2"] == 4, "Sale pass must retain the last copy and favorites")
    assert(#sends == 2 and runtime.Stats.Sales == 2, "Exactly two confirmed copies should be sold")
    local daily = runtime:ClaimRewards("DailyRewards")
    assert(daily.Success and #sends == 2, "Already-claimed daily rewards must not be submitted again")
    runtime.TradeActive = true
    local duringTrade = runtime:Execute("Sell", function() error("Trade lock was ignored") end)
    assert(duringTrade.Code == "TRADE_ACTIVE", "Active trade must suspend economy writes")
    runtime.TradeActive = false
    runtime.Busy = true
    assert(runtime:Execute("Buy", function() error("Overlap") end).Code == "BUSY", "Manual operation must not overlap automation")
    runtime.Busy = false
    flags.MLPTCGAutoBuy = true
    flags.MLPTCGStopRarities = { "ZR" }
    runtime:CheckTarget({ { id = 4, rarity = "ZR", name = "Target" } })
    assert(flags.MLPTCGAutoBuy == false, "A selected target rarity must stop auto-buy")
    local savedInvoke = transport.Invoke
    local gradingAction = nil
    transport.Invoke = function(_self: any, name: string, action: any, id: any)
        if name == "Grading" and action == "Get" then
            return { Success = true, Value = { ok = true, cards = table.clone(counts), favorites = { ["2"] = true }, data = { fees = { R = 5, SR = 10 }, pending = {}, graded = { { uid = "keep-favorite", cardId = 2, grade = 2 } } } } }
        end
        if name == "Grading" then gradingAction = { Action = action, Id = id }; return { Success = true, Value = { ok = true } } end
        return savedInvoke(_self, name, action)
    end
    flags.MLPTCGSellGraded = true
    flags.MLPTCGGradeRarities = { "SR" }
    runtime.DisplayId = 2
    runtime:GradingPass()
    assert(gradingAction == nil, "Favorite/display cards must remain protected in grading")
    runtime.DisplayId = 1
    transport.Invoke = function(_self: any, name: string, action: any, id: any)
        if name == "GetDeskDisplay" then return { Success = true, Value = 1 } end
        if name == "Grading" and action == "Get" then
            return { Success = true, Value = { ok = true, cards = { ["2"] = 4 }, data = { fees = { SR = 10 }, pending = {}, graded = { { uid = "desk", cardId = 1, grade = 1 } } } } }
        end
        if name == "Grading" then gradingAction = { Action = action, Id = id }; return { Success = true, Value = { ok = true } } end
        return savedInvoke(_self, name, action)
    end
    flags.MLPTCGGradeRarities = { "R", "SR" }
    flags.MLPTCGSubmitGrading = true
    runtime:GradingPass()
    assert(gradingAction == nil, "Fresh desk protection and collection favorites must also apply when grading omits favorites")
    transport.Invoke = savedInvoke
    local originalFire = transport.Fire
    counts = { ["1"] = 2, ["2"] = 2 }
    transport.Invoke = function(_self: any, name: string, action: any)
        if name == "GetCollection" then return { Success = true, Value = { cards = table.clone(counts), favorites = {}, coins = coinBalance } } end
        return savedInvoke(_self, name, action)
    end
    transport.Fire = function(_self: any, name: string, id: any)
        if name == "SellDuplicate" then
            assert(id == 1, "A later sale candidate whose count changed to the keep threshold must not be sent")
            counts["1"] = 1
            counts["2"] = 1
            listeners.SellDuplicateResult(true, "Sold")
            return { Success = true }
        end
        return originalFire(_self, name, id)
    end
    assert(runtime:Execute("Fresh sale", function() return runtime:SellPass() end).Success)
    counts["1"] = 5
    local cancelSends = 0
    transport.Fire = function(_self: any, name: string, id: any)
        if name == "SellDuplicate" then
            cancelSends += 1
            counts[tostring(id)] -= 1
            runtime:StopAutomation()
            listeners.SellDuplicateResult(true, "Sold")
            return { Success = true }
        end
        return originalFire(_self, name, id)
    end
    runtime:Execute("Cancel sale", function() return runtime:SellPass() end)
    assert(cancelSends == 1, "Stop All must cancel every unsent operation in an active batch")
    counts["1"] = 5
    cancelSends = 0
    flags.MLPTCGAutoSell = true
    transport.Fire = function(_self: any, name: string, id: any)
        if name == "SellDuplicate" then
            cancelSends += 1
            counts[tostring(id)] -= 1
            flags.MLPTCGAutoSell = false
            listeners.SellDuplicateResult(true, "Sold")
            return { Success = true }
        end
        return originalFire(_self, name, id)
    end
    runtime:Execute("Auto sale", function() return runtime:SellPass() end, "AutoSell")
    assert(cancelSends == 1, "Turning AutoSell off must cancel its unsent batch without disabling manual sales")
    transport.Fire = originalFire
    transport.Invoke = savedInvoke
    counts["1"] = 1
    local receipt = runtime.Ledger:Begin("Buy", { Argument = "Moon02" })
    runtime.EventPending = receipt
    runtime:ResolveEvent("Buy", true, { success = true, packId = "Moon03", cards = {} })
    assert(runtime.Ledger.Pending == receipt, "A native purchase of a different pack must not acknowledge the hub purchase")
    runtime.Ledger:Resolve(receipt, false)
    runtime.EventPending = nil
    local unrelatedSale = runtime.Ledger:Begin("Sell", { Argument = 1, Before = 1 })
    runtime.EventPending = unrelatedSale
    runtime:ResolveEvent("Sell", true, nil, "Unrelated receipt")
    task.wait(0.1)
    assert(runtime.Ledger.Pending == unrelatedSale and unrelatedSale.Unknown, "A sale receipt without the expected inventory decrement must retain uncertainty")
    runtime.Ledger:Resolve(unrelatedSale, false)
    runtime.EventPending = nil
    runtime:AuditSnapshot()
    counts["1"] = 2
    local diff = runtime:AuditSnapshot()
    assert(string.find(diff.Message, "1: +1", 1, true), "Snapshot comparison must report actual server count changes")
    local originalInvoke = transport.Invoke
    transport.Invoke = function(_self: any, name: string)
        if name == "GetCollection" then
            listeners.CollectionUpdate({ cards = { ["1"] = 8 }, coins = 240 })
            return { Success = true, Value = { cards = { ["1"] = 2 }, coins = 210 } }
        end
        return { Success = true, Value = nil }
    end
    runtime:Refresh()
    assert(runtime.Snapshot.Cards["1"] == 8, "A collection event received during a read must not be overwritten by its older snapshot")
    local malformed = runtime:Write("Grading", "Submit", 1)
    assert(not malformed.Success and runtime.Ledger.Pending ~= nil, "A malformed write result must hold further writes because its outcome is unknown")
    transport.Invoke = originalInvoke
    runtime:Destroy()
    assert(disconnected == 7, "Unload must disconnect every runtime listener")

    local session = {}
    local context = { Remotes = transport, LocalPlayer = player, Flags = runtime.Context.Flags, Environment = {}, Notify = function() end, Session = session }
    local previous = Runtime.new(context)
    previous.Ledger:Begin("Sell", {})
    previous:Destroy()
    local replacement = Runtime.new(context)
    assert(replacement.Ledger.Pending ~= nil, "Reinitialization must not discard an unresolved write")
    assert(replacement:Execute("Sell", function() error("Orphaned write") end).Code == "REJOIN_REQUIRED")
    replacement:Destroy()

    context.Session = {}
    local scheduled = Runtime.new(context)
    local salesRun, buysRun = 0, 0
    flags.MLPTCGAutoSell = true
    flags.MLPTCGAutoBuy = true
    scheduled.SellPass = function()
        salesRun += 1
        task.wait(1.1)
        return { Success = true }
    end
    scheduled.BuyOnce = function() buysRun += 1; return { Success = true } end
    scheduled:Start()
    task.wait(1.5)
    scheduled:Destroy()
    assert(salesRun >= 1 and buysRun >= 1, "A slow sell pass must not starve auto-buy in the actual scheduler")

    local wrapper = Remotes.new()
    local collection = wrapper:Resolve("GetCollection")
    assert(collection and collection:IsA("RemoteFunction"), "Observed collection path must resolve in the real Studio hierarchy")
    local buying = wrapper:Resolve("BuyPack")
    assert(buying and buying:IsA("RemoteEvent"), "Observed purchase path must resolve")
    local unknown, failure = wrapper:Resolve("InventedDupeEndpoint")
    assert(unknown == nil and failure.Code == "UNKNOWN_REMOTE", "Unregistered remotes must be rejected")
    local nativeStopped = false
    local nativeButton = { Text = "END LIVE", IsA = function() return true end }
    assert(wrapper:StopStream(nativeButton, function() nativeStopped = true; return true end).Success and nativeStopped, "Stopping a native live session must invoke its local cleanup callback")
    assert(wrapper:StopStream(nativeButton, function() return false end).Code == "NATIVE_INPUT_UNAVAILABLE", "Do not pretend server-only stopping cleaned the native state")
    wrapper:Destroy()
    print("PASS Studio runtime integration: sales, fresh protections, cancellation, receipt validation, fairness, reinitialization, snapshots, unload, real remote paths")
end
