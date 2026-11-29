local c=require('component')
local computer=require('computer')
local event=require('event')
local unicode=require('unicode')
local serialization=require('serialization')
local t,g=c.transposer,c.gpu
local args={...}
local sector=(args[1] or 'NORMAL'):upper()
local colors={NORMAL=0xFFFFFF,ICY=0x85DFFF,COLD=0x729CEB,WARM=0xF2CF63,HOT=0xFF9944,HELLISH=0xFF5555}
assert(colors[sector],'Unknown sector')
local accent=colors[sector]
local input,output=tonumber(args[2]) or 3,tonumber(args[3]) or 5
assert(input~=output,'Input and output must differ')
local path='/home/hive-'..sector:lower()..'.dat'
local totals,labels,history={},{},{}
local f=io.open(path,'r')
if f then local ok,d=pcall(serialization.unserialize,f:read('*a')); f:close(); if ok and type(d)=='table' then totals=d.totals or {}; labels=d.labels or {} end end
local saveError=false
local function save()
 local file=io.open(path..'.tmp','w'); if not file then saveError=true; return end
 local ok=file:write(serialization.serialize({totals=totals,labels=labels})); file:close()
 if ok then
  local fs=require('filesystem')
  if fs.exists(path..'.bak') then fs.remove(path..'.bak') end
  if fs.exists(path) and not fs.rename(path,path..'.bak') then saveError=true; return end
  if not fs.rename(path..'.tmp',path) then if fs.exists(path..'.bak') then fs.rename(path..'.bak',path) end; saveError=true; return end
  saveError=false
 else saveError=true end
end
assert(t.getInventorySize(input),'Input chest missing')
assert(t.getInventorySize(output),'Output chest missing')
local mw,mh=g.maxResolution()
local w=math.min(mw, math.max(60, math.floor(tonumber(args[4]) or 80)))
local h=math.min(mh, math.max(26, math.floor(tonumber(args[5]) or 32)))
g.setResolution(w,h)
assert(w>=60 and h>=26,'Screen resolution too small')
local bg,muted,green,red=0x10151C,0x8795A5,0x65E6A4,0xFF6868
local start=computer.uptime(); local lastSave=start; local page=1
local lastRotate=start
local graph={}
local graphStart=start
local graphCount=0
local modem=c.isAvailable('modem') and c.modem or nil
local PORT=4373
local function isDrone(k)
 return k:lower():find('beedrone',1,true)~=nil or k:lower():find('bee_drone',1,true)~=nil or (labels[k] or ''):lower():find('drone',1,true)~=nil
end
local function digits(n)
 local s=tostring(math.floor(n+0.5))
 while true do local v,count=s:gsub('^(-?%d+)(%d%d%d)','%1,%2'); s=v; if count==0 then return s end end
end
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
  if xx>=1 and xx<=w then frame[y][xx]={unicode.sub(s,i,i),col or accent,b or bg} end
 end
end
local function bar(y)
 put(1,y,string.rep(' ',w),accent,0x26313D)
end
local function flush()
 local blank={' ',accent,bg}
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
local function fmt(n) return string.format('%.1f',n) end
local function scan()
 local batch,blocked={},false
 for slot=1,t.getInventorySize(input) do
  local item=t.getStackInSlot(input,slot)
  if item and item.size>0 then
   local key=(item.name or '?')..':'..tostring(item.damage or 0)..':'..(item.label or '')
   local n=t.transferItem(input,output,item.size,slot) or 0
   if n>0 and not isDrone(key) then labels[key]=item.label or item.name; totals[key]=(totals[key] or 0)+n; batch[key]=(batch[key] or 0)+n end
   if n<item.size then blocked=true end
  end
 end
 for k,n in pairs(batch) do if not isDrone(k) then graphCount=graphCount+n end end
 history[#history+1]={time=computer.uptime(),items=batch}
 return blocked
end
local function draw(blocked)
 local now=computer.uptime(); local r={}; local sum,total=0,0
 while history[1] and history[1].time<=now-300 do table.remove(history,1) end
 local window=math.max(1,math.min(300,now-start))
 for _,e in ipairs(history) do for k,n in pairs(e.items) do r[k]=(r[k] or 0)+n*60/window end end
 local names={}; for k,n in pairs(totals) do names[#names+1]=k; total=total+n; sum=sum+(r[k] or 0) end
 table.sort(names,function(a,b) if (r[a] or 0)==(r[b] or 0) then return a<b end return (r[a] or 0)>(r[b] or 0) end)
 local resources={}
 local resourceRate,resourceTotal=0,0
 for _,k in ipairs(names) do
  if not isDrone(k) then
   resources[#resources+1]=k; resourceRate=resourceRate+(r[k] or 0); resourceTotal=resourceTotal+totals[k]
  end
 end
 local graphNow=now
 while graphNow-graphStart>=60 do
  graph[#graph+1]=graphCount
  if #graph>30 then table.remove(graph,1) end
  graphStart=graphStart+60; graphCount=0
 end
 beginFrame()
 bar(1); put(3,1,'H I V E  /  C O N T R O L',accent,0x26313D)
 put(w-7,1,'V3.1',accent,0x26313D)
 put(3,3,sector..' SECTOR',accent)
 put(math.max(30,w-20),3,blocked and 'OUTPUT BLOCKED' or 'TRANSFER ONLINE',blocked and red or green)
 local x2=math.floor(w/3)+1; local x3=math.floor(w*2/3)+1
 put(3,5,'PRODUCTS / MIN',muted); put(x2,5,'PRODUCTS / H (EST)',muted); put(x3,5,'TOTAL PRODUCTS',muted)
 put(3,6,fmt(resourceRate),accent); put(x2,6,digits(resourceRate*60),accent); put(x3,6,digits(resourceTotal),accent)
 bar(8)
 local rateX=math.floor(w*.52)
 local hourX=math.floor(w*.69)
 local totalX=math.floor(w*.86)
 put(3,9,'RESOURCE OUTPUT',accent); put(rateX,9,'/MIN',muted)
 put(hourX,9,'/H EST',muted); put(totalX,9,'TOTAL',muted)
 local graphY=h-8
 local rows=math.max(1,graphY-11)
 local pages=math.max(1,math.ceil(#resources/rows))
 if now-lastRotate>=15 then page=page%pages+1; lastRotate=now end
 page=math.min(page,pages)
 for i=(page-1)*rows+1,math.min(page*rows,#resources) do
  local k=resources[i]; local y=10+i-(page-1)*rows
  put(3,y,unicode.sub(labels[k] or k,1,rateX-4),accent)
  put(rateX,y,fmt(r[k] or 0),green)
  put(hourX,y,digits((r[k] or 0)*60),muted)
  put(totalX,y,digits(totals[k]),accent)
 end
 if #resources==0 then put(3,11,'Waiting for products...',muted) end
 bar(graphY)
 put(3,graphY,'PRODUCT HISTORY / LAST 30 COMPLETE MIN',accent,0x26313D)
 local peak=0
 for _,n in ipairs(graph) do peak=math.max(peak,n) end
 local graphW=math.min(30,math.floor((w-4)/2))
 for i=1,graphW do
  local n=graph[#graph-graphW+i]
  if n then
   local height=math.ceil(n/math.max(1,peak)*3)
   for j=1,height do put(3+(i-1)*2,graphY+4-j,'##',accent) end
  end
 end
 put(3,graphY+4,'Peak/min: '..digits(peak)..'  |  Completed minutes: '..#graph,muted)
 bar(h-3)
 put(3,h-2,'5 MIN RATE | '..(window<300 and 'WARMING UP' or 'LIVE')..' | PAGE '..page..'/'..pages..' | Q: QUIT',muted)
 put(3,h-1,saveError and 'WARNING: SAVE FAILED' or ('HCS 3.1 | '..input..' > '..output..' | '..(modem and 'NETWORK TX' or 'LOCAL MODE')),saveError and red or muted)
 flush()
 if modem then pcall(modem.broadcast,PORT,'HCS3',sector,resourceRate,resourceTotal,0,0,blocked) end
end
while true do
 local blocked=scan()
 if computer.uptime()-lastSave>=30 then save(); lastSave=computer.uptime() end
 draw(blocked)
 local deadline=computer.uptime()+3
 repeat
  local e,_,char,code=event.pull(math.max(0,deadline-computer.uptime()),'key_down')
  if e then if char==113 or char==81 then save(); g.setBackground(0); g.setForeground(0xFFFFFF); require('term').clear(); return end
   if code==203 then page=math.max(1,page-1); lastRotate=computer.uptime() elseif code==205 then page=page+1; lastRotate=computer.uptime() end
  end
 until computer.uptime()>=deadline
end
