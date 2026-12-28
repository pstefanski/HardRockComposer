local SongStructure = {{
    id = "intro",
    name = "Intro",
    chords = {"E5", "E5", "G5", "A5"},
    bars = 8,
    color = "intro",
    bass = { mode = "kick" },
    energy = 0.3,
    patterns = {
        drums = {
            groove = { "intro_toms", "intro_hats", "intro_ride" }
        }
    }
}, {
    id = "verse_1",
    name = "Verse 1",
    chords = {"E5", "E5", "D5", "A5"},
    bars = 16,
    color = "verse",
    bass = { mode = "drive" },
    energy = 0.6,
    patterns = {
        drums = {
            groove = "verse"
        }
    }
}, {
    -- The energy rises to the chorus; the drums build up on the snare.
    id = "pre_chorus_1",
    name = "Pre-Chorus 1",
    chords = {"C5", "D5", "C5", "D5"},
    bars = 4,
    color = "pre_chorus",
    bass = { mode = "octaves" },
    energy = {
        from = 0.65,
        to = 0.9
    },
    transition = "build",
    patterns = {
        drums = {
            groove = "pre_chorus"
        }
    }
}, {
    id = "chorus_1",
    name = "Chorus 1",
    chords = {"A5", "B5", "E5", "E5"},
    bars = 8,
    color = "chorus",
    energy = 1.0,
    patterns = {
        drums = {
            groove = "chorus"
        }
    }
}, {
    id = "verse_2",
    name = "Verse 2",
    chords = {"E5", "E5", "D5", "A5"},
    bars = 16,
    color = "verse",
    bass = { mode = "drive" },
    energy = 0.6,
    patterns = {
        drums = {
            groove = "verse"
        }
    }
}, {
    id = "pre_chorus_2",
    name = "Pre-Chorus 2",
    chords = {"C5", "D5", "C5", "D5"},
    bars = 4,
    color = "pre_chorus",
    bass = { mode = "octaves" },
    energy = {
        from = 0.65,
        to = 0.9
    },
    transition = "build",
    patterns = {
        drums = {
            groove = "pre_chorus"
        }
    }
}, {
    id = "chorus_2",
    name = "Chorus 2",
    chords = {"A5", "B5", "E5", "E5"},
    bars = 8,
    color = "chorus",
    energy = 1.0,
    patterns = {
        drums = {
            groove = "chorus"
        }
    }
}, {
    -- Optional: half time, ending on band hits before the solo.
    id = "bridge",
    name = "Bridge",
    chords = {"C5", "C5", "D5", "D5"},
    bars = 8,
    color = "bridge",
    bass = { mode = "kick" },
    energy = 0.7,
    chance = 0.5,
    feel = "half_time",
    hits = {{
        bar = 8,
        positions = {0, 6, 12},
        choke = true
    }},
    patterns = {
        drums = {
            groove = "verse"
        }
    }
}, {
    id = "solo",
    name = "Solo",
    chords = {"E5", "G5", "A5", "E5"},
    bars = 16,
    color = "solo",
    bass = { mode = "drive" },
    energy = {
        from = 0.8,
        to = 1.0
    },
    patterns = {
        drums = {
            groove = "solo"
        }
    }
}, {
    id = "outro",
    name = "Outro",
    chords = {"E5", "D5", "A5", "E5"},
    bars = 8,
    color = "outro",
    energy = 1.0,
    ending = "ring",
    patterns = {
        drums = {
            groove = "outro"
        }
    }
}}

return SongStructure
