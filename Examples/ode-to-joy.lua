-- Ode to Joy, by Ludwig van Beethoven, for a small band.
-- Change the instruments, the tempo or the notes and run it again.

local melody = [[
  E E F G | G F E D | C C D E | E:1.5 D:1/2 D:2 |
  E E F G | G F E D | C C D E | D:1.5 C:1/2 C:2 |
  D D E C | D E:1/2 F:1/2 E C | D E:1/2 F:1/2 E D | C D G3:2 |
  E E F G | G F E D | C C D E | D:1.5 C:1/2 C:2
]]

local chords = [[
  (C):4 | (G):4 | (C):4 | (G):4 |
  (C):4 | (G):4 | (C):4 | (G):2 (C):2 |
  (G):4 | (G):2 (C):2 | (G):2 (E):2 | (Am):2 (G):2 |
  (C):4 | (G):4 | (C):4 | (G):2 (C):2
]]

local bass = [[
  C G1 C G1 | G1 D G1 D | C G1 C G1 | G1 D G1 D |
  C G1 C G1 | G1 D G1 D | C G1 C G1 | G1 G1 C C |
  G1 D G1 D | G1 D C G1 | G1 D E E | A1 A1 G1 G1 |
  C G1 C G1 | G1 D G1 D | C G1 C G1 | G1 G1 C:2
]]

local song = {
  tempo = 132,
  tracks = {
    {tune = melody, instrument = "flute", octave = 5},
    {tune = chords, instrument = "guitar", octave = 3, volume = 0.6},
    {tune = bass, instrument = "bass"},
    -- One bar, sixteen times.
    {tune = "kick hat snare hat kick hat snare open_hat", length = 1/2, repeats = 16, volume = 0.6},
  },
}

print(("%.0f seconds"):format(music.length(song)))
music.play(song)

-- To keep it, as a sound file or as notes for GarageBand:
-- ui.share(music.save(song, "ode-to-joy.wav"))
-- ui.share(music.save(song, "ode-to-joy.mid"))
