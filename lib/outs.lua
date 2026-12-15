-- outs: crow cv, just friends notes and wav bounce

local Harmony=include("lib/harmony")

local Outs={}

Outs.crow_sources={
  "off",
  "mix level",
  "v1 level","v2 level","v3 level","v4 level","v5 level","v6 level",
  "v1 pan","v2 pan","v3 pan",
  "tone",
  "v1 pitch",
}

local function src_value(A,s)
  local name=Outs.crow_sources[s]
  if name=="off" then return nil end
  if name=="mix level" then
    local sum=0
    for i=1,6 do
      local v=A.voice[i]
      if not v.mute then sum=sum+v.level.calc end
    end
    return util.clamp(sum/3,0,1)*A.p.crow_range
  end
  local n,kind=name:match("v(%d) (%a+)")
  if n then
    local v=A.voice[tonumber(n)]
    if kind=="level" then return (v.mute and 0 or v.level.calc)*A.p.crow_range end
    if kind=="pan" then return v.pan.calc*A.p.crow_range/2 end
    if kind=="pitch" then return (v.semi_calc or 0)/12 end
  end
  if name=="tone" then
    -- 0v at 40hz .. range at 20khz, log scaled
    local x=math.log(A.p.tone/40)/math.log(20000/40)
    return util.clamp(x,0,1)*A.p.crow_range
  end
  return nil
end

function Outs.init(A)
  A.jf_last={}
  A.jf_time={}
  A.crow_last={}
  if crow and crow.ii then
    crow.ii.pullup(true)
  end
  Outs.jf_mode(A)
end

function Outs.jf_mode(A)
  if crow and crow.ii and crow.ii.jf then
    local hub=A.hub_api and A.hub_api.owns_jf()
    crow.ii.jf.mode((A.p.jf or hub) and 1 or 0)
  end
end

function Outs.tick(A)
  if not crow then return end
  -- crow outputs
  for o=1,4 do
    local s=A.p.crow_src[o]
    local v=src_value(A,s)
    if A.hub_api and A.hub_api.owns_crow(o) then v=nil end
    if v~=nil then
      v=util.round(v,0.005)
      if A.crow_last[o]~=v then
        A.crow_last[o]=v
        crow.output[o].slew=A.p.crow_slew
        crow.output[o].volts=v
      end
    end
  end
  -- just friends plays a voice's interval whenever it changes
  local hub_jf=A.hub_api and A.hub_api.owns_jf()
  if A.p.jf and not hub_jf and crow.ii and crow.ii.jf and not A.recording then
    for i=1,6 do
      local v=A.voice[i]
      local semi=v.semi_calc
      local ready=(A.real_t or 0)-(A.jf_time[i] or -1)>=0.35
      if semi~=nil and A.jf_last[i]~=semi and not v.mute and ready then
        A.jf_time[i]=A.real_t or 0
        if A.jf_last[i]~=nil then
          local note=A.p.root-60+semi
          local vel=util.clamp(v.level.calc,0.1,1)*A.p.jf_level
          crow.ii.jf.play_note(note/12,vel)
        end
        A.jf_last[i]=semi
      end
    end
  end
end

-- strike one jf note per voice (used when a recording finishes)
function Outs.jf_chord(A)
  if A.hub_api and A.hub_api.owns_jf() then return end
  if not (A.p.jf and crow and crow.ii and crow.ii.jf) then return end
  for i=1,6 do
    local v=A.voice[i]
    if not v.mute and v.level.set>0.2 then
      local semi=Harmony.semitone(A.p.harmony,v.idx)
      crow.ii.jf.play_note((A.p.root-60+semi)/12,A.p.jf_level*0.7)
    end
  end
end

----------------------------------------------------------
-- bounce: record norns' main output to a wav for packs

local BOUNCE_DIR=_path.audio.."atmos/"

function Outs.bounce_name(A)
  local MusicUtil=require("musicutil")
  local key=MusicUtil.note_num_to_name(A.p.root,false)
  local hname=Harmony.sets[A.p.harmony].name
  local bpm=math.floor(clock.get_tempo()+0.5)
  return string.format("atmos_%dbpm_%s-%s_%s.wav",bpm,key,hname,os.date("%y%m%d-%H%M%S"))
end

function Outs.bounce_start(A)
  if A.bouncing then return end
  os.execute("mkdir -p "..BOUNCE_DIR)
  A.bounce_file=BOUNCE_DIR..Outs.bounce_name(A)
  audio.tape_record_open(A.bounce_file)
  audio.tape_record_start()
  A.bouncing=true
  A.bounce_t=0
end

function Outs.bounce_stop(A)
  if not A.bouncing then return end
  audio.tape_record_stop()
  A.bouncing=false
  A.last_bounce=A.bounce_file
end

function Outs.bounce_toggle(A)
  if A.bouncing then Outs.bounce_stop(A) else Outs.bounce_start(A) end
end

return Outs
