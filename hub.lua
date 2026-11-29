local c=require('component')
local computer=require('computer')
local event=require('event')
local term=require('term')
local g=c.gpu
local modem=c.modem
local PORT=4373
local args={...}
local mw,mh=g.maxResolution()
local w=math.min(mw,math.max(60,math.floor(tonumber(args[1]) or 80)))
local h=math.min(mh,math.max(26,math.floor(tonumber(args[2]) or 32)))
assert(w>=60 and h>=26,'Screen too small')
g.setResolution(w,h)
modem.open(PORT)
local order={'ICY','COLD','NORMAL','WARM','HOT','HELLISH'}
local colors={NORMAL=0xFFFFFF,ICY=0x85DFFF,COLD=0x729CEB,WARM=0xF2CF63,HOT=0xFF9944,HELLISH=0xFF5555}
local data={}
local bg,muted,green,red=0x10151C,0x8795A5,0x65E6A4,0xFF6868
local function put(x,y,s,col,b)
 g.setBackground(b or bg); g.setForeground(col or 0xFFFFFF)
 g.set(x,y,tostring(s):sub(1,w-x+1))
end
local function bar(y) g.setBackground(0x26313D); g.fill(1,y,w,1,' ') end
local function draw()
 local now=computer.uptime()
 local rate,total,drones,online=0,0,0,0
 for _,s in ipairs(order) do
  local d=data[s]
  if d and now-d.time<=30 then rate=rate+d.rate; total=total+d.total; drones=drones+d.drones; online=online+1 end
 end
 g.setBackground(bg); g.fill(1,1,w,h,' ')
 bar(1); put(3,1,'H I V E  /  CENTRAL CONTROL',0xFFFFFF,0x26313D)
 put(3,3,'FACTORY OVERVIEW'); put(w-23,3,online..'/6 SECTORS REPORTING',online==6 and green or muted)
 local x2=math.floor(w/3)+1; local x3=math.floor(w*2/3)+1
 put(3,5,'PRODUCTS / MIN',muted); put(x2,5,'PRODUCTS / H (EST)',muted); put(x3,5,'REPORTED TOTAL',muted)
 put(3,6,string.format('%.1f',rate)); put(x2,6,string.format('%.0f',rate*60)); put(x3,6,string.format('%.0f',total))
 bar(8)
 local rx=math.floor(w*.25); local tx=math.floor(w*.43); local dx=math.floor(w*.62); local sx=math.floor(w*.82)
 put(3,9,'SECTOR',muted); put(rx,9,'/MIN',muted); put(tx,9,'PRODUCTS',muted); put(dx,9,'DRONES',muted); put(sx,9,'STATUS',muted)
 for i,s in ipairs(order) do
  local y=10+(i-1)*2
  local d=data[s]
  put(3,y,s,colors[s])
  if d and now-d.time<=30 then
   put(rx,y,string.format('%.1f',d.rate),green); put(tx,y,d.total); put(dx,y,d.drones,0xB5A4ED)
   put(sx,y,d.blocked and 'BLOCKED' or 'ONLINE',d.blocked and red or green)
  else put(sx,y,d and 'STALE' or 'OFFLINE',red) end
 end
 bar(h-5)
 put(3,h-4,'DRONES MOVED (REPORTING SECTORS): '..drones,0xB5A4ED)
 put(3,h-2,'Totals exclude offline/stale sectors. Q: quit',muted)
 put(3,h-1,'HCS 3.0 | NETWORK RX | PORT '..PORT,muted)
end
while true do
 draw()
 local deadline=computer.uptime()+3
 repeat
  local e,_,sender,port,_,tag,s,rate,total,droneRate,drones,blocked=event.pull(math.max(0,deadline-computer.uptime()))
  if e=='key_down' and (sender==113 or sender==81) then modem.close(PORT); g.setBackground(0); g.setForeground(0xFFFFFF); term.clear(); return end
  if e=='modem_message' and port==PORT and tag=='HCS3' and colors[s] and type(rate)=='number' and type(total)=='number' and type(drones)=='number' then
   data[s]={rate=rate,total=total,drones=drones,blocked=blocked,time=computer.uptime()}
  end
 until computer.uptime()>=deadline
end
