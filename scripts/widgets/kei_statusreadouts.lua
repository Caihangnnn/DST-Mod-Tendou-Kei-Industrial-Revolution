local Image = require "widgets/image"

local ATLAS = "images/hud/kei_status_details.xml"

local function AddUnderline(badge, style, stock_y)
    local number = badge.num
    if badge.bg and badge.bg.SetTint then
        -- Combined Status still owns the background's hitbox and show/hide logic.
        badge.bg:SetTint(1, 1, 1, 0)
    elseif stock_y and number:GetPosition().y == 0 then
        -- The stock badge centres its number on the icon.
        number:SetPosition(0, stock_y)
    end

    local line = number:AddChild(Image(ATLAS, "underline_" .. style .. ".tex"))
    line:SetSize(36, 6.75)
    line:SetClickable(false)

    local last_height
    local function Align(value)
        if value == nil or value == "" then
            line:Hide()
            return
        end
        -- NUMBERFONT has different ink bounds for digits, slashes and degree signs.
        -- Use a steady baseline for one row and the laid-out height for stacked text.
        local height = number:GetSize()
        if type(value) == "string" and value:find("\n", 1, true) then
            local _, region_height = number:GetRegionSize()
            height = region_height
        end
        if height ~= last_height then
            line:SetPosition(0, -height / 2 - 1)
            last_height = height
        end
        if not line.shown then line:Show() end
    end
    local set_string = number.SetString
    function number:SetString(value, ...)
        set_string(self, value, ...)
        Align(value)
    end
    Align(number:GetString())
end

local function AttachVital(badge, style)
    AddUnderline(badge, style, -43)
    if badge.maxnum ~= nil then
        -- Combined Status adds a second text over the artwork on mouse focus.
        local on_gain_focus = badge.OnGainFocus
        function badge:OnGainFocus(...)
            on_gain_focus(self, ...)
            if TheFrontEnd.tracking_mouse then self.maxnum:Hide() end
        end
    end
end

local function SpaceStaggeredMeters(status)
    -- In the stock triangular layout the upper readouts share a row with the halo.
    local centre = status.brain:GetPosition()
    -- The stock side panel is only 80 units from the right edge. Leave room
    -- for the pulse trace after spreading the upper badges to +/-60.
    local anchor = status:GetPosition()
    local heart = status.heart:GetPosition()
    if anchor.x == 0 and anchor.y == -110 and heart.x - centre.x == 40
        and heart.y - centre.y == 60 then
        status:SetPosition(-22, anchor.y)
    end
    for _, badge in ipairs({ status.stomach, status.heart }) do
        local pos = badge:GetPosition()
        local dx = pos.x - centre.x
        if math.abs(dx) == 40 and pos.y - centre.y == 60 then
            badge:SetPosition(centre.x + 1.5 * dx, pos.y)
        end
    end
    local wet = status.moisturemeter:GetPosition()
    if wet.x == centre.x and centre.y - wet.y == 75 then
        status.moisturemeter:SetPosition(wet.x, centre.y - 90)
    end
end

return function(status)
    SpaceStaggeredMeters(status)
    AttachVital(status.stomach, "energy")
    AttachVital(status.brain, "mind")
    AttachVital(status.heart, "life")
    AddUnderline(status.moisturemeter, "moisture", -39)

    -- These optional readouts share their row with a portrait or weather icon.
    for field, style in pairs({
        temperature = "temperature", worldtemp = "weather",
        naughtiness = "naughtiness", boatmeter = "weather",
    }) do
        local badge = status[field]
        if badge and badge.num and badge.bg and badge.bg.SetTint then
            AddUnderline(badge, style)
        end
    end
end
