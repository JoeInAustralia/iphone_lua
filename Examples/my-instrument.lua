-- My instrument: record a sound, and play a tune on it.
-- Sing a note, tap a glass or pluck a rubber band.

ui.alert({"Record a sound", message = "One long note, for two seconds. It starts when you tap OK."})
assert(sound.record({"my-sound.m4a", seconds = 2, overwrite = true}))

-- 'note' says which note you recorded. When you do not know it, everything
-- is only higher or lower than written. 'loop' lets notes last as long as they
-- should: leave it out for sounds that die away, such as a tapped glass.
local mine = assert(music.instrument({"my-sound.m4a", note = "C4", loop = true}))

music.play({[[
  C C G G | A A G:2 | F F E E | D D C:2 |
  G G F F | E E D:2 | G G F F | E E D:2 |
  C C G G | A A G:2 | F F E E | D D C:2
]], instrument = mine, tempo = 140})
