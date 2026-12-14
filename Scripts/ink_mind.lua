-- 只保留普通 Lua 数据，不持有引擎对象或读取回调。所有距离均以米计。
local Lines = require('ink_lines')
local History = require('ink_history')
local M = {}

local function distance(a,b)
    return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2)
end

function M.new(cfg, seed)
    local self = {}
    local bags, last, story = {}, {}, 1
    local state
    -- 私有随机序列，不影响游戏或其他模组的随机数。
    local rng = (math.floor(seed or os.time()) % 2147483646) + 1
    local function roll(n)
        rng = (rng * 48271) % 2147483647
        return 1 + rng % n
    end
    local function line(group)
        local old, pool = last[group], bags[group]
        if not pool or #pool == 0 then
            pool = {}
            for i=1,#Lines[group] do pool[i] = i end
            bags[group] = pool
        end
        local k = roll(#pool)
        if #pool > 1 and pool[k] == old then k = (k % #pool) + 1 end
        last[group] = table.remove(pool,k)
        return Lines[group][last[group]]
    end
    local lo = math.max(15,math.floor(tonumber(cfg.ambientMin) or 65))
    local hi = math.max(lo,math.floor(tonumber(cfg.ambientMax) or 105))
    local threshold = math.min(.70, math.max(.05,tonumber(cfg.lowHealth) or .30))
    local function nextWalk(t) return t + lo - 1 + roll(hi-lo+1) end

    function self:reset() state = nil end
    function self:suspend()
        if state then
            state.suspended=true
            state.pos, state.lastHP = nil, nil
            state.farSince, state.called, state.pending, state.running = nil, nil, nil, 0
            state.trail, state.length = {}, 0
            state.ambient = nextWalk(state.time)
            state.still = state.time
            state.recent = nil
        end
    end

    function self:step(x)
        local t = x.time
        if not state or state.id ~= x.id or t < state.time then
            state = {id=x.id, time=t, joined=t, still=t, said=-100,
                trail={}, sample=t, length=0, running=0, ambient=nextWalk(t),
                dangerAt=-100, hitAt=-100, hurtAt=-100, farAt=-100, fightAt=-100, bossAt=-100,
                askAt=-100, greet=true}
        end
        local s = state
        local dt = t - s.time
        s.time = t
        -- 过场期间不采样。恢复后仍给转阶段和结算留足时间。
        if s.suspended and s.before then
            if s.lastFight then s.lastFight=s.lastFight+dt end
            if s.after then s.afterLimit=s.afterLimit+dt end
            if s.retryAt then s.retryAt=s.retryAt+dt end
        end
        s.suspended=nil
        local function say(kind,custom)
            s.said = t
            s.greet = false
            s.ambient = math.max(s.ambient, t+18)
            return {kind=kind, text=custom or line(kind)}
        end

        -- 过滤闪现与传送。保留最近两分钟的稀疏足迹，用于认路。
        if x.pos and s.pos and dt > 0 and dt < 4 then
            local d = distance(x.pos,s.pos)
            if d > 24 or d/dt > 45 then
                s.trail, s.length, s.still, s.running, s.recent = {}, 0, t, 0, nil
            else
                if d > .12 then s.still = t; s.length = s.length + d end
                s.running = d/dt > 4.5 and s.running + dt or 0
                if not x.combat and t >= s.sample then
                    for _,p in ipairs(s.trail) do
                        if t-p.time >= 24 and s.length-p.length > 40 and distance(x.pos,p.pos) < 4 then
                            s.recent = t
                            break
                        end
                    end
                    s.sample = t + 4
                    s.trail[#s.trail+1] = {time=t,length=s.length,pos=x.pos}
                    if #s.trail>30 then table.remove(s.trail,1) end
                end
            end
        elseif dt>=4 or not x.pos then
            s.trail, s.length, s.still, s.running, s.recent = {}, 0, t, 0, nil
        end
        s.pos = x.pos

        -- 目标消失可能只是换阶段。入战取一次基线，脱战至少 9 秒后再检查战绩。
        if x.combat then
            if not s.lastFight then
                s.enter=t; s.opened=false; s.boss=false; s.late=false
                s.after,s.bossSpoke,s.before,s.bossId,s.retryAt=nil,nil,nil,nil,nil
            end
            s.lastFight=t
            s.greet, s.pending, s.farSince, s.called = false,nil,nil,nil
            s.ambient=math.max(s.ambient,t+24)
            s.still=t
            if x.boss then
                if not s.boss then
                    s.bossStart=t
                    if x.bossId and x.records then s.before=x.records('enter',x.bossId) end
                end
                s.bossId=x.bossId
                s.boss=true
            end
        elseif s.lastFight and t-s.lastFight>=9 then
            if s.boss and t-s.lastFight<16 and (s.before or s.lastFight-s.enter>=3) then s.after=t end
            s.lastFight,s.boss,s.enter,s.afterLimit=nil,nil,nil,t+4
            s.still=t
            if not s.after then s.before=nil end
        end

        local lost=x.hp and s.lastHP and s.lastHP-x.hp or 0
        s.lastHP=x.hp
        if x.hp and x.hp<=threshold and not s.warned and t-s.dangerAt>=28 then
            s.warned,s.dangerAt=true,t
            return say('danger')
        end
        if x.hp and x.hp>=threshold+.18 and s.warned then
            s.warned=false
            if t-s.dangerAt>5 and t-s.dangerAt<45 and t-s.said>7 and not s.boss then
                return say('healed')
            end
        end
        if x.combat and dt>0 and dt<=1.5 and lost>=.25 and x.hp>threshold and t-s.hitAt>=38
                and t-s.dangerAt>=12 and t-s.said>=2 then
            s.hitAt=t
            return say('hit')
        end
        if x.petHP and x.petHP>.50 then s.petHurt=false end
        if x.ask and t-s.askAt>=2.5 and t-s.said>=2 then
            s.askAt=t
            if s.lastFight then return say('check') end
            local pair = Lines.stories[story]
            if s.pending and t<=s.pending then
                s.pending=nil
                story=story % #Lines.stories + 1
                return say('reply',pair[2])
            end
            s.pending=t+30
            return say('story',pair[1])
        end

        if s.lastFight then
            if not x.combat or t-s.said<5.5 then return end
            if x.boss and not s.bossSpoke and t-s.bossStart<=10 and t-s.bossAt>=35 then
                s.bossSpoke,s.opened,s.bossAt=true,true,t
                return say(History.opening(s.before,x.bossId) or (x.focus and 'focus' or 'boss'))
            end
            if x.petHP and x.petHP<=.25 and not s.petHurt and t-s.hurtAt>45 then
                s.petHurt,s.hurtAt=true,t
                return say('hurt')
            end
            if x.boss and not s.late and x.bossHP and x.bossHP<=.18 and t-s.bossStart>=8 then
                s.late=true
                return say('finish')
            end
            if not s.opened and not s.boss and t-s.enter<=4 and t-s.fightAt>90 then
                s.opened,s.fightAt=true,t
                return say('fight')
            end
            return
        end
        s.bossSpoke=nil
        if s.after and t>s.afterLimit then s.after,s.before=nil,nil end
        if s.after and t-s.said>=7 then
            local result
            if s.before and s.bossId and x.records then
                if s.retryAt and t<s.retryAt then return end
                local now=x.records('exit',s.bossId)
                result=History.outcome(s.before,now,s.bossId)
                -- 结算有时晚于脱战。至多补查一次，期间再次交战会丢弃旧基线。
                if not result and not s.retryAt and now and now.key==s.before.key and t+2<=s.afterLimit then
                    s.retryAt=t+2
                    return
                end
            end
            s.after,s.before=nil,nil
            return say(result or 'after')
        end
        if s.greet and t-s.joined>=1 then return say('hello') end
        if s.pending and t<=s.pending then return end
        if x.gap and x.gap>=17 then
            s.farSince=s.farSince or t
            if t-s.farSince>=3 and t-s.farAt>90 and t-s.said>10 then
                s.called,s.farAt=true,t
                return say('far')
            end
            return
        elseif x.gap and x.gap<=6 then
            s.farSince=nil
            if s.called and t-s.said>=5 then
                s.called=nil
                if t-s.farAt<45 then return say('back') end
            end
        else
            s.farSince=nil
        end
        if t>=s.ambient and x.pos and t-s.said>=15 then
            s.ambient=nextWalk(t)
            local old=s.trail[1]
            if t-s.still>=16 then
                if s.idleAt and s.idleAt>=s.still then return end
                s.idleAt=t
                return say('rest')
            end
            if s.recent and t-s.recent<20 then s.recent=nil;return say('loop') end
            if old and x.pos.z-old.pos.z>12 then return say('climb') end
            return say(s.running>=4 and 'rush' or 'stroll')
        end
    end
    return self
end
return M
