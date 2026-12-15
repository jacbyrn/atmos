-- smear: six softcut voices replaying one buffer
-- at different levels, pans, tuned speeds,
-- directions and loop windows, each moved by
-- its own slow lfo.
--
-- the lfo shapes come straight from barcode
-- (schollz), so the core melt is the same.
-- atmos adds tuned intervals, tape warp, per
-- voice darkness, pinned loops and mutes.

local Harmony=include("lib/harmony")

local Smear={}

local NUM=6
local MAX_LEN=60   -- seconds per buffer
local UNDO_AT=62   -- undo copy lives at 62..122s

-- barcode's starting mix
local START={
  level={0.6,0.6,1.0,1.0,0.1,0.05},
  pan={0.4,0.5,0.6,0.7,0.8,0.8},
  semi={0,-36,-24,-12,12,24},
}

local function rnd_low() return math.random(20,40) end
local function rnd_med() return math.random(10,20) end

local function new_lfo(period)
  return {period=period,offset=math.random()*60,lfo=0}
end

local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end
local function round(x) return x>=0 and math.floor(x+0.5) or math.ceil(x-0.5) end
Smear.round=round
Smear.clamp=clamp

-- sent-value cache so we only talk to softcut when something moved
local sent={}
local function send(fn,name,i,v,eps)
  local key=name..i
  local last=sent[key]
  if last==nil or math.abs(last-v)>(eps or 0.0005) then
    sent[key]=v
    fn(i,v)
  end
end
local function forget(i)
  for _,n in ipairs({"level","pan","rate","ls","le","fc"}) do sent[n..i]=nil end
end

function Smear.new_voice(i)
  local v={
    level={set=START.level[i],adj=0,calc=START.level[i]},
    pan={set=START.pan[i],adj=0,calc=0},
    lv=new_lfo(rnd_low()),
    pn=new_lfo(rnd_med()),
    dr=new_lfo(rnd_low()),
    ls=new_lfo(rnd_low()),
    le=new_lfo(rnd_low()),
    pt=new_lfo(rnd_low()), -- pitch wander
    wp=new_lfo(math.random(3,8)), -- tape warp, in real seconds
    tn=new_lfo(math.random(15,45)), -- tone drift
    semi=START.semi[i], -- home interval in semitones
    idx=1,              -- index into current harmony set
    idx_calc=1,
    dir_mode=1,         -- 1 auto (lfo), 2 forward, 3 reverse
    dir=1,
    pinned=false,pin_s=0,pin_e=1,
    ls_calc=0,le_calc=1,
    mute=false,
    pos=0,
    fc=20000,
  }
  return v
end

function Smear.init(A)
  A.voice={}
  for i=1,NUM do A.voice[i]=Smear.new_voice(i) end
  Smear.retune(A)

  audio.level_adc_cut(1)
  softcut.buffer_clear()
  for i=1,NUM do
    softcut.enable(i,1)
    softcut.buffer(i,A.buffer)
    softcut.loop(i,1)
    softcut.loop_start(i,0)
    softcut.loop_end(i,MAX_LEN)
    softcut.position(i,0)
    softcut.play(i,1)
    softcut.rec(i,0)
    softcut.fade_time(i,0.05)

    softcut.post_filter_dry(i,0.0)
    softcut.post_filter_lp(i,1.0)
    softcut.post_filter_rq(i,0.5)
    softcut.post_filter_fc(i,20000)
    softcut.pre_filter_dry(i,1.0)
    softcut.pre_filter_lp(i,0)
    softcut.pre_filter_fc(i,20000)

    softcut.phase_quant(i,1/20)
  end
  softcut.level_input_cut(1,1,1.0)
  softcut.level_input_cut(2,1,1.0)
  softcut.event_phase(function(i,x)
    if A.voice[i] then A.voice[i].pos=x end
  end)
  softcut.poll_start_phase()
  Smear.update_slews(A)
end

function Smear.update_slews(A)
  for i=1,NUM do
    softcut.rate_slew_time(i,A.p.glide)
    softcut.level_slew_time(i,A.p.level_slew)
    softcut.pan_slew_time(i,A.p.level_slew)
  end
end

-- re-snap each voice's interval into the current harmony set
function Smear.retune(A)
  for i=1,NUM do
    local v=A.voice[i]
    v.idx=Harmony.nearest(A.p.harmony,v.semi)
    v.idx_calc=v.idx
  end
end

function Smear.nudge_pitch(A,i,d)
  local v=A.voice[i]
  v.idx=clamp(v.idx+d,1,Harmony.size(A.p.harmony))
  v.semi=Harmony.semitone(A.p.harmony,v.idx)
end

function Smear.cycle_dir(A,i)
  local v=A.voice[i]
  v.dir_mode=v.dir_mode%3+1
end

function Smear.toggle_mute(A,i)
  A.voice[i].mute=not A.voice[i].mute
end

function Smear.size(A)
  return A.buffer_size[A.buffer]
end

-- lock voice i's loop to [s,e] seconds
function Smear.pin(A,i,s,e)
  local v=A.voice[i]
  if e<s then s,e=e,s end
  local bs=Smear.size(A)
  if A.p.sync and A.beat_sec then
    -- snap length to whole 16th notes so loops groove with the clock
    local q=A.beat_sec/4
    local len=math.max(q,round((e-s)/q)*q)
    e=s+len
  end
  v.pinned=true
  v.pin_s=clamp(s,0,bs)
  v.pin_e=clamp(e,v.pin_s+0.05,bs)
  softcut.loop_start(i,v.pin_s)
  softcut.loop_end(i,v.pin_e)
  softcut.position(i,v.pin_s)
  forget(i)
end

-- let voice i drift again, starting from position `pos`
function Smear.free(A,i,pos)
  local v=A.voice[i]
  v.pinned=false
  if pos then softcut.position(i,clamp(pos,0,Smear.size(A))) end
  forget(i)
end

-- reroll every lfo: a new take on the same recording
function Smear.scramble(A)
  for i=1,NUM do
    local v=A.voice[i]
    v.lv=new_lfo(rnd_low())
    v.pn=new_lfo(rnd_med())
    v.dr=new_lfo(rnd_low())
    v.ls=new_lfo(rnd_low())
    v.le=new_lfo(rnd_low())
    v.pt=new_lfo(rnd_low())
    v.tn=new_lfo(math.random(15,45))
  end
end

local function wave(l,t)
  if l.period==0 then return 1 end
  return math.sin(2*math.pi*t/l.period+l.offset)
end

-- called every tick (dt seconds of real time)
function Smear.tick(A,dt)
  if A.recording then
    A.rec_time=A.rec_time+dt
    if A.rec_time>=MAX_LEN then Smear.stop_rec(A) end
    return
  end

  -- advance the lfo clock (seconds, or beats when synced)
  A.real_t=(A.real_t or 0)+dt
  if not A.freeze then
    if A.p.sync then
      local b=clock.get_beats()
      local db=b-(A.last_beats or b)
      if db<0 or db>4 then db=0 end
      A.t=A.t+db*A.p.movement
      A.last_beats=b
    else
      A.t=A.t+dt*A.p.movement
      A.last_beats=nil
    end
  end

  local t=A.t
  local bs=Smear.size(A)
  local hset=A.p.harmony
  local hsize=Harmony.size(hset)

  for i=1,NUM do
    local v=A.voice[i]
    if not A.freeze then
      v.lv.lfo=math.abs(wave(v.lv,t))
      v.pn.lfo=wave(v.pn,t)
      v.dr.lfo=1+wave(v.dr,t)
      v.ls.lfo=wave(v.ls,t)*bs/2+bs/3
      v.le.lfo=wave(v.le,t)*bs/2+2*bs/3
      v.pt.lfo=wave(v.pt,t)
      v.tn.lfo=wave(v.tn,t)
    end

    -- level
    v.level.calc=clamp(v.level.set*v.lv.lfo+v.level.adj,0,1)
    local lvl=v.mute and 0 or A.p.master*v.level.calc
    send(softcut.level,"level",i,lvl)

    -- pan
    v.pan.calc=clamp(v.pan.set*v.pn.lfo+v.pan.adj,-1,1)
    send(softcut.pan,"pan",i,v.pan.calc,0.01)

    -- direction
    if v.dir_mode==1 then
      -- barcode: lfo between 0 and 2 on top of -1, biased to reverse
      v.dir=(-1+v.dr.lfo)<0.5 and -1 or 1
    elseif v.dir_mode==2 then
      v.dir=1
    else
      v.dir=-1
    end

    -- tuned speed + wander + tape warp
    local wander=round(A.p.wander*v.pt.lfo)
    v.idx_calc=clamp(v.idx+wander,1,hsize)
    local semi=Harmony.semitone(hset,v.idx_calc)
    v.semi_calc=semi
    local cents=A.p.warp*math.sin(2*math.pi*A.real_t/v.wp.period+v.wp.offset)
    send(softcut.rate,"rate",i,v.dir*Harmony.ratio(semi,cents),0.0005)

    -- loop window
    if v.pinned then
      v.ls_calc,v.le_calc=v.pin_s,v.pin_e
    else
      v.ls_calc=clamp(v.ls.lfo,0,2*bs/3)
      v.le_calc=clamp(v.ls_calc+v.le.lfo,math.max(bs/8,v.ls_calc+0.05),bs)
      send(softcut.loop_start,"ls",i,v.ls_calc,0.005)
      send(softcut.loop_end,"le",i,v.le_calc,0.005)
    end

    -- darkness: global tone, drifting per voice by up to `drift` octaves
    v.fc=clamp(A.p.tone*2^(A.p.drift*v.tn.lfo),40,20000)
    send(softcut.post_filter_fc,"fc",i,v.fc,1)
  end
end

----------------------------------------------------------
-- recording (voice 1 records the input, like barcode)

function Smear.start_rec(A)
  if A.recording then return end
  if A.on_record_start then A.on_record_start() end
  A.undoed=false
  softcut.buffer_copy_mono(A.buffer,A.buffer,0,UNDO_AT,MAX_LEN,0,0,0)
  A.recording=true
  A.rec_time=0
  softcut.rate_slew_time(1,0)
  softcut.level(1,A.p.master)
  softcut.rate(1,1)
  softcut.loop_start(1,0)
  softcut.loop_end(1,MAX_LEN)
  softcut.position(1,0)
  softcut.rec_level(1,A.p.rec_level)
  softcut.pre_level(1,A.p.overdub)
  softcut.rec(1,1)
  forget(1)
end

function Smear.stop_rec(A)
  if not A.recording then return end
  A.recording=false
  softcut.rec(1,0)
  softcut.rate_slew_time(1,A.p.glide)
  local b=A.buffer
  A.buffer_size_last[b]=A.buffer_size[b]
  if not A.has_recorded[b] or A.rec_time>A.buffer_size[b] then
    A.buffer_size[b]=math.max(0.25,A.rec_time)
  end
  A.has_recorded[b]=true
  forget(1)
  if A.on_record_done then A.on_record_done() end
end

function Smear.undo(A)
  if A.recording or A.undoed then return false end
  softcut.buffer_copy_mono(A.buffer,A.buffer,UNDO_AT,0,MAX_LEN,0,0,0)
  A.buffer_size[A.buffer]=A.buffer_size_last[A.buffer]
  A.undoed=true
  return true
end

function Smear.clear(A)
  if A.recording then Smear.stop_rec(A) end
  softcut.buffer_clear_channel(A.buffer)
  A.has_recorded[A.buffer]=false
  A.buffer_size[A.buffer]=MAX_LEN
  A.undoed=true
  for i=1,NUM do A.voice[i].pinned=false end
end

function Smear.set_buffer(A,b)
  if A.recording then return end
  A.buffer=b
  for i=1,NUM do
    softcut.buffer(i,b)
    softcut.position(i,0)
    A.voice[i].pinned=false
    forget(i)
  end
  A.t=0
end

function Smear.import(A,file,b)
  if file==nil or file=="" or file=="-" or not util.file_exists(file) then return end
  softcut.buffer_clear_channel(b)
  softcut.buffer_read_mono(file,0,0,MAX_LEN,1,b)
  local _,samples,rate=audio.file_info(file)
  if samples and rate and rate>0 then
    A.buffer_size[b]=math.min(samples/rate,MAX_LEN)
    A.has_recorded[b]=true
  end
end

Smear.NUM=NUM
Smear.MAX_LEN=MAX_LEN

return Smear
