local SongSettings = {

    -- Key the chords are written in (the window can transpose them).
    key = "E",

    tempo = 140,

    beats_per_bar = 4,

    beat_unit = 4,

    -- Generated bass line: root eighth notes, driving with the kick in the
    -- verses and the solo, octaves in the pre-choruses (see the sections).
    -- Passing notes before the chord changes, runs with the drum fills.
    bass = {

        mode = "eighths",

        velocity = 100,

        legato = 0.9,

        approach = { chance = 0.35, kinds = { "chromatic", "fifth" } },

        fills = 0.7

    },

    -- Uncomment to start with a count-in on the drum track.
    -- count_in = { bars = 1 },

    -- Draws the generated drum grooves (Drums.grooves): change it to
    -- hear other grooves.
    drum_seed = 1,

    humanization = {

        enabled = true,

        seed = 123,

        velocity = 8,

        timing = 8,

        -- Average placement of each part of the kit, in ticks
        -- (960 per quarter note): snare slightly behind, hi-hat slightly ahead.
        feel = { kick = 0, snare = 8, hats = -4, toms = 4, cymbals = 0 }

    }

}

return SongSettings
