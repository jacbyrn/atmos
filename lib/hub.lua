-- hub: atmos plays your modular
--
-- one REC press captures the audio (smeared by
-- the six voices, as always) and the notes you
-- played, from MIDI (MOX8) or pitch-tracked audio.
--
-- PHRASE SMEAR: just friends and crow each follow
-- one or more smear voices. they play the part of
-- the phrase that voice is scanning, at its speed,
-- direction and interval. a -24 voice plays your
-- phrase two octaves down at a quarter speed, so
-- the modular becomes extra smear voices.
--
-- WEATHER blends from the exact phrase (0) toward
-- the key + harmony (1): notes get swapped for
-- chord tones, and voices that shift interval
-- strike chord tones of their own.
--
-- ECHO doubles what you play live instead,
-- shifted by octave and delayed by beats.

local Harmony=include("lib/harmony")

local Hub={}

local DT=1/50          -- scheduler rate
local MAX_EVENTS=512   -- per phrase
local MAX_DUR=8        -- longest note a destination will hold (s)
local NUMV=6

Hub.DEST={
  {id="jf",   name="just friends", kind="jf",   follow={false,false,true,false,true,true}, oct=0},
  {id="crow", name="crow cv",      kind="crow", follow={false,false,false,true,false,false}, oct=0},
}
Hub.MODES={"smear","echo","both"}
Hub.DELAYS={0,0.25,0.5,0.75,1,1.5,2,3,4}
Hub.DELAY_NAMES={"0","1/4","1/2","3/4","1","1.5","2","3","4"}
Hub.QUANT={0,1/16,1/8,1/4}
Hub.QUANT_NAMES={"off","1/16","1/8","1/4"}

local A
local midi_in
local pitch_poll,amp_poll
local queue={}       -- quantized notes waiting for the clock
local held_live={}   -- echo notes still sounding
local vstate={}      -- per smear voice: playhead + last interval

local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end

----------------------------------------------------------
-- phrase storage: one phrase per atmos buffer.
-- events are {t=seconds into the buffer, note=, vel=0..1, dur=s}

local function new_phrase() return {events={},open={}} end

local function phrase() return A.hub.phrase[A.buffer] end

-- seconds since REC was pressed = position in the buffer
local function rec_t() return util.time()-(A.hub.rec_start or util.time()) end

local function rec_note_on(note,vel)
  if not A.recording then return end
  local ph=A.hub.rec
  if not ph or #ph.events>=MAX_EVENTS then return end
  local ev={t=rec_t(),note=note,vel=vel,dur=0.25}
  table.insert(ph.events,ev)
  ph.open[note]=ev
end

local function rec_note_off(note)
  local ph=A.hub.rec
  if not ph then return end
  local ev=ph.open[note]
  if ev then
    ev.dur=math.max(0.03,rec_t()-ev.t)
    ph.open[note]=nil
  end
end

----------------------------------------------------------
-- weather: a chord tone from the current key + harmony,
-- in the same register as `near`

function Hub.chord_tone(near)
  local st=Harmony.sets[A.p.harmony].st
  local pc=A.p.root+st[math.random(#st)]
  local k=math.floor((near-pc)/12+0.5)
  return pc+12*k
end

local function weather(note)
  if math.random()<A.p.hub_weather then return Hub.chord_tone(note) end
  return note
end

----------------------------------------------------------
-- sending

local function crow_base() return A.p.hub_crow_pair==1 and 1 or 3 end

local function dest_note_on(d,note,vel,dur)
  note=clamp(math.floor(note+0.5),0,127)
  vel=clamp(vel,0,1)
  dur=clamp(dur,0.03,MAX_DUR)
  if d.kind=="jf" then
    if crow and crow.ii and crow.ii.jf then
      crow.ii.jf.play_note((note-60)/12,vel*A.p.jf_level)
    end
  elseif d.kind=="crow" then
    if not crow then return end
    local o=crow_base()
    crow.output[o].slew=A.p.hub_crow_glide
    crow.output[o].volts=(note-60)/12
    crow.output[o+1].volts=math.max(1,vel*A.p.hub_crow_gate)
    local id=(A.hub.crow_id or 0)+1
    A.hub.crow_id=id
    clock.run(function()
      clock.sleep(dur)
      -- only close the gate if no newer note took over
      if A.hub.crow_id==id then crow.output[o+1].volts=0 end
    end)
  end
end

local function fire(d,note,vel,dur)
  if Hub.QUANT[A.p.hub_quant]>0 then
    table.insert(queue,{d=d,note=note,vel=vel,dur=dur})
  else
    dest_note_on(d,note,vel,dur)
  end
end

function Hub.panic()
  queue={}
  held_live={}
  if crow then
    local o=crow_base()
    A.hub.crow_id=(A.hub.crow_id or 0)+1
    crow.output[o+1].volts=0
  end
end

----------------------------------------------------------
-- live input (midi or pitch tracking)

local function release(h)
  if h.d.kind=="crow" and crow and A.hub.crow_id==h.id then
    crow.output[crow_base()+1].volts=0
  end
end

-- echo: double the live notes, shifted and delayed. note-offs are
-- delayed by the same amount so held notes keep their length.
local function echo(note,vel,on)
  for i,d in ipairs(Hub.DEST) do
    local s=A.p.hub[i]
    if s.on and s.mode>=2 then
      local key=i..":"..note
      local delay=Hub.DELAYS[s.delay]*(A.beat_sec or 0.5)
      clock.run(function()
        if delay>0 then clock.sleep(delay) end
        if on then
          local n=weather(note)+12*s.oct
          dest_note_on(d,n,vel,MAX_DUR)
          held_live[key]={d=d,id=A.hub.crow_id}
        elseif held_live[key] then
          release(held_live[key])
          held_live[key]=nil
        end
      end)
    end
  end
end

local function note_in(note,vel,on)
  A.hub.last_in=A.real_t or 0
  if on then rec_note_on(note,vel) else rec_note_off(note) end
  echo(note,vel,on)
end
Hub.note_in=note_in

local function midi_event(data)
  if A.p.hub_source~=1 then return end
  local msg=midi.to_msg(data)
  if A.p.hub_in_ch>0 and msg.ch~=A.p.hub_in_ch then return end
  if msg.type=="note_on" and msg.vel>0 then
    note_in(msg.note,msg.vel/127,true)
  elseif msg.type=="note_off" or (msg.type=="note_on" and msg.vel==0) then
    note_in(msg.note,0,false)
  end
end

-- pitch tracking: mono only. a note starts when the input is loud
-- and the pitch holds steady, and ends when it drops or moves.
local pt={note=nil,cand=nil,count=0,amp=0,hz=0}
Hub.pt=pt

local function pitch_step()
  if A.p.hub_source~=2 then
    if pt.note then note_in(pt.note,0,false) pt.note=nil end
    return
  end
  local loud=pt.amp>A.p.hub_gate
  local n=nil
  if loud and pt.hz>30 and pt.hz<4200 then
    n=math.floor(12*math.log(pt.hz/440)/math.log(2)+69.5)
  end
  if n and n==pt.cand then pt.count=pt.count+1 else pt.cand=n pt.count=0 end
  if pt.note and (not loud or (n and n~=pt.note and pt.count>=2)) then
    note_in(pt.note,0,false)
    pt.note=nil
  end
  if not pt.note and n and pt.count>=2 then
    pt.note=n
    note_in(n,clamp(pt.amp*4,0.3,1),true)
  end
end

----------------------------------------------------------
-- the smear follower. each voice gets a playhead that tracks
-- its softcut position; notes it crosses go to every
-- destination following that voice.

local function spans(prev,cur,dir,ls,le)
  if dir>0 then
    if cur>=prev then return {{prev,cur}} end
    return {{prev,le},{ls,cur}}
  else
    if cur<=prev then return {{cur,prev}} end
    return {{ls,prev},{cur,le}}
  end
end

local function followers(vi)
  local list={}
  for i,d in ipairs(Hub.DEST) do
    local s=A.p.hub[i]
    if s.on and s.mode~=2 and s.follow[vi] then table.insert(list,i) end
  end
  return list
end

local function follow_step(dt)
  if A.recording or A.freeze then return end
  local ph=phrase()
  for vi=1,NUMV do
    local v=A.voice[vi]
    local st=vstate[vi]
    local who=followers(vi)
    if #who>0 and v and not v.mute then
      local semi=v.semi_calc or 0
      local ratio=Harmony.ratio(semi)
      local dir=v.dir or 1
      local ls=v.ls_calc or 0
      local le=math.max(ls+0.05,v.le_calc or 1)
      if st.pos==nil or math.abs((v.pos or 0)-st.pos)>math.max(0.3,ratio*0.15) then
        st.pos=clamp(v.pos or ls,ls,le)
      end
      local prev=st.pos
      local cur=prev+dir*ratio*dt
      if cur>=le then cur=ls+(cur-le) elseif cur<ls then cur=le-(ls-cur) end
      st.pos=cur
      local lvl=v.level.calc or 1
      local dyn=1-A.p.hub_dyn+A.p.hub_dyn*lvl
      if ph and #ph.events>0 then
        for _,span in ipairs(spans(prev,cur,dir,ls,le)) do
          for _,ev in ipairs(ph.events) do
            if ev.t>=span[1] and ev.t<span[2] then
              local base=weather(ev.note)
              for _,i in ipairs(who) do
                local s=A.p.hub[i]
                local n=base+12*s.oct+(s.transpose==1 and semi or 0)
                fire(Hub.DEST[i],n,ev.vel*dyn,ev.dur/ratio)
              end
            end
          end
        end
      end
      -- weather strikes: an interval shift plays a chord tone
      if st.semi~=nil and st.semi~=semi and A.p.hub_weather>0 then
        local now=A.real_t or 0
        if now-(st.strike or -1)>=0.35 and math.random()<A.p.hub_weather then
          st.strike=now
          local n=Hub.chord_tone(A.p.root+semi)
          for _,i in ipairs(who) do
            fire(Hub.DEST[i],n+12*A.p.hub[i].oct,0.6*dyn,1.5)
          end
        end
      end
      st.semi=semi
    else
      st.pos=nil
      st.semi=nil
    end
  end
end
Hub.follow_step=follow_step

----------------------------------------------------------
-- hooks called by atmos

function Hub.on_rec_start()
  A.hub.rec_start=util.time()
  local old=phrase()
  A.hub.undo[A.buffer]=old
  A.hub.rec=new_phrase()
  if A.p.overdub>0.5 and old then
    for _,ev in ipairs(old.events) do
      table.insert(A.hub.rec.events,{t=ev.t,note=ev.note,vel=ev.vel,dur=ev.dur})
    end
  end
  if pt.note then rec_note_on(pt.note,0.7) end
end

function Hub.on_rec_stop()
  local ph=A.hub.rec
  if not ph then return end
  for _,ev in pairs(ph.open) do ev.dur=math.max(0.03,rec_t()-ev.t) end
  ph.open={}
  table.sort(ph.events,function(a,b) return a.t<b.t end)
  A.hub.phrase[A.buffer]=ph
  A.hub.rec=nil
  for vi=1,NUMV do vstate[vi].pos=nil end
end

function Hub.on_undo()
  A.hub.phrase[A.buffer]=A.hub.undo[A.buffer] or new_phrase()
  A.hub.undo[A.buffer]=nil
end

function Hub.on_clear()
  A.hub.phrase[A.buffer]=new_phrase()
  Hub.panic()
end

function Hub.events()
  local ph=phrase()
  return ph and ph.events or {}
end

function Hub.playhead(vi)
  return vstate[vi] and vstate[vi].pos
end

----------------------------------------------------------
-- params

local function port_name(p)
  local vp=midi.vports and midi.vports[p]
  local n=vp and vp.name or "none"
  return p..": "..n
end

local PER_DEST=6+NUMV

function Hub.add_params(state)
  A=state
  A.p.hub={}
  for i,d in ipairs(Hub.DEST) do
    local f={}
    for vi=1,NUMV do f[vi]=d.follow[vi] end
    A.p.hub[i]={on=false,mode=1,follow=f,oct=d.oct,transpose=1,delay=1}
  end
  params:add_group("atmos_hub_group","hub",5+#Hub.DEST*PER_DEST+7)
  params:add_option("atmos_hub_source","notes from",{"midi","audio pitch"},1)
  params:set_action("atmos_hub_source",function(v) A.p.hub_source=v end)
  params:add_number("atmos_hub_in","midi in",1,16,1,function(p) return port_name(p:get()) end)
  params:set_action("atmos_hub_in",function(v)
    if midi_in then midi_in.event=nil end
    midi_in=midi.connect(v)
    midi_in.event=midi_event
  end)
  params:add_number("atmos_hub_in_ch","midi in ch",0,16,0,function(p)
    return p:get()==0 and "all" or tostring(p:get()) end)
  params:set_action("atmos_hub_in_ch",function(v) A.p.hub_in_ch=v end)
  params:add_control("atmos_hub_gate","pitch gate",controlspec.new(0.005,0.5,"exp",0,0.04,""))
  params:set_action("atmos_hub_gate",function(v) A.p.hub_gate=v end)
  params:add_control("atmos_hub_weather","weather",controlspec.new(0,1,"lin",0.01,0,""))
  params:set_action("atmos_hub_weather",function(v) A.p.hub_weather=v end)

  for i,d in ipairs(Hub.DEST) do
    local pre="atmos_hub_"..d.id.."_"
    params:add_separator(pre.."sep",d.name)
    params:add_option(pre.."on","on",{"off","on"},1)
    params:set_action(pre.."on",function(v)
      A.p.hub[i].on=(v==2)
      if d.kind=="jf" then Hub.jf_mode() end
    end)
    params:add_option(pre.."mode","mode",Hub.MODES,1)
    params:set_action(pre.."mode",function(v) A.p.hub[i].mode=v end)
    for vi=1,NUMV do
      params:add_option(pre.."v"..vi,"follows voice "..vi,{"no","yes"},d.follow[vi] and 2 or 1)
      params:set_action(pre.."v"..vi,function(v) A.p.hub[i].follow[vi]=(v==2) end)
    end
    params:add_number(pre.."oct","octave",-3,3,d.oct)
    params:set_action(pre.."oct",function(v) A.p.hub[i].oct=v end)
    params:add_option(pre.."transpose","pitch",{"voice interval","as played"},1)
    params:set_action(pre.."transpose",function(v) A.p.hub[i].transpose=v end)
    params:add_option(pre.."delay","echo delay (beats)",Hub.DELAY_NAMES,1)
    params:set_action(pre.."delay",function(v) A.p.hub[i].delay=v end)
  end

  params:add_separator("atmos_hub_sep_all","all")
  params:add_option("atmos_hub_quant","quantize",Hub.QUANT_NAMES,1)
  params:set_action("atmos_hub_quant",function(v) A.p.hub_quant=v end)
  params:add_control("atmos_hub_dyn","dynamics",controlspec.new(0,1,"lin",0.01,0.6,""))
  params:set_action("atmos_hub_dyn",function(v) A.p.hub_dyn=v end)
  params:add_option("atmos_hub_crow_pair","crow cv outs",{"1 pitch + 2 gate","3 pitch + 4 gate"},2)
  params:set_action("atmos_hub_crow_pair",function(v) A.p.hub_crow_pair=v end)
  params:add_control("atmos_hub_crow_gate","crow gate",controlspec.new(1,10,"lin",0.5,5,"v"))
  params:set_action("atmos_hub_crow_gate",function(v) A.p.hub_crow_gate=v end)
  params:add_control("atmos_hub_crow_glide","crow glide",controlspec.new(0,1,"lin",0.01,0,"s"))
  params:set_action("atmos_hub_crow_glide",function(v) A.p.hub_crow_glide=v end)
  params:add{type="binary",id="atmos_hub_panic",name="all notes off",behavior="trigger",
    action=function() if A.hub then Hub.panic() end end}
end

function Hub.jf_mode()
  if not (crow and crow.ii and crow.ii.jf) then return end
  local on=A.p.jf or (A.p.hub and A.p.hub[1].on)
  crow.ii.jf.mode(on and 1 or 0)
end

-- crow outputs the hub owns right now (outs.lua leaves them alone)
function Hub.owns_crow(o)
  if not (A.p.hub and A.p.hub[2].on) then return false end
  local base=crow_base()
  return o==base or o==base+1
end

-- outs.lua's own "play jf when a voice moves" steps aside
-- while jf is a hub destination
function Hub.owns_jf()
  return A.p.hub and A.p.hub[1].on or false
end

----------------------------------------------------------

function Hub.init(state)
  A=state
  A.hub={phrase={new_phrase(),new_phrase()},undo={}}
  for vi=1,NUMV do vstate[vi]={} end
  local defaults={hub_source=1,hub_in_ch=0,hub_gate=0.04,hub_weather=0,hub_quant=1,
    hub_dyn=0.6,hub_crow_pair=2,hub_crow_gate=5,hub_crow_glide=0}
  for k,v in pairs(defaults) do if A.p[k]==nil then A.p[k]=v end end

  if poll then
    pitch_poll=poll.set("pitch_in_l",function(hz) pt.hz=hz or 0 end)
    amp_poll=poll.set("amp_in_l",function(a) pt.amp=a or 0 end)
    if pitch_poll then pitch_poll.time=DT*2 pitch_poll:start() end
    if amp_poll then amp_poll.time=DT*2 amp_poll:start() end
  end

  local last=util.time()
  Hub.metro=metro.init(function()
    local now=util.time()
    local dt=clamp(now-last,0,0.1)
    last=now
    pitch_step()
    follow_step(dt)
  end,DT,-1)
  Hub.metro:start()

  -- quantized notes land on the next clock division
  Hub.qclock=clock.run(function()
    while true do
      local q=Hub.QUANT[A.p.hub_quant]
      clock.sync(q>0 and q*4 or 1/4)
      if #queue>0 then
        local list=queue
        queue={}
        local seen={}
        for _,e in ipairs(list) do
          local k=e.d.id..":"..math.floor(e.note+0.5)
          if not seen[k] then
            seen[k]=true
            dest_note_on(e.d,e.note,e.vel,e.dur)
          end
        end
      end
    end
  end)
end

function Hub.cleanup()
  Hub.panic()
  if pitch_poll then pitch_poll:stop() end
  if amp_poll then amp_poll:stop() end
end

return Hub
