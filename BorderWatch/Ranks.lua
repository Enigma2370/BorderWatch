-- Border Watch: ranks and promotion requirements.
--
-- Officers set these up in the game: Officers > Promotions > Edit ranks.
-- That editor is synced to the whole guild, and can export the setup as
-- text and import someone else's, so any guild can use its own ranks.
-- (RankSetup.lua keeps the live setup; this file only holds the starting
-- point and the strike settings.)
--
-- A guild without a saved setup starts from the example below when its
-- in-game rank names match it (that's <Barrens Border Watch>), and
-- otherwise from its own in-game ranks with no requirements yet.
--
-- Requirement types:
--   joined - days since joining the guild ("Joined on"; tracked automatically when possible)
--   days   - days spent at the current rank (the tracker starts counting when it sees the rank)
--   events - guild events attended since reaching the current rank
--   streak - most recent guild events attended in a row
--   check  - an officer ticks it off by hand (Discord, votes, ...)
local _, BW = ...

-- The live setup (filled in by RankSetup.lua), plus the strike settings.
BW.RankConfig = {
    officerRanks = {},
    ladder = {},
    classPaths = {},

    -- Strikes (Officers > Rulebreakers). Rule numbers refer to the numbered
    -- lines on the Guild Rules page; only these can be picked as the reason
    -- for a strike. (For <Barrens Border Watch>: 5 Guild chat is OOC, 6 Bank
    -- access, 7 Inactivity are policies, not rules you can break.)
    strikeLimit = 3,
    strikeRules = { 1, 2, 3, 4 },
}

-- The example setup: <Barrens Border Watch>'s ranks, highest first.
-- (The promotion RP events and "willing to moderate" aren't requirements
-- to tick off; they're on the Ranks Info page.)
local toCenturion = {
    { type = "days", days = 30, label = "1 month active at this rank" },
    { type = "streak", count = 4, label = "Attended 4 consecutive guild events" },
    { type = "check", key = "council_vote", label = "Passed a unanimous Centurion council vote" },
}
BW.RankPreset = {
    name = "Barrens Border Watch",
    order = { "Warlord", "High Centurion", "Centurion", "Pathfinder", "Champion", "Legionnaire",
        "Scout", "Mystic", "Raider", "Grunt" },
    officers = { "Warlord", "High Centurion", "Centurion" },
    ranks = {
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
            classes = { "HUNTER", "ROGUE", "SHAMAN", "DRUID" },
            reqs = {
                { type = "days", days = 21, label = "3 weeks active as Scout" },
                { type = "events", count = 4, label = "Attended at least 4 guild events" },
            },
        },
        ["Mystic"] = {
            next = { "Champion" },
            classes = { "MAGE", "PRIEST", "WARLOCK", "SHAMAN", "DRUID", "PALADIN" },
            reqs = {
                { type = "days", days = 21, label = "3 weeks active as Mystic" },
                { type = "events", count = 4, label = "Attended at least 4 guild events" },
            },
        },
        ["Raider"] = {
            next = { "Legionnaire" },
            classes = { "WARRIOR", "DRUID", "PALADIN" },
            reqs = {
                { type = "days", days = 21, label = "3 weeks active as Raider" },
                { type = "events", count = 4, label = "Attended at least 4 guild events" },
            },
        },
        ["Pathfinder"] = { next = { "Centurion" }, reqs = toCenturion },
        ["Champion"] = { next = { "Centurion" }, reqs = toCenturion },
        ["Legionnaire"] = { next = { "Centurion" }, reqs = toCenturion },
    },
}
