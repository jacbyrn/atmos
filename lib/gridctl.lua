-- gridctl: monome grid (16x8) control for atmos
--
-- rows 1-6  one row per voice
--   cols 1-12  the buffer. playhead is bright, loop dim.
--              hold one key + press another: pin loop there
--              tap one key: free the loop, jump there
--              alt + tap: pin a tiny loop on that step
--   col 13/14  interval down / up (in the harmony set)
--   col 15     direction: auto / forward / reverse
--   col 16     mute (glows with the voice's level)
--              alt + col 16: solo
--
-- row 7  rec . undo . clear(x2) . HUB bufA bufB _
--        freeze scramble wander _ bounce _ sync _ alt
-- row 8  tone (1-6) . _ . movement (8-12) . wash (13-16)
--
-- HUB page (row 7 col 4 flips it; rows 7-8 stay the same)
-- row 1 just friends, row 2 crow cv
--   col 1      on / off
--   col 2      mode: smear (dim) / echo (mid) / both (bright)
--   cols 3-8   which smear voices it follows (toggle, any number)
--   cols 10-16 octave -3 .. +3 (col 13 = 0)
-- row 3  weather (1-8): exact phrase .. key + harmony
-- row 4  quantize off,1/16,1/8,1/4 (1-4) . notes from midi/pitch (6-7)
--        . all notes off (16)
-- row 6  the recorded phrase across the buffer, with the
--        followed voices' playheads. col 16 blinks on notes in.

local Smear,Outs,Hub -- shared module instances, passed in by atmos.lua

local G={}

G.TONE={250,500,1000,2200,5000,20000}
G.MOVE={0.25,0.5,1,2,4}
G.WASH={0,0.15,0.35,0.7}

local STRIP=12
local g
local A
local held={}      -- held strip key per voice row: {col=,used=}
local alt=false
local clear_armed=0 -- real_t when clear was first tapped
local flash={}     -- col -> real_t, short flashes on row 7
local page=1       -- 1 atmos, 2 hub

local function nearest(tbl,x)
  local best,bd=1,math.huge
  for i,v in ipairs(tbl) do
    local d=math.abs(math.log(v)-math.log(math.max(x,1e-6)))
    if v==0 or x==0 then d=math.abs(v-x) end
    if d<bd then best,bd=i,d end
  end
  return best
end

local function col_to_time(c)
  return (c-1)/STRIP*Smear.size(A)
end

local function time_to_col(t)
  local bs=Smear.size(A)
  if bs<=0 then return 1 end
  return util.clamp(math.floor(t/bs*STRIP)+1,1,STRIP)
end

local function voice_key(i,x,z)
  local v=A.voice[i]
  if x<=STRIP then
    if z==1 then
      local h=held[i]
      if h and h.col~=x then
        local a,b=math.min(h.col,x),math.max(h.col,x)
        Smear.pin(A,i,col_to_time(a),col_to_time(b+1))
        h.used=true
      elseif not h then
        held[i]={col=x,used=false}
      end
    else
      local h=held[i]
      if h and h.col==x then
        if not h.used then
          if alt then
            Smear.pin(A,i,col_to_time(x),col_to_time(x+1))
          else
            Smear.free(A,i,col_to_time(x))
          end
        end
        held[i]=nil
      end
    end
    return
  end
  if z==0 then return end
  if x==13 then
    Smear.nudge_pitch(A,i,-1)
  elseif x==14 then
    Smear.nudge_pitch(A,i,1)
  elseif x==15 then
    Smear.cycle_dir(A,i)
  elseif x==16 then
    if alt then
      -- solo: mute everyone else, or unmute all if already soloed
      local solo=not v.mute
      for j=1,6 do
        if j~=i and not A.voice[j].mute then solo=false end
      end
      for j=1,6 do A.voice[j].mute=(not solo) and (j~=i) or false end
    else
      Smear.toggle_mute(A,i)
    end
  end
end

local function global_key(x,z)
  if x==16 then alt=(z==1) return end
  if z==0 then return end
  flash[x]=A.real_t or 0
  if x==1 then
    if A.recording then A.stop_rec() else A.start_rec() end
  elseif x==2 then
    A.undo()
  elseif x==3 then
    local now=A.real_t or 0
    if now-clear_armed<0.6 then
      A.clear()
      clear_armed=-10
    else
      clear_armed=now
    end
  elseif x==4 then
    page=3-page
  elseif x==5 then
    A.set_buffer(1)
  elseif x==6 then
    A.set_buffer(2)
  elseif x==8 then
    A.freeze=not A.freeze
  elseif x==9 then
    Smear.scramble(A)
  elseif x==10 then
    params:set("atmos_wander",(params:get("atmos_wander")+1)%4)
  elseif x==12 then
    Outs.bounce_toggle(A)
  elseif x==14 then
    params:set("atmos_sync",params:get("atmos_sync")==2 and 1 or 2)
  end
end

local function fader_key(x,z)
  if z==0 then return end
  if x<=6 then
    params:set("atmos_tone",G.TONE[x])
  elseif x>=8 and x<=12 then
    params:set("atmos_movement",G.MOVE[x-7])
  elseif x>=13 then
    params:set("atmos_wash",G.WASH[x-12])
  end
end

local HUB_IDS={"jf","crow"}
G.WEATHER={0,0.15,0.3,0.45,0.6,0.75,0.9,1}

local function hub_key(x,y,z)
  if z==0 then return end
  if y<=2 then
    local pre="atmos_hub_"..HUB_IDS[y].."_"
    if x==1 then
      params:set(pre.."on",params:get(pre.."on")==2 and 1 or 2)
    elseif x==2 then
      params:set(pre.."mode",params:get(pre.."mode")%3+1)
    elseif x>=3 and x<=8 then
      local id=pre.."v"..(x-2)
      params:set(id,params:get(id)==2 and 1 or 2)
    elseif x>=10 then
      params:set(pre.."oct",x-13)
    end
  elseif y==3 then
    if x<=8 then params:set("atmos_hub_weather",G.WEATHER[x]) end
  elseif y==4 then
    if x<=4 then
      params:set("atmos_hub_quant",x)
    elseif x==6 or x==7 then
      params:set("atmos_hub_source",x-5)
    elseif x==16 then
      Hub.panic()
      flash[100]=A.real_t or 0
    end
  end
end

function G.key(x,y,z)
  if page==2 and y<=6 then
    hub_key(x,y,z)
  elseif y<=6 then
    voice_key(y,x,z)
  elseif y==7 then
    global_key(x,z)
  elseif y==8 then
    fader_key(x,z)
  end
  G.redraw()
end

local function blink(rate)
  return math.floor((A.real_t or 0)*rate)%2==0
end

function G.redraw()
  if not g or not g.device then return end
  g:all(0)
  local now=A.real_t or 0

  if page==2 then
    G.redraw_hub(now)
  else
  -- voices
  for i=1,6 do
    local v=A.voice[i]
    local a,b=time_to_col(v.ls_calc or 0),time_to_col(math.max(0,(v.le_calc or 0)-0.001))
    for c=a,b do g:led(c,i,v.pinned and 5 or 2) end
    if held[i] then g:led(held[i].col,i,10) end
    local lvl=v.mute and 0 or v.level.calc*A.p.master
    g:led(time_to_col(v.pos or 0),i,v.mute and 3 or math.floor(6+9*lvl))
    local semi=v.semi_calc or 0
    local s=math.min(15,4+math.floor(math.abs(semi)/3))
    g:led(13,i,semi<0 and s or 2)
    g:led(14,i,semi>0 and s or 2)
    g:led(15,i,({3,8,15})[v.dir_mode])
    g:led(16,i,v.mute and 0 or math.floor(3+12*v.level.calc))
  end
  end

  -- row 7
  local function f(x) return flash[x] and now-flash[x]<0.15 end
  g:led(1,7,A.recording and (blink(4) and 15 or 6) or 4)
  g:led(2,7,f(2) and 15 or (A.undoed and 1 or 6))
  g:led(3,7,(now-clear_armed<0.6) and 15 or 3)
  for b=1,2 do
    g:led(4+b,7,A.buffer==b and 15 or (A.has_recorded[b] and 6 or 2))
  end
  g:led(4,7,page==2 and 15 or 4)
  g:led(8,7,A.freeze and 15 or 4)
  g:led(9,7,f(9) and 15 or 4)
  g:led(10,7,2+4*A.p.wander)
  g:led(12,7,A.bouncing and (blink(2) and 15 or 2) or 4)
  g:led(14,7,A.p.sync and 12 or 3)
  g:led(16,7,alt and 15 or 2)

  -- row 8 faders
  local t=nearest(G.TONE,A.p.tone)
  for c=1,6 do g:led(c,8,c<=t and (c==t and 12 or 5) or 1) end
  local m=nearest(G.MOVE,A.p.movement)
  for c=1,5 do g:led(7+c,8,c<=m and (c==m and 12 or 5) or 1) end
  local w=1
  for k,val in ipairs(G.WASH) do if A.p.wash>=val-0.001 then w=k end end
  for c=1,4 do g:led(12+c,8,c<=w and (c==w and 12 or 5) or 1) end

  g:refresh()
end

function G.redraw_hub(now)
  for i=1,2 do
    local s=A.p.hub[i]
    g:led(1,i,s.on and 15 or 3)
    g:led(2,i,({4,9,15})[s.mode])
    for c=3,8 do
      local v=A.voice[c-2]
      if s.follow[c-2] then
        g:led(c,i,s.on and (v.mute and 6 or 15) or 7)
      else
        g:led(c,i,v.mute and 0 or 1+math.floor(2*v.level.calc))
      end
    end
    for c=10,16 do
      local o=c-13
      g:led(c,i,o==s.oct and 13 or (c==13 and 4 or 1))
    end
  end
  local w=1
  for k,val in ipairs(G.WEATHER) do if A.p.hub_weather>=val-0.001 then w=k end end
  for c=1,8 do g:led(c,3,c<=w and (c==w and 12 or 5) or 1) end
  for c=1,4 do g:led(c,4,A.p.hub_quant==c and 12 or 2) end
  g:led(6,4,A.p.hub_source==1 and 12 or 2)
  g:led(7,4,A.p.hub_source==2 and 12 or 2)
  g:led(16,4,(flash[100] and now-flash[100]<0.2) and 15 or 3)
  -- phrase strip: note density per column, playheads on top
  local dens={}
  for _,ev in ipairs(Hub.events()) do
    local c=time_to_col(ev.t)
    dens[c]=(dens[c] or 0)+1
  end
  for c=1,STRIP do g:led(c,6,dens[c] and math.min(9,2+dens[c]*2) or 0) end
  for vi=1,6 do
    local pos=Hub.playhead(vi)
    if pos then g:led(time_to_col(pos),6,15) end
  end
  local last=A.hub.last_in or -10
  g:led(16,6,now-last<0.15 and 15 or 1)
end

function G.init(state,smear,outs,hub)
  A=state
  Smear,Outs,Hub=smear,outs,hub
  g=grid.connect()
  g.key=G.key
  grid.add=function(dev) g=grid.connect() g.key=G.key G.redraw() end
end

return G
