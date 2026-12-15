-- atmos v0.2.0 (hub)
-- melt anything into weather
--
-- six voices smear one buffer
-- at tuned speeds, drifting
-- levels, pans and loops.
-- built from barcode (schollz).
--
-- grid is the main surface.
-- see README for the map.
--
-- grid row 7 key 4: hub page
--
-- K1 hold: shift
-- K2 freeze   K3 record
-- s+K2 buffer s+K3 undo/clear
-- E1 level    E2 tone  E3 move
-- s+E1 wash   s+E2 harmony
-- s+E3 key

local Formatters=require 'formatters'
local MusicUtil=require 'musicutil'

local Harmony=include("lib/harmony")
local Smear=include("lib/smear")
local Outs=include("lib/outs")
local Grid=include("lib/gridctl")
local Hub=include("lib/hub")

local TICK=1/10
local FPS=15

A={
  buffer=1,
  buffer_size={60,60},
  buffer_size_last={60,60},
  has_recorded={false,false},
  recording=false,
  rec_time=0,
  undoed=true,
  freeze=false,
  bouncing=false,
  t=0,
  real_t=0,
  p={}, -- live copy of params
}

local shift=false
local message=""
local message_t=0

local function msg(s)
  message=s
  message_t=1.2
end

----------------------------------------------------------
-- actions shared by keys, grid and params

function A.start_rec()
  Smear.start_rec(A)
  if params:get("atmos_recording")~=1 then params:set("atmos_recording",1,true) end
end

function A.stop_rec()
  Smear.stop_rec(A)
  if params:get("atmos_recording")~=0 then params:set("atmos_recording",0,true) end
end

function A.undo()
  if Smear.undo(A) then Hub.on_undo() msg("undo") end
end

function A.clear()
  Smear.clear(A)
  Hub.on_clear()
  msg("cleared "..(A.buffer==1 and "A" or "B"))
end

function A.set_buffer(b)
  if A.buffer==b then return end
  Smear.set_buffer(A,b)
  msg("buffer "..(b==1 and "A" or "B"))
end

A.on_record_start=function()
  Hub.on_rec_start()
end

A.on_record_done=function()
  Hub.on_rec_stop()
  Outs.jf_chord(A)
end

----------------------------------------------------------
-- params

local function p_set(key)
  return function(v) A.p[key]=v end
end

-- wash drives norns' system reverb (softcut input), so the
-- PARAMETERS > REVERB menu stays in step with the grid
function set_wash(v)
  local ok=pcall(function()
    if v>0 and params:get("reverb")~=2 then params:set("reverb",2) end
    params:set("rev_cut_input",v>0 and 20*math.log(v,10) or -math.huge)
  end)
  if not ok then
    if v>0 then audio.rev_on() end
    audio.level_cut_rev(v)
  end
end

local function add_params()
  params:add_separator("atmos_sep_main","atmos")

  params:add{type="binary",id="atmos_recording",name="record",behavior="toggle",allow_pmap=true,
    action=function(v)
    if not A.ready then return end
    if v==1 then Smear.start_rec(A) else Smear.stop_rec(A) end
  end}
  params:add_taper("atmos_master","level",0,1,1,0)
  params:set_action("atmos_master",p_set("master"))
  params:add_option("atmos_harmony","harmony",Harmony.names(),4)
  params:set_action("atmos_harmony",function(v) A.p.harmony=v if A.voice then Smear.retune(A) end end)
  params:add_number("atmos_root","key",24,72,48,function(p) return MusicUtil.note_num_to_name(p:get(),true) end)
  params:set_action("atmos_root",p_set("root"))
  params:add_number("atmos_wander","pitch wander",0,3,0)
  params:set_action("atmos_wander",p_set("wander"))
  params:add_control("atmos_warp","tape warp",controlspec.new(0,40,"lin",0.5,8,"cents"))
  params:set_action("atmos_warp",p_set("warp"))

  params:add_separator("atmos_sep_tone","tone")
  params:add_control("atmos_tone","tone",controlspec.new(100,20000,"exp",0,5000,"Hz"),Formatters.format_freq)
  params:set_action("atmos_tone",p_set("tone"))
  params:add_control("atmos_drift","tone drift",controlspec.new(0,2,"lin",0.05,0.5,"oct"))
  params:set_action("atmos_drift",p_set("drift"))
  params:add_control("atmos_reso","resonance",controlspec.new(0.1,1,"lin",0,0.5,""))
  params:set_action("atmos_reso",function(v) for i=1,6 do softcut.post_filter_rq(i,v) end end)
  params:add_control("atmos_wash","wash (reverb)",controlspec.new(0,1,"lin",0.01,0.15,""))
  params:set_action("atmos_wash",function(v)
    A.p.wash=v
    if not A.ready then return end
    set_wash(v)
  end)

  params:add_separator("atmos_sep_motion","motion")
  params:add_control("atmos_movement","movement",controlspec.new(0.25,4,"exp",0,1,"x"))
  params:set_action("atmos_movement",p_set("movement"))
  params:add_option("atmos_sync","clock sync",{"off","on"},1)
  params:set_action("atmos_sync",function(v) A.p.sync=(v==2) end)
  params:add_control("atmos_glide","glide",controlspec.new(0,10,"lin",0.01,1,"s"))
  params:set_action("atmos_glide",function(v) A.p.glide=v if A.voice then Smear.update_slews(A) end end)
  params:add_control("atmos_level_slew","level slew",controlspec.new(0,10,"lin",0.01,1,"s"))
  params:set_action("atmos_level_slew",function(v) A.p.level_slew=v if A.voice then Smear.update_slews(A) end end)

  params:add_separator("atmos_sep_record","record")
  params:add_taper("atmos_rec_level","rec level",0,1,1,0)
  params:set_action("atmos_rec_level",function(v) A.p.rec_level=v softcut.rec_level(1,v) end)
  params:add_taper("atmos_overdub","overdub (pre level)",0,1,1,0)
  params:set_action("atmos_overdub",function(v) A.p.overdub=v softcut.pre_level(1,v) end)
  params:add{type="binary",id="atmos_clear",name="clear buffer",behavior="trigger",allow_pmap=true,
    action=function() if A.ready then A.clear() end end}
  params:add_file("atmos_import1","load sample to A")
  params:set_action("atmos_import1",function(f) Smear.import(A,f,1) end)
  params:add_file("atmos_import2","load sample to B")
  params:set_action("atmos_import2",function(f) Smear.import(A,f,2) end)
  params:add{type="binary",id="atmos_bounce",name="bounce to wav",behavior="trigger",allow_pmap=true,
    action=function() if A.ready then Outs.bounce_toggle(A) end end}

  params:add_group("atmos_crow_group","crow + just friends",8)
  A.p.crow_src={1,1,1,1}
  for o=1,4 do
    params:add_option("atmos_crow"..o,"crow out "..o,Outs.crow_sources,1)
    params:set_action("atmos_crow"..o,function(v) A.p.crow_src[o]=v end)
  end
  params:add_control("atmos_crow_range","crow range",controlspec.new(1,10,"lin",0.5,5,"v"))
  params:set_action("atmos_crow_range",p_set("crow_range"))
  params:add_control("atmos_crow_slew","crow slew",controlspec.new(0,2,"lin",0.01,0.1,"s"))
  params:set_action("atmos_crow_slew",p_set("crow_slew"))
  params:add_option("atmos_jf","just friends",{"off","on"},1)
  params:set_action("atmos_jf",function(v) A.p.jf=(v==2) Outs.jf_mode(A) end)
  params:add_control("atmos_jf_level","jf velocity",controlspec.new(0.5,8,"lin",0.1,3,"v"))
  params:set_action("atmos_jf_level",p_set("jf_level"))
end

----------------------------------------------------------

function init()
  -- defaults before params bang, so actions can read A.p
  A.p={master=1,harmony=4,root=48,wander=0,warp=8,tone=5000,drift=0.5,wash=0.15,
    movement=1,sync=false,glide=1,level_slew=1,rec_level=1,overdub=1,
    crow_src={1,1,1,1},crow_range=5,crow_slew=0.1,jf=false,jf_level=3}
  add_params()
  Hub.add_params(A)
  A.hub_api=Hub
  Smear.init(A)
  Outs.init(A)
  Hub.init(A)
  params:bang()
  Grid.init(A,Smear,Outs,Hub)
  A.ready=true
  set_wash(A.p.wash)

  tick_metro=metro.init(function()
    A.beat_sec=clock.get_beat_sec()
    Smear.tick(A,TICK)
    Outs.tick(A)
    if A.bouncing then A.bounce_t=(A.bounce_t or 0)+TICK end
    if message_t>0 then message_t=message_t-TICK end
  end,TICK,-1)
  tick_metro:start()

  draw_metro=metro.init(function()
    redraw()
    Grid.redraw()
  end,1/FPS,-1)
  draw_metro:start()
end

function cleanup()
  if A.bouncing then Outs.bounce_stop(A) end
  Hub.cleanup()
  softcut.poll_stop_phase()
end

----------------------------------------------------------
-- norns keys + encoders

function key(n,z)
  if n==1 then shift=(z==1) return end
  if z==0 then return end
  if A.recording and n==3 then A.stop_rec() return end
  if not shift then
    if n==2 then
      A.freeze=not A.freeze
      msg(A.freeze and "frozen" or "moving")
    elseif n==3 then
      A.start_rec()
    end
  else
    if n==2 then
      A.set_buffer(3-A.buffer)
    elseif n==3 then
      if A.undoed then A.clear() else A.undo() end
    end
  end
end

function enc(n,d)
  if not shift then
    if n==1 then
      if A.recording then params:delta("atmos_rec_level",d) else params:delta("atmos_master",d) end
    elseif n==2 then
      params:delta("atmos_tone",d)
    elseif n==3 then
      params:delta("atmos_movement",d)
    end
  else
    if n==1 then
      params:delta("atmos_wash",d)
    elseif n==2 then
      params:delta("atmos_harmony",d)
      msg(Harmony.sets[A.p.harmony].name)
    elseif n==3 then
      params:delta("atmos_root",d)
      msg("key "..MusicUtil.note_num_to_name(A.p.root,false))
    end
  end
end

----------------------------------------------------------
-- screen: six strata of mist

local X0,X1=4,124

local function fmt_hz(hz)
  if hz>=1000 then return string.format("%.1fk",hz/1000) end
  return string.format("%d",math.floor(hz))
end

function redraw()
  screen.clear()
  screen.aa(0)
  screen.font_face(1)
  screen.font_size(8)

  -- header
  screen.level(A.has_recorded[A.buffer] and 15 or 4)
  screen.move(X0,7)
  screen.text("atmos")
  screen.level(4)
  screen.move(32,7)
  screen.text(A.buffer==1 and "A" or "B")
  local right=MusicUtil.note_num_to_name(A.p.root,false).." "..Harmony.sets[A.p.harmony].name
  if A.p.sync then right="sync "..right end
  if A.p.hub and (A.p.hub[1].on or A.p.hub[2].on) then right="hub "..right end
  if A.freeze then right="frz "..right end
  screen.move(X1,7)
  screen.text_right(right)

  -- voices
  local bs=Smear.size(A)
  local w=X1-X0
  for i=1,6 do
    local v=A.voice[i]
    local y=12+i*7
    local xs=X0+w*(v.ls_calc or 0)/bs
    local xe=X0+w*(v.le_calc or bs)/bs
    screen.level(v.pinned and 4 or 1)
    screen.move(xs,y)
    screen.line(math.max(xs+1,xe),y)
    screen.stroke()
    if not v.mute then
      local lvl=v.level.calc*A.p.master
      local x=X0+w*util.clamp((v.pos or 0)/bs,0,1)
      local dir=v.dir or 1
      -- trail of mist behind the playhead
      for k=1,6 do
        screen.level(math.max(1,math.floor(lvl*12)-k*2))
        screen.pixel(x-dir*k*2,y-1)
        screen.fill()
      end
      screen.level(math.max(2,math.floor(3+12*lvl)))
      screen.rect(x-1,y-2,3,3)
      screen.fill()
    end
  end

  -- footer
  screen.level(3)
  screen.move(X0,63)
  screen.text("tone "..fmt_hz(A.p.tone))
  screen.move(64,63)
  screen.text_center(string.format("move %.2gx",A.p.movement))
  screen.move(X1,63)
  screen.text_right(string.format("wash %d",math.floor(A.p.wash*100)))

  -- overlays
  if A.recording then
    overlay(string.format("rec %s %.1fs",A.buffer==1 and "A" or "B",A.rec_time),true)
  elseif A.bouncing then
    overlay(string.format("bounce %ds",math.floor(A.bounce_t or 0)),false)
  elseif message_t>0 then
    overlay(message,false)
  end
  screen.update()
end

function overlay(s,hot)
  local wdt=screen.text_extents(s)+10
  local x,y=64,28
  screen.level(0)
  screen.rect(x-wdt/2,y,wdt,11)
  screen.fill()
  screen.level(hot and 15 or 8)
  screen.rect(x-wdt/2,y,wdt,11)
  screen.stroke()
  screen.move(x,y+8)
  screen.text_center(s)
end
