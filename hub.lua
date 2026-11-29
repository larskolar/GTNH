local c=require('component')
local computer=require('computer')
local event=require('event')
local term=require('term')
local unicode=require('unicode')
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
local frame,previous={},{}
local function beginFrame()
 frame={}
 for y=1,h do frame[y]={} end
end
local function put(x,y,s,col,b)
 if y<1 or y>h then return end
 s=tostring(s)
 for i=1,unicode.len(s) do
  local xx=x+i-1
  if xx>=1 and xx<=w then frame[y][xx]={unicode.sub(s,i,i),col or 0xFFFFFF,b or bg} end
 end
end
local function bar(y)
 put(1,y,string.rep(' ',w),0xFFFFFF,0x26313D)
end
local function flush()
 local blank={' ',0xFFFFFF,bg}
 local function equal(a,b) return a and b and a[1]==b[1] and a[2]==b[2] and a[3]==b[3] end
 local fg,bgColor
 for y=1,h do
  local old=previous[y] or {}
  local x=1
  while x<=w do
   local cell=frame[y][x] or blank
   if equal(cell,old[x]) then x=x+1
   else
    local first=x
    local chars={}
    while x<=w do
     local v=frame[y][x] or blank
     if v[2]~=cell[2] or v[3]~=cell[3] or equal(v,old[x]) then break end
     chars[#chars+1]=v[1]; x=x+1
    end
    if fg~=cell[2] then g.setForeground(cell[2]); fg=cell[2] end
    if bgColor~=cell[3] then g.setBackground(cell[3]); bgColor=cell[3] end
    g.set(first,y,table.concat(chars))
   end
  end
  for i=1,w do if not frame[y][i] then frame[y][i]=blank end end
 end
 previous=frame
end
local function draw()
 local now=computer.uptime()
 local rate,total,online=0,0,0
 for _,s in ipairs(order) do
  local d=data[s]
  if d and now-d.time<=30 then rate=rate+d.rate; total=total+d.total; online=online+1 end
 end
 beginFrame()
 bar(1); put(3,1,'H I V E  /  CENTRAL CONTROL',0xFFFFFF,0x26313D)
 put(3,3,'FACTORY OVERVIEW'); put(w-23,3,online..'/6 SECTORS REPORTING',online==6 and green or muted)
 local x2=math.floor(w/3)+1; local x3=math.floor(w*2/3)+1
 put(3,5,'PRODUCTS / MIN',muted); put(x2,5,'PRODUCTS / H (EST)',muted); put(x3,5,'REPORTED TOTAL',muted)
 put(3,6,string.format('%.1f',rate)); put(x2,6,string.format('%.0f',rate*60)); put(x3,6,string.format('%.0f',total))
 bar(8)
 local rx=math.floor(w*.25); local tx=math.floor(w*.53); local sx=math.floor(w*.82)
 put(3,9,'SECTOR',muted); put(rx,9,'/MIN',muted); put(tx,9,'PRODUCTS',muted); put(sx,9,'STATUS',muted)
 for i,s in ipairs(order) do
  local y=10+(i-1)*2
  local d=data[s]
  put(3,y,s,colors[s])
  if d and now-d.time<=30 then
   put(rx,y,string.format('%.1f',d.rate),green); put(tx,y,d.total)
   put(sx,y,d.blocked and 'BLOCKED' or 'ONLINE',d.blocked and red or green)
  else put(sx,y,d and 'STALE' or 'OFFLINE',red) end
 end
 bar(h-5)
 put(3,h-4,'Reporting sectors: '..online..'/6',muted)
 put(3,h-2,'Totals exclude offline/stale sectors. Q: quit',muted)
 put(3,h-1,'HCS 3.1 | NETWORK RX | PORT '..PORT,muted)
 flush()
end
while true do
 draw()
 local deadline=computer.uptime()+3
 repeat
  local e,_,sender,port,_,tag,s,rate,total,droneRate,drones,blocked=event.pull(math.max(0,deadline-computer.uptime()))
  if e=='key_down' and (sender==113 or sender==81) then modem.close(PORT); g.setBackground(0); g.setForeground(0xFFFFFF); term.clear(); return end
  if e=='modem_message' and port==PORT and tag=='HCS3' and colors[s] and type(rate)=='number' and type(total)=='number' and type(drones)=='number' then
   data[s]={rate=rate,total=total,blocked=blocked,time=computer.uptime()}
  end
 until computer.uptime()>=deadline
end
