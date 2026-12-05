local ns = WorthPreparing

-- community credits. page = an Options section key (shows a heart there), optional.
-- shown as "<what> <kind> by <who>"
ns.CREDITS = {
	{ kind = "suggested", what = "Hiding dungeons", who = "Reddit user /u/ffball", page = "list", version = "0.4" },
	{ kind = "suggested", what = "Opening quests in your quest log", who = "Reddit user /u/ThoughtShes18", version = "0.5" },
}

function ns.CreditText(credit)
	return credit.what .. " " .. credit.kind .. " by " .. credit.who .. "."
end

-- name on its own line: wrapping breaks on "/" and would split "/u/name"
function ns.CreditTextTwoLine(credit)
	local line = credit.what .. " " .. credit.kind .. " by\n" .. ns.ColorText(credit.who, { ns.Skin.AccentColor() })
	if credit.version then
		line = line .. "  |cff888888(v" .. credit.version .. ")|r"
	end
	return line
end

function ns.GetCreditsForPage(page)
	local list = {}
	for _, credit in ipairs(ns.CREDITS) do
		if credit.page == page then
			list[#list + 1] = credit
		end
	end
	return list
end
