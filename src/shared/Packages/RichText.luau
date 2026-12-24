--!strict
--[[
	RichText

	Helpers for RichText labels: text made safe to put in one, and text in a
	colour.
]]

local RichText = {}

-- `text` with the characters rich text reads as tags spelled out.
function RichText.Escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- `text` (escaped) in `color`.
function RichText.Colored(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}">{RichText.Escape(text)}</font>`
end

return RichText
