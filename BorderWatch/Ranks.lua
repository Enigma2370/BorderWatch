-- Border Watch: rank ladder and promotion requirements.
-- This is the file to edit when your rules change. Rank names must match
-- your in-game guild rank names exactly.
--
-- Requirement types:
--   joined - days since joining the guild ("Joined on"; tracked automatically when possible)
--   days   - days spent at the current rank (the tracker starts counting when it sees the rank)
--   events - guild events attended since reaching the current rank
--   streak - most recent guild events attended in a row
--   check  - an officer ticks it off by hand (Discord, votes, ...)
--
-- The promotion RP events (Oath of the Frontier, The Hidden Path, Trial of
-- the Ancestors, The Unbroken Line, Trial of Command & Oath of Command) are
-- where the promotion is given, so they aren't listed as requirements.
-- "Willing to moderate, enforce rules fairly and help run events" (for
-- Centurion) is a real requirement, but not one to tick off on a list, so
-- it's only on the Ranks Info page.
local _, BW = ...

BW.RankConfig = {
    -- Members at these ranks can approve bank requests and edit promotion progress.
    officerRanks = { "Warlord", "High Centurion", "Centurion" },

    -- Strikes (Officers tab). Rule numbers refer to the numbered lines on the
    -- Guild Rules page; only these can be picked as the reason for a strike.
    -- (5 Guild chat is OOC, 6 Bank access, 7 Inactivity are policies, not
    -- rules you can break.)
    strikeLimit = 3,
    strikeRules = { 1, 2, 3, 4 },

    ladder = {
        ["Grunt"] = {
            next = { "Scout", "Mystic", "Raider" },
            reqs = {
                { type = "joined", days = 7, label = "1 week of guild membership" },
                { type = "check", key = "discord", label = "Joined the guild Discord" },
                { type = "events", count = 1, label = "Attend any guild event" },
            },
        },
        ["Scout"] = {
            next = { "Pathfinder" },
            reqs = {
                { type = "days", days = 21, label = "3 weeks active as Scout" },
                { type = "events", count = 4, label = "Attended at least 4 guild events" },
            },
        },
        ["Mystic"] = {
            next = { "Champion" },
            reqs = {
                { type = "days", days = 21, label = "3 weeks active as Mystic" },
                { type = "events", count = 4, label = "Attended at least 4 guild events" },
            },
        },
        ["Raider"] = {
            next = { "Legionnaire" },
            reqs = {
                { type = "days", days = 21, label = "3 weeks active as Raider" },
                { type = "events", count = 4, label = "Attended at least 4 guild events" },
            },
        },
    },

    -- Which core rank fits each class (used to suggest a path for Grunts).
    -- Classes with more than one option are left for the member to choose.
    classPaths = {
        HUNTER = "Scout", ROGUE = "Scout",
        MAGE = "Mystic", PRIEST = "Mystic", WARLOCK = "Mystic",
        WARRIOR = "Raider",
        SHAMAN = "Scout / Mystic", DRUID = "Scout / Mystic / Raider", PALADIN = "Mystic / Raider",
    },
}

-- The three specialist ranks share the same path to Centurion.
local toCenturion = {
    next = { "Centurion" },
    reqs = {
        { type = "days", days = 30, label = "1 month active at this rank" },
        { type = "streak", count = 4, label = "Attended 4 consecutive guild events" },
        { type = "check", key = "council_vote", label = "Passed a unanimous Centurion council vote" },
    },
}
for _, rank in ipairs({ "Pathfinder", "Champion", "Legionnaire" }) do
    BW.RankConfig.ladder[rank] = toCenturion
end
