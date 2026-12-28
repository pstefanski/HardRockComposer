local Reaper = require("Reaper")
local Harmony = require("Harmony")
local Serialize = require("Serialize")
local Energy = require("Energy")
local Timing = require("Timing")

--------------------------------------------------
-- The user's choices for a style, edited in the window and remembered
-- between REAPER sessions:
--
--     {
--         style = "HardRock",
--         tempo = 140,
--         key = "E",
--         structure_seed = 1,
--         drum_seed = 1,           -- draws the generated drum grooves
--         count_in = 0,            -- bars, 0 = none
--         bass_line = "style",     -- "style" (each section plays the mode of the
--                                  -- style) or a Bass mode for the whole song;
--                                  -- nil when the style has no bass
--         swing = 0.3,             -- nil when the style has no swing setting
--         humanize = 1,            -- scales the humanization of the style (0 = off,
--                                  -- 2 = twice as loose); nil without humanization
--         approach = 0.35,         -- chance of a passing note before a chord change
--         runs = 0.7,              -- chance of a bass run with a drum fill
--                                  -- (both nil when the style has no bass)
--         target = "replace",      -- "replace" the current project or "new_tab"
--         sections = {
--             { source = "intro", name = "Intro", bars = 8,
--               energy = 0.3, energy_end = 0.3, -- a ramp when they differ
--               play = "always",   -- "always", "never" or "seed" (sections with chance)
--               transition = "auto",-- "auto" (the style decides) or a Transitions
--                                  -- kind, which replaces the style's fill
--               feel = "normal",   -- "normal", "half_time" or "double_time"
--               groove = "auto",   -- "auto" (the style's choice) or a groove name
--               bass = "style",    -- "style" or a Bass mode; nil without bass
--               hits = { positions = {0, 6, 12}, choke = true }, -- band hits on
--                                  -- the last bar, in sixteenths ({} = none)
--               ending = "none" }, -- "none", "hit", "ring" or "choke"
--             ...
--         }
--     }
--
-- Feel and groove only apply to sections with a generated groove
-- (patterns.drums.groove).
--
-- Session.Apply turns a style and these choices into the style that is built.
--------------------------------------------------

local Session = {}

local EXT_SECTION = "HardRockComposer"

Session.PLAY = {"always", "never", "seed"}
Session.TARGETS = {"replace", "new_tab"}
Session.TRANSITIONS = {"auto", "none", "pickup", "fill", "big", "build"}
Session.BASS_LINES = {"style", "kick", "eighths", "boogie", "octaves", "drive"}
Session.FEELS = {"normal", "half_time", "double_time"}
Session.ENDINGS = {"none", "hit", "ring", "choke"}

local function DeepCopy(value)

    if type(value) ~= "table" then
        return value
    end

    local copy = {}

    for key, item in pairs(value) do
        copy[key] = DeepCopy(item)
    end

    return copy

end

Session.DeepCopy = DeepCopy

local function FindSection(style, id)

    for _, section in ipairs(style.structure) do

        if section.id == id then
            return section
        end

    end

    return nil

end

local function Clamp(value, low, high)

    return math.max(low, math.min(high, value))

end

-- True when the drums of the section come from a generated groove, which
-- can be chosen and played with another feel.
function Session.HasGroove(section)

    local patterns = section.patterns
    local drums = type(patterns) == "table" and patterns.drums

    return type(drums) == "table" and drums.groove ~= nil

end

-- Names of the generated grooves of the style, sorted.
function Session.Grooves(style)

    local names = {}

    for name in pairs(style.grooves or {}) do
        table.insert(names, name)
    end

    table.sort(names)

    return names

end

-- Sixteenths in a bar of the style: 16 in 4/4, 24 in 12/8.
function Session.Steps(style)

    return math.floor(Timing.QNPerBar(style.settings) * 4 + 0.5)

end

-- The band hits of the last bar of a section.
local function LastBarHits(source)

    for _, hit in ipairs(source.hits or {}) do

        if hit.bar == source.bars then

            return {
                positions = DeepCopy(hit.positions or {0}),
                choke = hit.choke == true
            }

        end

    end

    return {
        positions = {},
        choke = false
    }

end

local function DefaultSection(style, source)

    local from, to = Energy.Range(source)

    return {
        source = source.id,
        name = source.name,
        bars = source.bars,
        energy = from,
        energy_end = to,
        play = source.chance ~= nil and "seed" or "always",
        transition = "auto",
        feel = source.feel or "normal",
        groove = "auto",
        bass = style.settings.bass and "style" or nil,
        hits = LastBarHits(source),
        ending = source.ending or "none"
    }

end

Session.DefaultSection = DefaultSection

local function DefaultSections(style)

    local sections = {}

    for _, section in ipairs(style.structure) do
        table.insert(sections, DefaultSection(style, section))
    end

    return sections

end

function Session.Defaults(style)

    local settings = style.settings

    return {
        style = style.id,
        tempo = settings.tempo,
        key = settings.key or "E",
        structure_seed = settings.structure_seed or 1,
        drum_seed = settings.drum_seed or 1,
        count_in = settings.count_in and settings.count_in.bars or 0,
        bass_line = settings.bass and "style" or nil,
        swing = settings.swing and settings.swing.amount or nil,
        humanize = settings.humanization and 1 or nil,
        approach = settings.bass and (settings.bass.approach and settings.bass.approach.chance or 0) or nil,
        runs = settings.bass and (settings.bass.fills or 0) or nil,
        target = "replace",
        sections = DefaultSections(style)
    }

end

local function Contains(list, value)

    for _, item in ipairs(list) do
        if item == value then
            return true
        end
    end

    return false

end

local function IsNumber(value)

    return type(value) == "number" and value == value

end

local function IsEnergy(value)

    return IsNumber(value) and value >= 0 and value <= 1

end

local function NormalizeHits(hits, steps, default)

    if type(hits) ~= "table" or type(hits.positions) ~= "table" then
        return default
    end

    local positions = {}
    local seen = {}

    for _, position in ipairs(hits.positions) do

        if math.type(position) == "integer" and position >= 0 and position < steps and not seen[position] then
            seen[position] = true
            table.insert(positions, position)
        end

    end

    table.sort(positions)

    return {
        positions = positions,
        choke = hits.choke == true
    }

end

local function NormalizeSection(style, source, entry)

    local section = DefaultSection(style, source)

    if type(entry.name) == "string" and entry.name ~= "" then
        section.name = entry.name
    end

    if math.type(entry.bars) == "integer" and entry.bars >= 1 then
        section.bars = entry.bars
    end

    if IsEnergy(entry.energy) then

        -- Saved before the end of a ramp could be chosen: the ramp keeps its span.
        local span = section.energy_end - section.energy

        section.energy = entry.energy
        section.energy_end = Clamp(entry.energy + span, 0, 1)

    end

    if IsEnergy(entry.energy_end) then
        section.energy_end = entry.energy_end
    end

    if Contains(Session.PLAY, entry.play) and (entry.play ~= "seed" or source.chance ~= nil) then
        section.play = entry.play
    end

    if Contains(Session.TRANSITIONS, entry.transition) then
        section.transition = entry.transition
    end

    if Session.HasGroove(source) then

        if Contains(Session.FEELS, entry.feel) then
            section.feel = entry.feel
        end

        if entry.groove == "auto" or (type(entry.groove) == "string" and (style.grooves or {})[entry.groove]) then
            section.groove = entry.groove
        end

    end

    if section.bass and Contains(Session.BASS_LINES, entry.bass) then
        section.bass = entry.bass
    end

    section.hits = NormalizeHits(entry.hits, Session.Steps(style), section.hits)

    if Contains(Session.ENDINGS, entry.ending) then
        section.ending = entry.ending
    end

    return section

end

-- Repairs choices saved by an older version or edited by hand: unknown or
-- invalid values fall back to the style defaults.
function Session.Normalize(style, options)

    local defaults = Session.Defaults(style)

    if type(options) ~= "table" or options.style ~= style.id then
        return defaults
    end

    local result = DeepCopy(defaults)

    if IsNumber(options.tempo) and options.tempo > 0 and options.tempo <= 960 then
        result.tempo = options.tempo
    end

    if Harmony.KeyPitch(options.key) then
        result.key = options.key
    end

    if math.type(options.structure_seed) == "integer" then
        result.structure_seed = options.structure_seed
    end

    if math.type(options.drum_seed) == "integer" then
        result.drum_seed = options.drum_seed
    end

    if math.type(options.count_in) == "integer" and options.count_in >= 0 and options.count_in <= 8 then
        result.count_in = options.count_in
    end

    if defaults.bass_line and Contains(Session.BASS_LINES, options.bass_line) then
        result.bass_line = options.bass_line
    end

    if defaults.swing and IsNumber(options.swing) and options.swing >= 0 and options.swing <= 1 then
        result.swing = options.swing
    end

    if defaults.humanize and IsNumber(options.humanize) and options.humanize >= 0 and options.humanize <= 2 then
        result.humanize = options.humanize
    end

    for _, key in ipairs({"approach", "runs"}) do

        if defaults[key] and IsNumber(options[key]) and options[key] >= 0 and options[key] <= 1 then
            result[key] = options[key]
        end

    end

    if Contains(Session.TARGETS, options.target) then
        result.target = options.target
    end

    if type(options.sections) == "table" then

        local sections = {}

        for _, entry in ipairs(options.sections) do

            local source = type(entry) == "table" and FindSection(style, entry.source)

            if source then
                table.insert(sections, NormalizeSection(style, source, entry))
            end

        end

        if #sections > 0 then
            result.sections = sections
        end

    end

    return result

end

--------------------------------------------------
-- Applying the choices
--------------------------------------------------

local function UniqueId(base, used)

    if not used[base] then
        return base
    end

    local index = 2

    while used[base .. "_" .. index] do
        index = index + 1
    end

    return base .. "_" .. index

end

-- A flat energy when both ends are equal, a ramp otherwise. Without an
-- end (choices made in code), the ramp of the style keeps its span.
local function ApplyEnergy(source, entry)

    if entry.energy_end == nil then
        return Energy.WithStart(source.energy, entry.energy)
    end

    if entry.energy == entry.energy_end then
        return entry.energy
    end

    return {
        from = entry.energy,
        to = entry.energy_end
    }

end

-- The hits of the style on other bars stay when the section is still long
-- enough; the hits of the last bar are the chosen ones.
local function ApplyHits(source, entry)

    local hits = {}

    for _, hit in ipairs(source.hits or {}) do

        if hit.bar ~= source.bars and hit.bar <= entry.bars then
            table.insert(hits, DeepCopy(hit))
        end

    end

    if #entry.hits.positions > 0 then

        local positions = DeepCopy(entry.hits.positions)

        table.sort(positions)

        table.insert(hits, {
            bar = entry.bars,
            positions = positions,
            choke = entry.hits.choke == true
        })

    end

    return #hits > 0 and hits or nil

end

-- Returns a copy of `style` with the choices applied.
function Session.Apply(style, options)

    local result = DeepCopy(style)
    local settings = result.settings

    settings.tempo = options.tempo
    settings.structure_seed = options.structure_seed
    settings.drum_seed = options.drum_seed
    settings.count_in = options.count_in > 0 and {
        bars = options.count_in
    } or nil

    -- A mode chosen for the whole song replaces the modes of the sections.
    local bassMode = settings.bass and options.bass_line and options.bass_line ~= "style" and options.bass_line

    if bassMode then
        settings.bass.mode = bassMode
    end

    if settings.swing and options.swing then
        settings.swing.amount = options.swing
    end

    local humanization = settings.humanization

    if humanization and options.humanize and options.humanize ~= 1 then

        if options.humanize <= 0 then
            humanization.enabled = false
        else
            humanization.velocity = math.floor((humanization.velocity or 0) * options.humanize + 0.5)
            humanization.timing = math.floor((humanization.timing or 0) * options.humanize + 0.5)
        end

    end

    if settings.bass and options.approach then

        if options.approach > 0 then
            settings.bass.approach = settings.bass.approach or {}
            settings.bass.approach.chance = options.approach
        else
            settings.bass.approach = nil
        end

    end

    if settings.bass and options.runs then
        settings.bass.fills = options.runs > 0 and options.runs or nil
    end

    local semitones = 0

    if settings.key and Harmony.KeyPitch(options.key) then

        semitones = (Harmony.KeyPitch(options.key) - Harmony.KeyPitch(settings.key)) % 12
        settings.key = options.key

    end

    local structure = {}
    local used = {}

    for _, entry in ipairs(options.sections) do

        local source = FindSection(style, entry.source)

        if source and entry.play ~= "never" then

            local section = DeepCopy(source)

            section.id = UniqueId(source.id, used)
            section.name = entry.name
            section.bars = entry.bars
            section.energy = ApplyEnergy(source, entry)

            if entry.play == "always" then
                section.chance = nil
            end

            if bassMode then
                section.bass = nil
            elseif entry.bass and entry.bass ~= "style" then
                section.bass = section.bass or {}
                section.bass.mode = entry.bass
            end

            if entry.transition and entry.transition ~= "auto" then
                section.transition = entry.transition
                section.fill = nil
            end

            if Session.HasGroove(section) then

                if entry.feel then
                    section.feel = entry.feel ~= "normal" and entry.feel or nil
                end

                if entry.groove and entry.groove ~= "auto" then
                    section.patterns.drums.groove = entry.groove
                end

            end

            if entry.hits then
                section.hits = ApplyHits(source, entry)
            end

            if entry.ending then
                section.ending = entry.ending ~= "none" and entry.ending or nil
            end

            if section.chords then

                for index, symbol in ipairs(section.chords) do
                    section.chords[index] = Harmony.Transpose(symbol, semitones)
                end

            end

            used[section.id] = true

            table.insert(structure, section)

        end

    end

    result.structure = structure

    return result

end

--------------------------------------------------
-- Editing the sections
--------------------------------------------------

function Session.MoveSection(options, index, offset)

    local target = index + offset
    local sections = options.sections

    if target < 1 or target > #sections then
        return false
    end

    sections[index], sections[target] = sections[target], sections[index]

    return true

end

-- Moves section `from` so that it ends up at position `to`.
function Session.MoveSectionTo(options, from, to)

    local sections = options.sections

    to = Clamp(to, 1, #sections)

    if from < 1 or from > #sections or from == to then
        return false
    end

    local section = table.remove(sections, from)

    table.insert(sections, to, section)

    return true

end

-- Inserts a section of the style, with its defaults, at position `index`.
function Session.InsertSection(style, options, sourceId, index)

    local source = FindSection(style, sourceId)

    if not source then
        return false
    end

    table.insert(options.sections, Clamp(index, 1, #options.sections + 1), DefaultSection(style, source))

    return true

end

function Session.DuplicateSection(options, index)

    local copy = DeepCopy(options.sections[index])

    table.insert(options.sections, index + 1, copy)

end

function Session.RemoveSection(options, index)

    if #options.sections <= 1 then
        return false
    end

    table.remove(options.sections, index)

    return true

end

--------------------------------------------------
-- Persistence (REAPER ExtState)
--------------------------------------------------

function Session.Load(style)

    local text = Reaper.GetExtState(EXT_SECTION, "session." .. style.id)

    return Session.Normalize(style, Serialize.Decode(text))

end

function Session.Save(options)

    Reaper.SetExtState(EXT_SECTION, "session." .. options.style, Serialize.Encode(options))
    Reaper.SetExtState(EXT_SECTION, "style", options.style)

end

-- The style used last time, or nil.
function Session.LastStyle()

    return Reaper.GetExtState(EXT_SECTION, "style")

end

return Session
