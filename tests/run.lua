-- Run from the unzipped package root using Lua 5.4. No installed game, no external file writes.
package.path='./Scripts/?.lua;./tests/upstream/?.lua;'..package.path
local count=0
local function check(name,cond)
    assert(cond,'FAIL '..name)
    count=count+1
    print(('PASS %02d  %s'):format(count,name))
end
dofile('tests/records.lua')(check)
dofile('tests/history.lua')(check)
local lines=require('ink_lines')
local lineCount,unique=0,{}
for event,values in pairs(lines) do
    local function validate(s)
        assert(utf8.len(s) and not s:find('%c') and not unique[s],'invalid or duplicate line '..s)
        unique[s]=true;lineCount=lineCount+1
    end
    for _,v in ipairs(values) do
        if event=='stories' then validate(v[1]);validate(v[2]) else validate(v) end
    end
end
check(lineCount..' separate UTF-8 lines',lineCount>=60)
local mind=require('ink_mind')
local brain,now
local function fresh()
    brain=mind.new({ambientMin=20,ambientMax=20},7); now=-1
end
local function sim(t,data)
    local x={id='p',hp=1,petHP=1,gap=3,pos={x=t,y=0,z=0}}
    for k,v in pairs(data or {}) do x[k]=v end
    now=t
    x.time=t
    local out=brain:step(x)
    return out and out.kind or '-',out and out.text
end
fresh()
check('bind and greet',sim(0)=='-' and sim(1)=='hello')
check('asked story opens',sim(4,{ask=true})=='story')
check('key debounce',sim(5,{ask=true})=='-')
check('follow-up within 30s',sim(8,{ask=true})=='reply')
check('story expired',sim(12,{ask=true})=='story' and sim(44,{ask=true})=='story')
check('danger interrupts',sim(46,{hp=.29,combat=true,boss=true})=='danger')
check('no repeat at threshold',sim(48,{hp=.28,combat=true,boss=true})=='-')
check('boss call',sim(52,{hp=.27,combat=true,boss=true})=='boss')
check('short phase break has no victory',sim(54)=='-' and sim(57,{combat=true,boss=true})=='-')
check('low boss',sim(59,{combat=true,boss=true,bossHP=.15})=='finish')
check('late fight once',sim(66,{combat=true,boss=true,bossHP=.1})=='-')
check('after confirmed quiet period',sim(74)=='-' and sim(75)=='after')
check('new session discards old state',sim(76,{id='new'})=='-' and sim(77,{id='new'})=='hello')
check('world time rewind',sim(0,{id='new'})=='-')
fresh()
sim(0,{combat=true});sim(2,{combat=true})
check('large hit in combat',sim(2.5,{combat=true,hp=.70})=='hit')
check('critical warning overrides hit cooldown',sim(3,{combat=true,hp=.12})=='danger')
fresh()
check('focus boss',sim(0,{combat=true,boss=true,focus=true})=='focus')
check('pet wounded',sim(6,{combat=true,boss=true,petHP=.15})=='hurt')
check('combat reply',sim(9,{combat=true,boss=true,ask=true})=='check')
fresh()
check('ordinary combat',sim(0,{combat=true})=='fight')
check('low and recover',sim(3,{hp=.2})=='danger' and sim(12,{hp=.8})=='healed')
fresh()
sim(0);sim(1)
check('separated',sim(10,{gap=19})=='-' and sim(14,{gap=22})=='far')
check('reunion',sim(19,{gap=4})=='back')
local function travel(pattern)
    fresh()
    local kinds={}
    for t=0,90 do
        local kind=sim(t,{pos=pattern(t)})
        if kind~='-' then kinds[kind]=(kinds[kind] or 0)+1 end
    end
    return kinds
end
check('idle chatter only once until moving',travel(function()return {x=0,y=0,z=0}end).rest==1)
check('running',travel(function(t)return {x=t*6,y=0,z=0} end).rush)
check('climb',travel(function(t)return {x=t,y=0,z=t}end).climb)
check('recognizes a return',travel(function(t)return {x=math.abs(20-(t%40))*1.5,y=0,z=0} end).loop)
check('walk',travel(function(t)return {x=t,y=1,z=0}end).stroll)
fresh()
local seen={}
for i=1,#lines.hello do
    sim(0,{id=i});local kind,quote=sim(1,{id=i})
    assert(kind=='hello' and not seen[quote]);seen[quote]=true
end
check('no duplicates in one shuffled set',true)
fresh()
local events=0
for i=1,14400 do
    local t=i*.5
    local phase=i%200
    local kind=sim(t,{combat=phase<=60,boss=phase<=30,focus=i%2==0,hp=(i%121+1)/121,
        petHP=(i%144+1)/144,bossHP=(31-phase)/31,ask=i%240==0})
    if kind~='-' then events=events+1 end
end
check('two simulated game hours, '..events..' events',events>80 and events<1500)

-- Run the three real insertion fragments, the original upstream key poll / UE access helpers,
-- and our HUD on mock Engine objects. Native game and Windows calls are not executed.
local n=0
local function obj(fields)
    local v=fields or {}; n=n+1; v.id=n
    function v:IsValid()return not self.gone end
    function v:GetAddress() return self.id end
    function v:GetOuter()return self.outer end
    return v
end
local world,pc,player,pet,target,scene=obj(),obj(),obj(),obj(),obj(),obj()
for _,actor in ipairs({player,pet,target}) do
    actor.outer=world;actor.hp=100;actor.maximum=100
    actor.BP_PBZHatredManagerComponent=obj{HatredList={}}
end
target['Actor Config']=obj{['Difficulty Tag']={TagName='CharacterType.Difficulty.MiniBoss'}}
local currentTime,members,session,frozen,cut=10,{},'A',false,false
local queued,spawned,recalled,mail,widget,block=nil,0,0,{},nil,nil
local buttons,logs={},{}
function pc:GetInputAnalogKeyState(key)return buttons[key.KeyName] and 1 or 0 end
function pc:WasInputKeyJustPressed(key)return buttons[key.KeyName]==true end
function scene:IsInSequence()return cut end
function FName(s)return s end
ModifierKey={CONTROL=1,ALT=2,SHIFT=3}
function FindAllOf()return {}end
function StaticFindObject(path)
    local lib=obj()
    function lib:IsAnyClass()return true end
    function lib:GetWorldSubsystem(w,cls)assert(w==world and cls);return scene end
    function lib:Create(w,cls,owner)
        assert(w==world and owner==pc)
        widget=obj{WidgetTree=obj()}
        function widget:GetOwningPlayer()return pc end
        function widget:AddToViewport()self.visible=true end
        function widget:RemoveFromParent()self.visible=false end
        function widget:IsInViewport()return self.visible end
        function widget:SetVisibility(v)assert(v==3)end
        function widget:SetAlignmentInViewport(v)assert(v.X==.5)end
        function widget:SetDesiredSizeInViewport(v)assert(v.X>0)end
        function widget:SetPositionInViewport(v)assert(v.Y>0)end
        return widget
    end
    function lib:GetViewportSize()return {X=1920,Y=1080}end
    function lib:GetViewportScale()return 1 end
    function lib:Conv_StringToText(s)return s end
    return lib
end
local function noop()end
function StaticConstructObject(_,_,name)
    if name=='PG_InkCompanionCaptionRoot' then
        return obj{AddChildToOverlay=function()return obj{SetHorizontalAlignment=noop,SetVerticalAlignment=noop}end}
    end
    block=obj{Font={Size=12},SetJustification=noop,SetShadowOffset=noop,SetShadowColorAndOpacity=noop,SetFont=noop}
    function block:SetText(s)self.value=s end
    function block:GetText()return self.value end
    return block
end
local function log(s) logs[#logs+1]=s end
local poll=require('key_poll').new{controller=function()return pc end,log=log}
local support={gamePaused=function()return frozen end,
    companionManager={lookup=function(_,a)return a.row end}}
local due={}
local env=setmetatable({
    log=log,arenaSupport=support,self=support,observers={},keyPoll=poll,Config={RuntimePath='mock/Runtime'},
    GetCurrentWorld=function()return world end,GetPlayerPawn=function()return player end,GetRealPlayerController=function()return pc end,
    GameSeconds=function()return currentTime end, GetHP=function(a)return a.hp end,GetMaxHP=function(a)return a.maximum end,
    GetLocation=function(a)return {X=a==pet and 123 or 0,Y=0,Z=0}end,
    freeCamera={isFrozen=function()return frozen end,isActive=function()return false end},
    runtimeSession={status=function()return {game_ready=true,game_session=session}end},
    arena={members=function()return members end,ownsDirectCompanion=function(_,a)return a==pet end,
        spawn=function(_,path,team,amount,keep)
            assert(team=='companion' and amount==1 and keep)
            local pack=require('escorts').of('/Game/RenewalContent/Actors/Mobs/Normal/BP_Monster_DogTamer.BP_Monster_DogTamer_C')
            assert(pack[1].path==path)
            local policy=require('spawn_policy'); policy.enableAllCatalog();assert(policy.check(path))
            spawned=spawned+1;members[1]={team=team,actor=pet,class_path=path}
            return {ok=true,message='one'}
        end},
    panelRuntime={queueAction=function(_,fn,action)assert(action=='ink_call');queued=fn end,summonQueue={enabled=false}},
    companions={recall=function(_,a)assert(a==pet);recalled=recalled+1;return {ok=true}end},
    companionTargets={inspect=function()return due.enemy end},
    step=function(name,fn)assert(name=='inkTalk');fn()end,
    stop=function(name,mod,active)assert(name=='inkTalk');mod:silence(active)end,restoreNative=true,
}, {__index=_G})
local function fragment(name)return assert(loadfile('patch/'..name..'.txt','t',env))end
fragment('start')()
local update=fragment('tick')
local stop=fragment('stop')
local open=io.open
io.open=function(path,mode)
    assert(mode=='wb' and path=='mock/Runtime/../Scripts/ink_voice.tsv')
    return {write=function(_,s)mail[#mail+1]=s;return true end,close=function()return true end}
end
local function press(label)
    buttons={};poll:tick()
    buttons={LeftControl=true,[label]=true};poll:tick()
    buttons={};poll:tick()
end
local function advance(sec)
    currentTime=currentTime+sec;env.tickMembers=members;update()
end
local function execute()
    local fn=queued;queued=nil;assert(fn);fn()
end
local function lastLine()return (mail[#mail] or ''):match('^%d+\t[^\t]+\t(.-)\n$')end
local function hasLine(name)
    for i=#logs,1,-1 do if logs[i]:find('[Ink] '..name..' |',1,true) then return true end end
end
check('upstream key registration',support.inkTalk and poll.occupied(117,{1}) and poll.occupied(118,{1}) and poll.occupied(119,{1}))
advance(0);press('F7');advance(1)
check('empty roster silent',#mail==0)
press('F6');session='B';execute()
check('stale spawn cancelled',spawned==0)
press('F6');execute()
check('single dog through companion path',spawned==1 and #members==1)
press('F6');check('repeat key ignored',not queued)
advance(.5);advance(1)
check('HUD and TTS agree',widget and widget.visible and lastLine() and block.value=='阿墨　'..lastLine() and hasLine('hello'))
advance(5);check('subtitle expires',not widget.visible)
press('F6');execute()
check('second call only recalls',recalled==1 and spawned==1)
press('F7');advance(.5);check('ask via real key poll',hasLine('story') and widget.visible)
advance(3);press('F7');advance(.5);check('story reply',hasLine('reply'))
cut=true;advance(.5)
check('cutscene cancels speech',lastLine()=='' and not widget.visible)
local k=#mail
press('F6');execute();advance(1)
check('no recall during scene',recalled==1 and #mail==k)
cut=false;advance(8)
player.BP_PBZHatredManagerComponent.HatredList={target}
due.enemy=target;advance(.5)
check('tagged boss and pet share target',hasLine('focus'))
player.hp=15;advance(2)
check('health warning preempts',hasLine('danger'))
frozen=true;advance(0)
check('pause silences',lastLine()=='' and not widget.visible)
frozen=false;press('F8');advance(.5);k=#mail
advance(12);press('F7');advance(1)
check('mute prevents ambient and manual lines',#mail==k)
player.hp=100;press('F8');advance(.5)
check('unmute speaks',lastLine()~='')
pet.hp=0;advance(.5);press('F6');execute()
check('fallen pet stops speaking and blocks duplicate',lastLine()=='' and not widget.visible and spawned==1)
pet.hp=100;members[1].summoner=true;advance(.5);advance(2)
check('helper is excluded',lastLine()=='')
members[1].summoner=nil;target['Actor Config']=nil
target.AbilitySystemComponent=obj{GetGameplayTagCount=function(_,t)return t.TagName=='CharacterType.AI.Boss' and 1 or 0 end}
due.enemy=nil;advance(.5)
check('ability tag fallback',hasLine('boss'))
members={};advance(1)
check('dismissal silences',lastLine()=='' and not widget.visible)
members={{actor=pet,team='companion',class_path='different'}};k=#mail;advance(.5);advance(2)
check('different follower is silent',#mail==k)
members[1].class_path=require('escorts').of('/Game/RenewalContent/Actors/Mobs/Normal/BP_Monster_DogTamer.BP_Monster_DogTamer_C')[1].path
advance(.5)
check('matched companion returns',widget.visible and lastLine()~='')

-- Use the real bridge, class lookup, subsystem calls, FString wrapper and caption/TTS output.
local previousFind=StaticFindObject
local save,game,cls=obj(),obj(),obj()
local reads,document,broken=0,nil,false
local cfg=require('ink_settings')
function target:GetClass() return cls end
function cls:GetFName() return {ToString=function()return 'BP_Monster_Example_C' end} end
function game:GetCycleCount()return 1 end
function game:GetDifficultModeByte()return 3 end
function save:SaveJsonObjectToString()
    reads=reads+1
    if broken then error('DO-NOT-LOG') end
    return {ToString=function() return document end}
end
function StaticFindObject(path)
    local lib=previousFind(path)
    lib.path=path
    function lib:GetGameInstanceSubsystem(w,c)
        assert(w==world and c.path=='/Script/ProjectPBZ.PBZSaveLoadSubsystem')
        return save
    end
    local original=lib.GetWorldSubsystem
    function lib:GetWorldSubsystem(w,c)
        if w==world and c.path=='/Script/ProjectPBZ.PBZGameSystem' then return game end
        return original(self,w,c)
    end
    return lib
end
local function setRecord(a,k,b)
    document=('{"Private":"DO-NOT-LOG","BossRecord":{"BP_Monster_Example":{"Records":{"1_3":{"AttemptCount":%d,"KillCount":%d,"BestTimeMs":%d},"0_3":{"AttemptCount":4}}}}}'):format(a,k,b)
end
local function engage()
    session=session..'x'
    player.BP_PBZHatredManagerComponent.HatredList={target}
    due.enemy=target
    advance(1)
end
local function disengage()
    player.BP_PBZHatredManagerComponent.HatredList={}
    due.enemy=nil
    advance(9)
end
cfg.debug=true
setRecord(20,0,0)
engage()
check('real bridge selects current cycle/level and plays supportive caption',reads==1 and hasLine('standBy') and block.value=='阿墨　'..lastLine())
advance(4);setRecord(21,1,62000);disengage()
check('real bridge confirms hard-won kill through TTS and HUD',reads==2 and hasLine('hardWon') and block.value=='阿墨　'..lastLine())
engage();advance(4);setRecord(22,2,55500);disengage()
check('real bridge recognizes rematch and personal best',reads==4 and hasLine('rematch') and hasLine('faster'))
broken=true;engage()
check('unavailable native function leaves original focus line',reads==5 and logs[#logs]:find('[Ink] focus |',1,true))
cfg.bossHistory=false;engage();advance(4);disengage()
check('setting disables all snapshot calls',reads==5 and logs[#logs]:find('[Ink] after |',1,true))
check('debug contains compact stats only',table.concat(logs):find('attempts=20 kills=0',1,true)
    and not table.concat(logs):find('DO-NOT-LOG',1,true))
-- A fallback global search must never read from a different game instance.
local lookup=StaticFindObject
local instance=obj()
world.OwningGameInstance=instance
save.outer=obj()
game.outer=world
function StaticFindObject(path)
    if path=='/Script/Engine.Default__SubsystemBlueprintLibrary' then return nil end
    return lookup(path)
end
function FindFirstOf(name)
    if name=='PBZSaveLoadSubsystem' then return save end
    if name=='PBZGameSystem' then return game end
end
broken=false
local records=require('ink_records')
check('stale game instance rejected before reading',records.read(world)==nil and reads==5)
save.outer=instance
local fallback=records.read(world)
check('validated fallback finds live subsystems',fallback and fallback.key=='1_3' and reads==6)
StaticFindObject=lookup
cfg.debug=false;cfg.bossHistory=true
stop()
check('unload cleanup',support.inkTalk.alive==false and lastLine()=='' and not widget.visible)
io.open=open
local ids={}
for _,s in ipairs(mail) do
    local id=s:match('^%d+\t([^\t]+)\t[^%c]*\n$')
    assert(id and not ids[id]);ids[id]=true
end
check('voice sequence IDs are unique',true)
print('All '..count..' checks passed. No live game was used.')
