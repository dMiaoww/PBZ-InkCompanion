-- 影随 · 阿墨 0.2.0。使用 PhantomGladiator 的游戏线程轮询、按键和随从接口。
-- 参照其 companion.lua、companion_target.lua 及 main.lua。MIT 声明见随包许可证。
local U = require('ue_observe')
local Mind = require('ink_mind')
local Records = require('ink_records')
local Hud = require('ink_hud')
local settings = require('ink_settings')
local Bridge = {}
-- 上游 escorts.lua 中的普通犬。仅引用玩家已安装游戏里的类名。
local DOG = '/PBZCombatAsset/ActorData/Mobs/005_ModDog/BP_Monster_Dog.BP_Monster_Dog_C'

local function read(f,...)
    local ok,v=pcall(f,...)
    if ok then return v end
    return nil
end
local function num(v)
    return type(v)=='number' and v==v and math.abs(v)<1e12
end
local function ratio(hp,maximum)
    if num(hp) and num(maximum) and maximum>0 then
        return math.min(1,math.max(0,hp/maximum))
    end
end
local function point(position,actor)
    return read(function()
        local v=position(actor)
        if v and num(v.X) and num(v.Y) and num(v.Z) then
            return {x=v.X/100,y=v.Y/100,z=v.Z/100}
        end
    end)
end
local function isBoss(actor)
    local tag=U.field(U.field(actor,'Actor Config'),'Difficulty Tag')
    local name=U.struct(tag,'TagName') or tag
    local s=type(name)=='string' and name or read(function()return name:ToString() end)
    if type(s)=='string' and s:match('Boss$') then return true end
    local asc=U.field(actor,'AbilitySystemComponent')
    if not U.valid(asc) then return false end
    local n=read(function()return U.unwrap(asc:GetGameplayTagCount({TagName=FName('CharacterType.AI.Boss')})) end)
    return num(n) and n>0
end

-- 仅从活跃随从的已验证目标和双方的仇恨列表中取样。不扫描地图、不指派目标。
local function combatState(env,world,player,pet,friends)
    local selected=read(env.target,pet)
    local target=U.key(selected)
    local seen, playerList={},{}
    local combat,boss,bossHP,focus,actor=false,false,nil,false,nil
    local function consider(enemy,fromPlayer)
        local key=U.key(enemy)
        if not key or friends[key] then return end
        if fromPlayer then playerList[key]=true end
        if seen[key] or not U.inWorld(enemy,world) then return end
        seen[key]=true
        local hp=read(env.hp,enemy)
        if not num(hp) or hp<=0 then return end
        combat=true
        if (not boss or key==target) and isBoss(enemy) then
            boss=true
            actor=enemy
            focus=key==target and playerList[key]==true
            bossHP=ratio(hp,read(env.maxHP,enemy))
        end
    end
    for _,actor in ipairs({player,pet}) do
        local hm=U.field(actor,'BP_PBZHatredManagerComponent')
        local enemies=U.array(U.field(hm,'HatredList')) or {}
        for _,enemy in ipairs(enemies) do consider(enemy,actor==player) end
    end
    if target then consider(selected,false) end
    return combat,boss,bossHP,focus,actor
end

function Bridge.new(env)
    local cfg=env.settings or settings
    local self={alive=true,muted=false}
    local log=env.log
    local mind=Mind.new(cfg)
    local hud=Hud.new(cfg,log)
    local mailbox=env.path..'/../Scripts/ink_voice.tsv'
    local serial=0
    local prefix=tostring(os.time())..'-'..tostring({}):gsub('[^%w]','')
    local current,untilTime,voiceActive,scene,sceneWorld,nextSearch,mode
    local function snapshot(stage,id)
        local ok,data,reason=pcall(function() return Records.read(env.world()) end)
        if not ok then data,reason=nil,'unavailable' end
        if cfg.debug then
            local row=data and data.rows[id]
            local status=reason or (row==false and 'invalid-row' or 'no-row')
            if row then
                status=('attempts=%d kills=%d bestMs=%s'):format(row.attempts,row.kills,tostring(row.best))
            end
            log(('[Ink] record %s %s %s %s'):format(stage,id,data and data.key or '-',status))
        end
        return data
    end
    local function voice(text)
        if not cfg.voice then return end
        serial=serial+1
        local id=prefix..'-'..serial
        local ok,why=pcall(function()
            local line=string.format('%d\t%s\t%s\n',os.time(),id,(text:gsub('%c',' ')))
            local file=assert(io.open(mailbox,'wb'))
            local wrote,err=file:write(line)
            local closed=file:close()
            assert(wrote and closed,err or 'voice file write failed')
        end)
        if ok then voiceActive=text~=''
        elseif not self.voiceError then
            self.voiceError=true; log('[Ink] 语音消息写入失败，保留字幕。'..tostring(why))
        end
    end
    local function hush(native)
        if voiceActive then voice('') end
        hud:clear(native)
        self.ask,untilTime=nil,nil
    end
    local function reset()
        if current then hush();mind:reset() end
        current,scene,sceneWorld,mode,self.ask=nil,nil,nil,nil,nil
    end
    local function inScene(world,t)
        local key=U.key(world)
        if key~=sceneWorld then sceneWorld,scene,nextSearch=key,nil,nil end
        if not U.valid(scene) and (not nextSearch or t>=nextSearch) then
            nextSearch=t+8
            scene=read(function()
                local lib=StaticFindObject('/Script/Engine.Default__SubsystemBlueprintLibrary')
                local class=StaticFindObject('/Script/ProjectPBZ.PBZLevelSequenceManager')
                if U.valid(lib) and U.valid(class) then return lib:GetWorldSubsystem(world,class) end
            end)
            if not U.valid(scene) then
                local alt=read(FindFirstOf,'PBZLevelSequenceManager')
                if U.valid(alt) and U.inWorld(alt,world) then scene=alt end
            end
            if not U.valid(scene) and not self.sceneWarn then
                self.sceneWarn=true;log('[Ink] 未找到过场管理器，剧情中可按 Ctrl+F8 静音。')
            end
        end
        return U.valid(scene) and read(function()return U.unwrap(scene:IsInSequence())end)==true
    end

    local function eligible(m)
        return m.team=='companion' and not m.summoner and not m.aid
            and (cfg.dogOnly==false or m.class_path==DOG)
    end
    local function choose(members,session,world,player)
        local pet,id,health
        local friends={[assert(U.key(player))]=true}
        for _,m in ipairs(members) do
            if m.team=='companion' then
                local actor=m.actor
                local key=U.key(actor)
                if key then friends[key]=true end
                if key and eligible(m) and not m.stand and not m.reserve
                        and U.inWorld(actor,world) and read(env.owned,actor)==true then
                    local row=read(env.companion,actor)
                    local hp=read(env.hp,actor)
                    local candidate=session..'/'..tostring(row and row.id or key)
                    if num(hp) and hp>0 and (not pet or candidate==current)
                            and not (row and (row.waiting or row.blocked or row.swapping or row.state=='down')) then
                        pet,id,health=actor,candidate,hp
                    end
                end
            end
        end
        return pet,id,health,friends
    end

    -- 只接受手动召唤。经宿主再次检查当前会话，再用新鲜名单决定召回还是首次召唤。
    local lastRequest,lastSession
    local function callPet()
        if not self.alive then return end
        local status=env.session()
        if not status or status.game_ready~=true or env.blocked() then return end
        local session=status.game_session
        local now=env.clock()
        if not num(now) or (lastSession==session and now>=lastRequest and now-lastRequest<3) then return end
        lastRequest,lastSession=now,session
        env.queue(function()
            if not self.alive then return end
            local fresh=env.session()
            if not fresh or not fresh.game_ready or fresh.game_session~=session or env.blocked() then return end
            local world,player,t=env.world(),env.player(),env.clock()
            if not num(t) or not U.valid(world) or not U.valid(player) or inScene(world,t) then return end
            local members=env.members()
            if type(members)~='table' then return end
            local pet=choose(members,session,world,player)
            local result
            if pet then
                result=env.recall(pet)
            else
                for _,m in ipairs(members) do
                    if eligible(m) or (m.team=='companion' and not m.class_path) then
                        log('[Ink] 已有待命、倒下或状态不明的随从。请先在助手中恢复或解散。')
                        return
                    end
                end
                result=env.summon(DOG)
            end
            log('[Ink] '..(pet and '召回' or '召唤')..' '..tostring(result and result.ok)..' '..tostring(result and result.message))
        end)
    end

    local function update(members)
        if self.toggle then
            self.toggle=nil; self.muted=not self.muted
            log(self.muted and '[Ink] 对白已关闭。' or '[Ink] 对白已恢复。')
            if self.muted then hush();mind:suspend() else self.ask=true end
        end
        if self.muted or not members or #members==0 then return reset() end
        local status=env.session()
        if not status or not status.game_ready then return reset() end
        local world,player,pc,t=env.world(),env.player(),env.controller(),env.clock()
        if not U.valid(world) or not U.valid(player) or not U.valid(pc) or not num(t) then return reset() end
        local pet,id,hp,friends=choose(members,status.game_session,world,player)
        if not pet then return reset() end
        if current~=id then
            if current then hush() end
            current=id;mind:reset()
            log('[Ink] 已绑定一名存活随从。')
        end
        if env.blocked() or inScene(world,t) then
            hush(); mind:suspend();return
        end
        local own=read(env.hp,player)
        if not num(own) or own<=0 then return reset() end
        local a,b=point(env.position,player),point(env.position,pet)
        local gap=a and b and math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
        local fight,boss,bossHP,focus,enemy=combatState(env,world,player,pet,friends)
        local bossId
        if enemy and cfg.bossHistory~=false then
            -- 用蓝图类名，不用含实例编号的 Actor 名。保留 _P2 等不同记录的后缀。
            local cls=U.className(enemy)
            if cls then bossId=cls:match('^(BP_Monster_[%w_]+)_C$') end
        end
        local phase=boss and 'boss' or fight and 'combat' or 'explore'
        if cfg.debug and mode~=phase then log('[Ink] 状态 '..phase..(boss and (' '..(bossId or 'no-id')) or '')) end
        if mode=='explore' and fight then
            local ask=self.ask; hush(); self.ask=ask
        end
        mode=phase
        local playerKey=U.key(player)
        if not playerKey then return reset() end
        local say=mind:step({time=t,id=id..'/'..playerKey,hp=ratio(own,read(env.maxHP,player)),
            petHP=ratio(hp,read(env.maxHP,pet)),gap=gap,pos=a,ask=self.ask,
            combat=fight,boss=boss,bossHP=bossHP,focus=focus,bossId=bossId,
            records=cfg.bossHistory~=false and snapshot or nil})
        self.ask=nil
        if say then
            local value=tostring(cfg.name)..'　'..say.text
            log('[Ink] '..say.kind..' | '..value)
            voice(say.text)
            hud:draw(world,pc,player,value)
            untilTime=t+math.min(8,math.max(4,(utf8.len(say.text) or 20)*.20+.7))
        elseif untilTime and t>=untilTime then
            hud:clear();untilTime=nil
        end
    end
    function self:tick(members)
        if not self.alive then return end
        local ok,why=pcall(update,members)
        if not ok then reset();error(why,0) end -- 宿主的观察模块会限速重试。
    end
    function self:silence(native)
        self.alive=false
        hush(native==true)
        scene=nil
    end
    if cfg.hotkeys then
        local function bind(vk,label,action)
            local ok,err=pcall(function()
                assert(ModifierKey and ModifierKey.CONTROL,'no Ctrl')
                local mods={ModifierKey.CONTROL}
                assert(not env.keys.occupied(vk,mods),'already used')
                env.keys.register(vk,mods,action)
            end)
            if not ok then log('[Ink] 跳过 '..label..' '..tostring(err)) end
        end
        bind(117,'Ctrl+F6',callPet)
        bind(118,'Ctrl+F7',function() if self.alive and not self.muted then self.ask=true end end)
        bind(119,'Ctrl+F8',function() if self.alive then self.toggle=true end end)
    end
    log('[Ink] 影随 v0.2.0 已启动，等候直接召唤的随从。')
    return self
end
return Bridge
