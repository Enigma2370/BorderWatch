-- Border Watch: raid loot lists for Raiding > Reserves.
-- One line per boss: "Boss name", then "itemID=Item name=slot" separated by ";".
-- To add a raid, copy a block. Items are matched by ID first, then by name,
-- so a list still works if an ID is wrong or an item is reworked.
-- size = players; raids of 20 or more get 2 reserves each, smaller ones 1.
local _, BW = ...
local RL = BW:NewModule("RaidLoot")

RL.order = { "barrow", "hyjal", "onyxia" }
RL.raids = {
    barrow = { name = "Barrow Deeps", size = 10, bosses = {
        { "Chillhowl", "278555=Deepscar Knucklebreaker=One-Hand Mace;278666=Crystalstring Hornbow=Bow;18204=Eskhandar's Pelt=Back;278615=Crown of the Hollow Queen=Cloth Head;278607=Auroral Epaulets=Leather Shoulder;278616=Winterhide Cinch=Leather Waist;278611=Legguards of Bitter Cold=Mail Legs;278656=Snowrunners=Mail Feet;278657=Deepwell Armguards=Plate Wrist;279493=Chillhowl's Dominion=Plate Hands;277172=Corrupted Chillhowl Shard=Quest" },
        { "Elder Tangleclaw", "278669=Blackmaw Chopper=Two-Hand Axe;278668=The Tangleclaw=Main Hand Fist Weapon;278963=Totem of Elders=Totem;278962=Omenfur Pelt=Back;278947=Hands of the Ancestors=Leather Hands;278958=Greatbear Legguards=Leather Legs;278959=Skyhowl Spaulder=Mail Shoulder;279497=Warbelt of the Wildlord=Mail Waist;278960=Crown of the Blackmaw=Plate Head;278961=Earthshaker Sabatons=Plate Feet;277175=Corrupted Tangleclaw Shard=Quest" },
        { "Khalith the Dreadspinner", "278664=Gallowsbough=Staff;278939=The Hanging Thread=Trinket;278659=Webwoven Sash=Cloth Waist;278934=Dreadspun Legwraps=Cloth Legs;278936=Mask of the Dreadmother=Leather Head;278660=Twin Fang Mantle=Leather Shoulder;278935=Scarletfang Vest=Leather Chest;278942=Gravesilk Mantle=Mail Shoulder;278938=Venomclasp Gauntlets=Plate Hands;279496=Broodweaver's Sabatons=Plate Feet;277174=Corrupted Dreadspinner Shard=Quest" },
        { "Well of Sorrow", "278661=Hexcalibur=Two-Hand Sword;278667=Sorrow's Reflection=Wand;278933=Riptide Pendant=Neck;278927=Purified Loop=Finger;278928=Manaflow Bracers=Cloth Wrist;279495=Leggings of Overwhelming Power=Cloth Legs;278929=Moonmist Mask=Leather Head;278930=Stillwater Striders=Leather Feet;278931=Breastplate of the Drowned Moon=Mail Chest;278932=Undertow Legplates=Plate Legs;277178=Corrupted Sorrowful Shard=Quest" },
        { "Amethrax", "278614=Strataspike=Two-Hand Polearm;278658=Crystalline Rampart=Shield;278921=Ring of Violet Diamonds=Finger;278662=Garb of Endless Gleam=Cloth Chest;278663=Cabochon-Stitched Leggings=Leather Legs;278914=Crystalheart Skullcap=Mail Head;278918=Gemcutter's Grips=Mail Hands;278919=Pulsewalker Boots=Mail Feet;279494=Vambraces of Echoing Stone=Mail Wrist;278920=Talusguard Legplates=Plate Legs;277179=Corrupted Amethrax Shard=Quest" },
        { "Del'lynar Songwood", "278665=Riftbite=One-Hand Axe;278671=Parallax=Staff;278975=Inverted Stopwatch=Trinket;278945=The Uncertain Circle=Finger;279499=Paradox Band=Finger;278940=Circlet of Preserved Moments=Cloth Head;278971=Gloves of Distant Self=Cloth Hands;278941=Songwood Grasps=Leather Hands;278943=Bracers of Elsewhere=Mail Wrist;278937=Flickerstep Treads=Mail Feet" },
        { "Ravus and Darlissa", "279034=Corrupted Gloves of the Warden=Tier Token;279035=Corrupted Gloves of the Sentinel=Tier Token;279036=Corrupted Gloves of the Harbinger=Tier Token;278670=Edge of Obsession=One-Hand Dagger;278969=Idol of Primal Attraction=Idol;279498=Locket of Forbidden Love=Neck;278964=Darlissa's Embrace=Cloth Chest;278556=Sayaadstep Sandals=Cloth Feet;278965=Lover's Guile=Leather Waist;278966=Footpads of Secret Trysts=Leather Feet;278967=Kilt of Eternal Devotion=Mail Legs;278968=Mantle of Desire=Plate Shoulder;278916=Waistguard of Hidden Splendor=Plate Waist" },
        { "Sonya Darkhallow", "279037=Corrupted Leggings of the Warden=Tier Token;279038=Corrupted Leggings of the Sentinel=Tier Token;279039=Corrupted Leggings of the Harbinger=Tier Token;269027=Sonya's Darkened Glaive=One-Hand Sword;278957=Buriza-Do Kyanon=Crossbow;278980=Hunter's Trophy=Neck;278981=Signet of Darkhallow=Finger;278976=Footpads of Final Judgment=Cloth Feet;278977=Nightwarden Bindings=Leather Wrist;279503=Talons of the Iron Raven=Leather Hands;278978=Bracers of Unending Watch=Mail Wrist;278944=Waistguard of the Inexorable=Plate Waist;278979=Warden's Resolve=Plate Chest;0=Doomwarden Spaulders=Leather Shoulder;0=Quel'Shalla, the Perfect Darkness=One-Hand" },
        { "Umbrinoth", "278985=Felbrand=Main Hand Sword;278678=Drazhuul, Harvester of Empires=Two-Hand Polearm;278990=Left Tusk of Umbrinoth=Trinket;280573=Right Tusk of Umbrinoth=Trinket;278913=Umbrinoth's Heart=Neck;278917=Drape of the Black March=Back;278946=Deepburn Mantle=Cloth Shoulder;278922=Legion Commander Mantle=Cloth Shoulder;278923=Grips of Tortured Worlds=Cloth Hands;278986=Defiance Waistcord=Cloth Waist;278970=Legwraps of Gathering Flame=Cloth Legs;278972=Hood of Fractured Halls=Leather Head;278608=Demonhide Harness=Leather Chest;278948=Destructive Bindings=Leather Wrist;278924=Mooncrusher Handguards=Leather Hands;278925=Skullforged Pauldrons=Mail Shoulder;278973=Warhide Vest=Mail Chest;278655=Felclaw Gauntlets=Mail Hands;278988=Legionmaster's Handgrips=Mail Hands;278951=Darklash Girdle=Mail Waist;278613=Pit Lord Pauldrons=Plate Shoulder;278915=Pauldrons of Shattered Summits=Plate Shoulder;278956=Doomseer Breastplate=Plate Chest;278685=Armplates of Dominion=Plate Wrist;278926=Fallen World Girdle=Plate Waist;278989=Worldbreaker Belt=Plate Waist;278974=Dreadbound Sabatons=Plate Feet" },
        { "Trash", "278991=Ancient Verdict=Two-Hand Mace;278992=Barrow Bastion=Shield;279512=Ring of Feral Hunger=Finger;279511=Rootsilk Cuffs=Cloth Wrist" },
    } },
    hyjal = { name = "Hyjal Summit", size = 20, bosses = {
        { "Bandalar", "278202=Dreampiercer=Two-Hand Polearm;278209=Bandalar's Grasp=One-Hand Fist Weapon;18202=Eskhandar's Left Claw=Off Hand Fist Weapon;278208=Seed of Eternity=Trinket;278519=Votive Ring=Finger;278215=Drape of the Black Thorn=Back;278203=Moonwoven Leggings=Cloth Legs;278210=Moonwake Bands=Cloth Wrist;278204=Wildkeeper's Cord=Leather Waist;278212=Mantle of the Greatstag=Leather Shoulder;278509=Vest of the Lightless Sky=Leather Chest;278211=Grovewalker Treads=Leather Feet;278206=Dreamcaller's Visage=Mail Head;278205=Longwatch Handguards=Mail Hands;278496=Starbreaker Gauntlets=Mail Hands;278213=Stormroot Bindings=Mail Wrist;278207=Ironoak Breastplate=Plate Chest;278513=Belt of Fallen Kingdoms=Plate Waist;278214=Rootbreaker Boots=Plate Feet" },
        { "Ancient of Decay", "278217=Wyr'raendor, the Rotcleaver=Two-Hand Axe;278216=Bulwark of Lost Seasons=Shield;278271=Seed of Unreason=Neck;278270=Decayer's Drape=Back;278247=Hood of Twisted Renewal=Cloth Head;279484=Shawl of the Seventh Vision=Cloth Head;278236=Robe of Withered Boughs=Cloth Chest;278237=Mask of Festering Madness=Leather Head;279485=Gloves of Unbound Thought=Leather Hands;278250=Sporebloom Bracers=Leather Wrist;278248=Leggings of Forgotten Duty=Leather Legs;278497=Cord of Ancient Burden=Leather Waist;278251=Blightbark Hauberk=Mail Chest;278511=Kaldorei Resistance Leggings=Mail Legs;278238=Thornrot Treads=Mail Feet;279486=Dynastic Breastplate=Plate Chest;278239=Grips of Fading Life=Plate Hands;278240=Rootbound Girdle=Plate Waist;272403=Valiant's Waistguard=Plate Waist;278253=Fallen Grove Sabatons=Plate Feet" },
        { "Time-Lost Battalion", "278218=Rumination=One-Hand Sword;278260=Wraithfang Knives=Thrown;278269=Basaltus' Seal=Finger;278498=Astraea's Promise=Finger;278259=Phantom Commander Cloak=Back;278539=Astral Veil=Back;278520=Moonscribe Trousers=Cloth Legs;278254=Footwraps of the Fallen Watch=Cloth Feet;278263=Spritewing Mantle=Cloth Shoulder;278264=Vaelorian's Clutches=Leather Hands;278255=Echoesworn Brigandine=Leather Chest;278257=Spiritbound Wristguards=Mail Wrist;278256=Belt of Endless Marches=Mail Waist;279489=Starcaller Cord=Mail Waist;278266=Legionstriders=Mail Feet;278526=Pauldrons of Zin-Azshari=Plate Shoulder;278267=Legguards of the Last Stand=Plate Legs;278258=Greathelm of the Colossus=Plate Head;278268=Girdle of Living Granite=Plate Waist" },
        { "Sylvestris Dusksong", "278220=Stormwraith's Talon=One-Hand Fist Weapon;18203=Eskhandar's Right Claw=Main Hand Fist Weapon;278219=Featherstorm Longbow=Bow;278278=Libram of the Wild Sky=Libram;278546=Shockseed Amulet=Neck;278298=Skywarden Pendant=Neck;278547=Nighthunt Signet=Finger;278280=Tempestwing Circlet=Cloth Head;278272=Belt of Restorative Gales=Cloth Waist;278273=Roostkeeper's Visage=Leather Head;278294=Dusksong Dungarees=Leather Legs;278274=Summitrider Footpads=Leather Feet;278275=Cuirass of the Broken Oath=Mail Chest;278295=Girdle of Soothing Winds=Mail Waist;278499=Kindred Bands=Mail Wrist;278296=Aerieguard Breastplate=Plate Chest;278297=Thundercrest Pauldrons=Plate Shoulder;278277=Huntmaster's Gauntlets=Plate Hands;278537=Great-Horn Gauntlets=Plate Hands" },
        { "Old Gloomlurker", "278227=Dreadmire Hatchet=One-Hand Axe;278226=Wand of Forgotten Wails=Wand;278419=Old Gloomlurker Eye=Trinket;278426=Gloomrunner's Ring=Finger;278514=Shroud of Bygone Thrones=Back;278420=Robe of Unseen Whispers=Cloth Chest;278413=Mirewoven Mitts=Cloth Hands;278508=Last Seer's Handwraps=Cloth Hands;278421=Spaulders of Lost Paths=Leather Shoulder;278414=Miststalker Leggings=Leather Legs;278503=Boots of Hidden Tracks=Leather Feet;278417=Helm of the Murkwatch=Mail Head;278422=Gloomhide Chestguard=Mail Chest;278510=Thunderwake Handguards=Mail Hands;278416=Belt of Faded Steps=Mail Waist;278425=Patient Terror Pauldrons=Plate Shoulder;278418=Suffocating Gauntlets=Plate Hands;278424=Girdle of the Drowned=Plate Waist" },
        { "Gharalis the Abyssal", "280206=Abysswalker Greathammer=Two-Hand Mace;278228=Halberd of Regret=Two-Hand Polearm;278440=Totem of The Undergrove=Totem;278504=Gharalis' Nightmare=Neck;278433=Loop of Lingering Echoes=Finger;278434=Specterskin Bracers=Cloth Wrist;278428=Cincture of Possession=Cloth Waist;279491=Stagspeaker Sash=Cloth Waist;278442=Sunken Spaulders=Leather Shoulder;278435=Bands of the Abyss=Leather Wrist;278430=Rothide Handguards=Leather Hands;278431=Pauldrons of the Hollow God=Mail Shoulder;278436=Leggings of Borrowed Flesh=Mail Legs;279492=Boots of Gentle Rain=Mail Feet;278438=Soulwake Gauntlets=Mail Hands;278432=Helm of the Empty Vessel=Plate Head;278545=Dawnbloom Bracers=Plate Wrist;278439=Monolith Sabatons=Plate Feet" },
        { "Kathris the Haunted", "279028=Corrupted Pauldrons of the Warden=Tier Token;279029=Corrupted Pauldrons of the Sentinel=Tier Token;279030=Corrupted Pauldrons of the Harbinger=Tier Token;278229=Soulrip Staff=Staff;278453=Whisperchain Amulet=Neck;278505=Shackles of Lost Sisters=Cloth Wrist;278463=Shriekstep Slippers=Cloth Feet;278449=Tunic of the Restless=Leather Chest;278450=Phantomspeaker Mask=Mail Head;278445=Vambraces of Bound Spirit=Plate Wrist;278474=Legplates of Mourning=Plate Legs" },
        { "Anara Chillwind", "278221=Eventide Blade=Main Hand Sword;278305=Wand of Pale Light=Wand;278540=Starlight Throwing Knives=Thrown;278304=Prism of Duality=Trinket;278538=Oath of Elune=Neck;278311=Ring of Last Light=Finger;279487=Shoulders of the First Priestess=Cloth Shoulder;278299=Robe of Veiled Stars=Cloth Chest;278306=Moonstep Slippers=Cloth Feet;278307=Starshaper Vestments=Leather Chest;278300=Astral Bindings=Leather Wrist;278308=Moonsplitter Cord=Leather Waist;278302=Crown of the Crescent Hunt=Mail Head;278524=Moon Guard Warhelm=Mail Head;278309=Starfall Leggings=Mail Legs;278301=Phasewalkers=Mail Feet;278500=Convergence Plate=Plate Chest;278310=Gauntlets of Lunar Resolve=Plate Hands;278303=Shattering Star Girdle=Plate Waist" },
        { "Elder Minderel", "278222=Beastbreaker=One-Hand Mace;278223=Fang of the Forlorn=Main Hand Dagger;278323=Great Bear's Mark=Neck;278317=Shroud of Vitality=Back;278318=Headdress of Enduring Faith=Cloth Head;278312=Frozen Shoulderpads=Cloth Shoulder;278541=Vest of Unshackled Beasts=Cloth Chest;278501=Blackthorne Boots=Cloth Feet;278313=Cowl of Winter's Grace=Leather Head;278542=Dreamsap Wristguards=Leather Wrist;278319=Leggings of the White Summit=Leather Legs;278480=Foreststalker Treads=Leather Feet;278320=Waistband of Ala'ro=Mail Waist;278314=Chain of the Dark Elder=Mail Chest;278544=Wildfang Chainmail=Mail Chest;278321=Snowdrift Bindings=Mail Wrist;278315=Helm of the Unbreakable=Plate Head;278322=Bearclaw Bracers=Plate Wrist;278316=Froststride Sabatons=Plate Feet" },
        { "Tracker Stillwind", "279040=Corrupted Boots of the Warden=Tier Token;279041=Corrupted Boots of the Sentinel=Tier Token;279042=Corrupted Boots of the Harbinger=Tier Token;278224=Yjn'raathma, Sword of the Still Wind=One-Hand Sword;16665=Tome of Tranquilizing Shot=Hunter Book;278412=Cloak of the Unerring=Back;278389=Wildweave Pants=Cloth Legs;278390=Godhunter Grips=Leather Hands;278502=Stillwind's Bindings=Leather Wrist;278410=Spaulders of the King's Hunt=Mail Shoulder;278451=Crown of Vigilance=Plate Head;278393=Primeval Beast Girdle=Plate Waist" },
        { "Council of Thorns", "278447=Sacred Glade Talwar=One-Hand Sword;278454=Astralthorn Dagger=Main Hand Dagger;278460=Idol of the Wild Court=Idol;278506=Ring of Root and Star=Finger;278446=Cloak of the Verdant Conclave=Back;278455=Footwraps of Serenity=Cloth Feet;278407=Gloves of Flourishing Grace=Cloth Hands;278457=Starsong Circlet=Leather Head;279488=Nightsaber Leggings=Leather Legs;278408=Chaps of Faded Reverie=Leather Legs;278456=Rootbinder's Boots=Leather Feet;278409=Ashleaf Treads=Leather Feet;278522=Footpads of the Sisterhood=Leather Feet;278443=Leggings of Ancient Council=Mail Legs;278392=Grovemender's Cinch=Mail Waist;278458=Bracers of Natural Order=Mail Wrist;279490=Vanguard Greathelm=Plate Head;278411=Legplates of Predatory Instinct=Plate Legs;278459=Direclaw Greaves=Plate Feet" },
        { "Nythus the Dreambound", "278461=Secare'alas, Edge of Shattering Skies=One-Hand Dagger;0=Bough of the World Tree=Two-Hand;266151=Twisted Bough of the World Tree=Two-Hand Staff;278405=Despair's End=Off-hand;278475=Gorget of Remorse=Neck;278395=Band of the Bound Wyrm=Finger;278476=Bark of the Scale=Trinket;278441=Dreamless Sky Epaulets=Cloth Shoulder;278448=Lucid Slumber Leggings=Cloth Legs;278429=Dreambound Husk=Leather Chest;278464=Gloves of Bitter Service=Leather Hands;278473=Sky-Shorn Bracers=Mail Wrist;278444=Boots of Emerald Lightning=Mail Feet;278394=Drake Root Pauldrons=Plate Shoulder;278452=Warplate of Burden=Plate Chest;278507=Dream Prison Shackles=Plate Wrist" },
        { "The Wild King", "279024=Corrupted Chestguard of the Warden=Tier Token;279025=Corrupted Chestguard of the Sentinel=Tier Token;279026=Corrupted Chestguard of the Harbinger=Tier Token;278477=Sorlandris, Branch of a Thousand Shapes=Two-Hand Staff;278427=Worldspine Maul=Two-Hand Mace;278478=Temerabor, Greatsword of Reckoning=Two-Hand Sword;280207=Amalgamation Splitter=One-Hand Axe;278495=King's Covenant=Neck;280213=Darkened Apotheosis Signet=Finger;280212=Band of Fallen Ambition=Finger;291869=Wild God's Blessing=Trinket;278487=Wild God's Favor=Trinket;280205=Cloak of Wild Majesty=Back;280208=Bracers of the Unmade King=Cloth Wrist;278488=Thaloruun, Crown of the Wild King=Leather Head;279482=Mantle of Malignant Ascension=Leather Shoulder;280209=Gloves of Stolen Divinity=Leather Hands;280210=Ritualforged Breastplate=Mail Chest;278481=Final Bloom Spaulders=Mail Shoulder;278486=Mortal King Legguards=Plate Legs;280211=Bracers of Borrowed Power=Plate Wrist;280603=Mossmane Groverunner=Mount" },
        { "Trash", "279513=Dream's Divide=Main Hand Dagger;279518=Nordrassil's Ward=Finger;279514=Springtide Sash=Leather Waist;279515=Howling Peak Helm=Mail Head;279516=Overgrowth Leggings=Mail Legs;279517=Frost Giant Belt=Plate Waist;279519=Gift of Cenarius=Toy;279297=Formula: Libram of Infusion=Recipe;279300=Formula: Idol of the Ursine Twins=Recipe;279302=Pattern: Outlaw's Collar=Recipe;279315=Pattern: Robes of Fiery Devastation=Recipe;279317=Pattern: Rime-encrusted Boots=Recipe" },
    } },
    onyxia = { name = "Onyxia's Lair", size = 40, bosses = {
        { "Onyxia", "279031=Corrupted Helm of the Warden=Tier Token;279032=Corrupted Helm of the Sentinel=Tier Token;279033=Corrupted Helm of the Harbinger=Tier Token;18423=Head of Onyxia=Quest;228166=Key to the Kingdom=Two-Hand Staff;17068=Deathbringer=One-Hand Axe;17075=Vis'kag the Bloodletter=One-Hand Sword;228162=Deceit=Main Hand Dagger;278551=Matron's Call=Main Hand Mace;228165=Dragonslayer's Javelin=Thrown;17067=Ancient Cornerstone Grimoire=Off-hand;17064=Shard of the Scale=Trinket;18205=Eskhandar's Collar=Neck;18813=Ring of Binding=Finger;17078=Sapphiron Drape=Back;278550=Regent's Veil=Back;279047=Black Court Bindings=Cloth Wrist;278548=Sash of the Broodmother=Cloth Waist;278552=Grips of Influence=Leather Hands;278553=Prestor's Stride=Mail Legs;278549=Bracers of Royal Authority=Plate Wrist;17966=Onyxia Hide Backpack=Bag;18705=Mature Black Dragon Sinew=Quest" },
    } },
}

-- letters and digits only, so "bandalars grasp" finds "Bandalar's Grasp"
function RL.Plain(s)
    return (tostring(s or ""):lower():gsub("[^%w]", ""))
end

-- Unpack the lists once. Every item gets a key: its name. (Saved reserves
-- use the name too, so correcting an ID later never loses anyone's reserve.)
function RL:Raid(key)
    local raid = self.raids[key or ""]
    if not raid then return nil end
    if raid.items then return raid end
    raid.key, raid.items, raid.byId, raid.byPlain = key, {}, {}, {}
    for b, boss in ipairs(raid.bosses) do
        boss.name, boss.items = boss[1], {}
        for part in (boss[2] .. ";"):gmatch("(.-);") do
            local id, name, slot = part:match("^(%d+)=(.-)=(.*)$")
            if id then
                id = tonumber(id)
                local item = { id = id > 0 and id or nil, name = name, slot = slot, boss = b, bossName = boss.name, plain = RL.Plain(name) }
                boss.items[#boss.items + 1] = item
                raid.items[name] = item
                raid.byPlain[item.plain] = item
                if item.id then raid.byId[item.id] = item end
            end
        end
    end
    return raid
end

function RL:ByName(name) -- "Hyjal Summit" -> "hyjal"
    local p = RL.Plain(name)
    for key, raid in pairs(self.raids) do
        if RL.Plain(raid.name) == p then return key end
    end
end

-- One item from typed text: its exact name, or part of it if only one item fits.
-- Returns item, or nil and the list of items it could be.
function RL:Find(raid, text)
    local p = RL.Plain(text)
    if p == "" then return nil, {} end
    local id = tonumber(text)
    if id and raid.byId[id] then return raid.byId[id] end
    if raid.byPlain[p] then return raid.byPlain[p] end
    local hits = {}
    if #p >= 3 then
        for _, boss in ipairs(raid.bosses) do
            for _, item in ipairs(boss.items) do
                if item.plain:find(p, 1, true) then hits[#hits + 1] = item end
            end
        end
    end
    if #hits == 1 then return hits[1] end
    return nil, hits
end

-- Every item in a message: links first, otherwise typed names.
-- Returns found items, things it couldn't find, and the choices if a name fits several.
function RL:Parse(raid, text)
    local found, unknown, choices, seen = {}, {}, nil, {}
    local function Add(item) if not seen[item.name] then seen[item.name] = true; found[#found + 1] = item end end
    local links = false
    for id, name in text:gmatch("|Hitem:(%d+)[^|]*|h%[(.-)%]|h") do
        links = true
        local item = raid.byId[tonumber(id)] or raid.byPlain[RL.Plain(name)]
        if item then Add(item) else unknown[#unknown + 1] = name end
    end
    if links then return found, unknown end
    text = text:gsub("[%[%]\"]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return found, unknown end
    local item, hits = self:Find(raid, text)
    if item then Add(item) return found, unknown end
    -- several names with commas or "and" between them (a name can hold a comma itself, so this comes second)
    if text:find(",", 1, true) or text:find(" and ", 1, true) then
        local parts = {}
        for part in (text:gsub(" and ", ",") .. ","):gmatch("%s*(.-)%s*,") do if part ~= "" then parts[#parts + 1] = part end end
        for _, part in ipairs(parts) do
            local one, many = self:Find(raid, part)
            if one then Add(one) elseif #many > 0 then choices = choices or many else unknown[#unknown + 1] = part end
        end
        if #found > 0 then return found, unknown, choices end
        unknown = {}
    end
    if hits and #hits > 0 then return found, unknown, hits end
    unknown[1] = text
    return found, unknown
end
