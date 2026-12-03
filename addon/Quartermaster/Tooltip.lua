-- Quartermaster: "Planned by ..." lines on item tooltips.

local _, QM = ...
local Tooltip = QM:RegisterModule("Tooltip", {})

local GOLD = { 0.83, 0.63, 0.09 }

-- Lines for an item, for any tooltip (and for tests).
function Tooltip:Lines(itemID)
    local out = {}
    if not itemID or not QM.db.settings.tooltip then return out end
    for _, w in ipairs(QM.Wishlist:WhoWants(itemID)) do
        if w.key ~= QM.me or QM.db.settings.tooltipSelf then
            local who = w.key == QM.me and "You" or QM:ColoredName(w.key)
            local rank = w.rank == 1 and "" or (", alternative " .. (w.rank - 1))
            local status = QM.Wishlist:Status(w.key, itemID)
            local have = (status == "equipped" or status == "bags" or status == "bank") and " (have it)" or ""
            -- Name the plan when the character has more than one.
            local plan = #QM.Plans:List(w.key) > 1 and (" (" .. w.plan .. ")") or ""
            out[#out + 1] = string.format("Planned by %s%s: %s%s%s", who, plan, QM.Slots:Name(w.slotID), rank, have)
        end
    end
    return out
end

function Tooltip:OnLogin()
    if not (TooltipDataProcessor and Enum and Enum.TooltipDataType) then return end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip and tooltip ~= _G.ItemRefTooltip and tooltip ~= _G.QuartermasterTooltip then
            return
        end
        local ok, lines = pcall(self.Lines, self, data and data.id)
        if not ok or #lines == 0 then return end
        for _, text in ipairs(lines) do
            tooltip:AddLine("|TInterface\\Icons\\INV_Misc_Note_01:0|t " .. text, GOLD[1], GOLD[2], GOLD[3])
        end
    end)
end
