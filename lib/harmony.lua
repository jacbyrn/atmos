-- harmony: interval sets that each voice's
-- playback speed is tuned to.
--
-- every set is a list of semitone offsets from
-- the recorded pitch. "octaves" is the classic
-- barcode sound (1/8x .. 4x).

local Harmony={}

Harmony.sets={
  {name="octaves",  st={-36,-24,-12,0,12,24}},
  {name="fifths",   st={-24,-17,-12,-5,0,7,12,19}},
  {name="minor",    st={-24,-12,-9,-5,0,3,7,12,15}},
  {name="minor9",   st={-24,-12,-5,-2,0,3,7,10,14,19}},
  {name="phrygian", st={-24,-12,-11,-5,0,1,7,12,13}},
  {name="sus",      st={-24,-12,-7,-5,0,5,7,12,17}},
  {name="drone",    st={-24,-12,0}},
}

function Harmony.names()
  local t={}
  for i,s in ipairs(Harmony.sets) do t[i]=s.name end
  return t
end

-- semitone value for index idx in set n (clamped)
function Harmony.semitone(n,idx)
  local st=Harmony.sets[n].st
  idx=math.max(1,math.min(#st,idx))
  return st[idx]
end

function Harmony.size(n)
  return #Harmony.sets[n].st
end

-- index in set n whose semitone is closest to `semi`
function Harmony.nearest(n,semi)
  local best,bestd=1,math.huge
  for i,v in ipairs(Harmony.sets[n].st) do
    local d=math.abs(v-semi)
    if d<bestd then best,bestd=i,d end
  end
  return best
end

function Harmony.ratio(semi,cents)
  return 2^((semi+(cents or 0)/100)/12)
end

return Harmony
