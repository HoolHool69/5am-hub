--!strict

-- Keeps uncertain writes pending. A caller may finish waiting without the
-- server finishing processing; retrying that mutation would be a second write.
local Transactions = {}
Transactions.__index = Transactions

function Transactions.new(): any
    return setmetatable({ Pending = nil, Serial = 0, Confirmed = 0, Rejected = 0 }, Transactions)
end

function Transactions:Begin(kind: string, details: any): any?
    if self.Pending then return nil end
    self.Serial += 1
    local operation = {
        Id = self.Serial,
        Kind = kind,
        Details = details,
        Unknown = false,
        Done = false,
        Success = false,
    }
    self.Pending = operation
    return operation
end

function Transactions:Timeout(operation: any)
    if self.Pending == operation then operation.Unknown = true end
end

function Transactions:Resolve(operation: any, success: boolean): boolean
    if self.Pending ~= operation then return false end
    operation.Done = true
    operation.Success = success
    operation.Unknown = false
    self.Pending = nil
    if success then self.Confirmed += 1 else self.Rejected += 1 end
    return true
end

return Transactions
