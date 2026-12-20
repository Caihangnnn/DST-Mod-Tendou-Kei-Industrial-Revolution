local Widget = require("widgets/widget")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")

local ATLAS = "images/hud/kei_container_skin.xml"
local CAP_HEIGHT = 14

local ContainerFrame = Class(Widget, function(self, shape)
    Widget._ctor(self, "KeiContainerFrame")
    self:SetClickable(false)
    local function art(name)
        local image = self:AddChild(Image(ATLAS, name .. ".tex"))
        image:SetClickable(false)
        return image
    end
    self.middle = art(shape .. "_mid")
    self.top = art(shape .. "_top")
    self.bottom = art(shape .. "_bottom")
end)

ContainerFrame.atlas = ATLAS

function ContainerFrame.StyleSlot(slot, image)
    local bg = slot.bgimage
    local w, h = bg:GetSize() -- dimensions of the engine's inv_slot.tex
    bg:SetTexture(ATLAS, image .. ".tex")
    bg:SetSize(w, h)
end

function ContainerFrame.SetProtocolSlotTexture(image, state)
    local w, h = image:GetSize()
    local name = "kei_protocol_slot_" .. state
    image:SetTexture("images/hud/" .. name .. ".xml", name .. ".tex")
    image:SetSize(w, h)
end

-- Proportions of the reference buttons relative to a vanilla inventory well.
local button_sizes = {
    prev = { 42, 62 }, next = { 42, 62 }, swap = { 99, 51 },
}

function ContainerFrame:SetBounds(width, bottom, top)
    self.top:SetSize(width, CAP_HEIGHT)
    self.bottom:SetSize(width, CAP_HEIGHT)
    self.middle:SetSize(width, top - bottom - 2 * CAP_HEIGHT + 1)
    self.top:SetPosition(0, top - CAP_HEIGHT * .5)
    self.bottom:SetPosition(0, bottom + CAP_HEIGHT * .5)
    self.middle:SetPosition(0, (top + bottom) * .5)
end

function ContainerFrame.SetButton(button, name)
    button.scale_on_focus = false
    button:SetTextures(ATLAS, name .. ".tex", name .. "_over.tex", name .. "_off.tex",
        name .. "_over.tex", nil, { 1, 1 }, { 0, 0 })
    local size = button_sizes[name]
    if size then button:ForceImageSize(size[1], size[2]) end
end

function ContainerFrame.Button(name)
    local button = ImageButton(ATLAS, name .. ".tex", name .. "_over.tex", name .. "_off.tex",
        name .. "_over.tex", nil, { 1, 1 }, { 0, 0 })
    button.scale_on_focus = false
    local size = button_sizes[name]
    if size then button:ForceImageSize(size[1], size[2]) end
    return button
end

return ContainerFrame
