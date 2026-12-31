-- Ode to Joy, by Ludwig van Beethoven, for a small band.
-- Change the instruments, the tempo or the notes and run it again.

local melody = [[
  E E F G | G F E D | C C D E | E:1.5 D:1/2 D:2 |
  E E F G | G F E D | C C D E | D:1.5 C:1/2 C:2 |
  D D E C | D E:1/2 F:1/2 E C | D E:1/2 F:1/2 E D | C D G4:2 |
  E E F G | G F E D | C C D E | D:1.5 C:1/2 C:2
]]

-- Neighbouring chords share notes, so that nobody has to jump.
local chords = [[
  G3+C4+E4:4 | G3+B3+D4:4 | G3+C4+E4:4 | G3+C4+E4:2 G3+B3+D4:2 |
  G3+C4+E4:4 | G3+B3+D4:4 | G3+C4+E4:4 | G3+B3+D4:2 G3+C4+E4:2 |
  G3+B3+D4:2 G3+C4+E4:2 | G3+B3+D4:2 G3+C4+E4:2 | G3+B3+D4:2 G#3+B3+E4:2 | A3+C4+E4 A3+D4+F#4 G3+B3+D4:2 |
  G3+C4+E4:4 | G3+B3+D4:4 | G3+C4+E4:4 | G3+B3+D4:2 G3+C4+E4:2
]]

local bass = [[
  C3:2 G2:2 | G2:2 D3:2 | C3:2 G2:2 | C3:2 G2:2 |
  C3:2 G2:2 | G2:2 D3:2 | C3:2 G2:2 | G2:2 C3:2 |
  G2:2 C3:2 | G2:2 C3:2 | G2:2 E2:2 | A2 D3 G2:2 |
  C3:2 G2:2 | G2:2 D3:2 | C3:2 G2:2 | G2:2 C3:2
]]

-- Plays each chord one note at a time: G3+C4+E4:2 becomes G3 C4 E4 C4.
local function pick(tune)
  return (tune:gsub("([^%s+]+)%+([^%s+]+)%+([^%s+:]+):?(%d*)", function(low, middle, high, beats)
    if beats == "" then return low .. " " .. high .. " " end
    return (low .. " " .. middle .. " " .. high .. " " .. middle .. " "):rep(beats // 2)
  end))
end

local song = {
  tempo = 125,
  tracks = {
    {tune = melody, instrument = "flute", octave = 5},
    {tune = chords, instrument = "strings", volume = 0.5},
    {tune = pick(chords), instrument = "guitar", length = 1/2, volume = 0.45},
    {tune = bass, instrument = "bass", volume = 0.8},
  },
}

print(("%.0f seconds"):format(music.length({tune = song})))
music.play({tune = song})

-- To keep it, as a sound file or as notes for GarageBand:
-- ui.share{file = music.save(song, "ode-to-joy.wav")}
-- ui.share{file = music.save(song, "ode-to-joy.mid")}
