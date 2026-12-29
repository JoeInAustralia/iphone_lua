-- Ode to Joy, by Ludwig van Beethoven, for a small band.
-- Change the instruments, the tempo or the notes and run it again.

local melody = [[
  E E F G | G F E D | C C D E | E:1.5 D:1/2 D:2 |
  E E F G | G F E D | C C D E | D:1.5 C:1/2 C:2 |
  D D E C | D E:1/2 F:1/2 E C | D E:1/2 F:1/2 E D | C D G3:2 |
  E E F G | G F E D | C C D E | D:1.5 C:1/2 C:2
]]

local chords = [[
  (C):4 | (G):4 | (C):4 | (C):2 (G):2 |
  (C):4 | (G):4 | (C):4 | (G):2 (C):2 |
  (G):2 (C):2 | (G):2 (C):2 | (G):2 (E):2 | (Am) (D) (G):2 |
  (C):4 | (G):4 | (C):4 | (G):2 (C):2
]]

local bass = [[
  C G2 C G2 | G2 D G2 D | C G2 C G2 | C C G2 G2 |
  C G2 C G2 | G2 D G2 D | C G2 C G2 | G2 G2 C C |
  G2 G2 C C | G2 G2 C C | G2 G2 E E | A2 D G2 G2 |
  C G2 C G2 | G2 D G2 D | C G2 C G2 | G2 G2 C:2
]]

local song = {
  tempo = 132,
  tracks = {
    {tune = melody, instrument = "flute", octave = 5},
    {tune = chords, instrument = "guitar", volume = 0.6},
    {tune = bass, instrument = "bass", octave = 3},
    -- One bar, sixteen times.
    {tune = "kick hat snare hat kick hat snare open_hat", length = 1/2, repeats = 16, volume = 0.6},
  },
}

print(("%.0f seconds"):format(music.length(song)))
music.play(song)

-- To keep it, as a sound file or as notes for GarageBand:
-- ui.share{file = music.save(song, "ode-to-joy.wav")}
-- ui.share{file = music.save(song, "ode-to-joy.mid")}
