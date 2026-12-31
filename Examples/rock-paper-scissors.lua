-- Rock, paper, scissors against the phone. Prop it up so that the front
-- camera sees your hand, tap Play and show your choice on "shoot".

local names = {"rock", "paper", "scissors"}
local wins, losses = 0, 0

local status = ui.label({text = "Rock, paper or scissors?", align = "center"})
local score = ui.label({text = "You 0, phone 0", align = "center"})

-- What the hand shows: 0 fingers are a rock, 2 scissors and 5 paper. Fingers
-- are easily miscounted by one.
local function choice(hand)
  local fingers = hand and hand.fingers
  if not fingers then return nil end
  if fingers <= 1 then return 1 end
  return fingers >= 4 and 2 or 3
end

local function play()
  speech.say("Rock, paper, scissors, shoot!")
  local mine = math.random(3)
  local yours = choice(assert(vision.hands())[1])
  if not yours then
    status.text = "I can't see your hand. Try again."
    return
  end
  local result = "a draw"
  -- Each beats the one before it, and rock beats scissors.
  if (yours - mine) % 3 == 1 then
    wins, result = wins + 1, "you win"
  elseif yours ~= mine then
    losses, result = losses + 1, "I win"
  end
  status.text = ("You: %s. Me: %s. %s!"):format(names[yours], names[mine], result)
  score.text = ("You %d, phone %d"):format(wins, losses)
  speech.say(names[mine] .. ", " .. result)
end

camera.set({camera = "front"})
ui.show(ui.screen({
  title = "Rock, Paper, Scissors",
  ui.camera({height = 380}),
  status,
  score,
  ui.button({title = "Play", style = "prominent", on_tap = play}),
}))
