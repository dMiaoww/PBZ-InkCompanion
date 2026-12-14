-- Adapted from LingYi-Liang/PhantomGladiator, battle_clock_hud.lua
-- Copyright (c) 2026 LingYi-Liang, MIT. See LICENSE-PhantomGladiator.txt.
-- 只创建属于本扩展的字幕控件。原生 Boss 血条和助手的计时控件都不接管。
local U = require('ue_observe')
local Hud = {}
local CLASS = '/Game/PBZContent/UI/Hud/WB_BossHPBar.WB_BossHPBar_C'
local ROOT = 'PG_InkCompanionCaptionRoot'

local function call(obj,method,...)
    assert(U.valid(obj),'invalid widget object '..method)
    return obj[method](obj,...)
end
local function library(path)
    local v=StaticFindObject(path)
    assert(U.valid(v),'missing '..path)
    return v
end
local function same(a,b)
    local key=U.key(a)
    return key~=nil and key==U.key(b)
end
local function clearOld()
    local ok,items=pcall(FindAllOf,'WB_BossHPBar_C')
    if not ok then return end
    for _,w in ipairs(U.array(items or {}) or {}) do
        pcall(function()
            local root=U.field(U.field(w,'WidgetTree'),'RootWidget')
            if U.valid(root) and root:GetFName():ToString():sub(1,#ROOT)==ROOT then
                call(w,'RemoveFromParent')
            end
        end)
    end
end

function Hud.new(settings,log)
    local self = {}
    local record,checked
    function self:clear(allowNative)
        local r=record
        record=nil
        if r and allowNative~=false then
            pcall(function() call(r.widget,'RemoveFromParent') end)
        end
    end
    local function create(world,pc,player)
        local cls=StaticFindObject(CLASS)
        if not U.valid(cls) then cls=LoadAsset(CLASS) end
        assert(U.valid(cls) and call(cls,'IsAnyClass')==true,'no HUD class')
        local widget=call(library('/Script/UMG.Default__WidgetBlueprintLibrary'),'Create',world,cls,pc)
        assert(U.valid(widget),'widget creation failed')
        record={widget=widget, world=U.key(world), pc=U.key(pc), player=U.key(player)}
        assert(same(call(widget,'GetOwningPlayer'),pc),'owner mismatch')
        local tree=U.field(widget,'WidgetTree')
        assert(U.valid(tree),'no widget tree')
        local overlay=StaticConstructObject(library('/Script/UMG.Overlay'),tree,FName(ROOT))
        local block=StaticConstructObject(library('/Script/UMG.TextBlock'),tree,FName('PG_InkCompanionText'))
        assert(U.valid(overlay) and U.valid(block),'no text block')
        local slot=call(overlay,'AddChildToOverlay',block)
        call(slot,'SetHorizontalAlignment',2)
        call(slot,'SetVerticalAlignment',2)
        call(block,'SetJustification',1)
        call(block,'SetShadowOffset',{X=2,Y=2})
        call(block,'SetShadowColorAndOpacity',{R=0,G=0,B=0,A=.95})
        tree.RootWidget=overlay
        assert(same(U.field(tree,'RootWidget'),overlay),'wrong root')
        widget.Character=player
        record.text=block
        call(widget,'SetVisibility',3) -- HitTestInvisible
        call(widget,'AddToViewport',-1)
    end

    local function show(world,pc,player,value)
        if not checked then checked=true; clearOld() end
        if record and (record.world~=U.key(world) or record.pc~=U.key(pc) or record.player~=U.key(player)
                or not U.valid(record.widget) or not U.valid(record.text)
                or call(record.widget,'IsInViewport')~=true) then self:clear() end
        if not record then create(world,pc,player) end
        local layout=library('/Script/UMG.Default__WidgetLayoutLibrary')
        local size=call(layout,'GetViewportSize',world)
        local scale=call(layout,'GetViewportScale',world)
        local x,y=U.struct(size,'X'),U.struct(size,'Y')
        assert(type(x)=='number' and type(y)=='number' and type(scale)=='number' and scale>0 and x>0 and y>0,'no viewport')
        local w,h=x/scale,y/scale
        local vertical=math.max(.1,math.min(.90,tonumber(settings.height) or .76))
        local block,widget=record.text,record.widget
        local count=utf8.len(value) or #value
        local font=U.field(block,'Font')
        assert(U.struct(font,'Size')~=nil,'no font')
        font.Size=math.floor(math.max(10,math.min(tonumber(settings.font) or 26,36,w*.89/(count*1.4))))
        call(block,'SetFont',font)
        call(widget,'SetAlignmentInViewport',{X=.5,Y=.5})
        call(widget,'SetDesiredSizeInViewport',{X=w*.96,Y=90})
        call(widget,'SetPositionInViewport',{X=w/2,Y=h*vertical},false)
        call(block,'SetText',call(library('/Script/Engine.Default__KismetTextLibrary'),'Conv_StringToText',value))
        call(widget,'SetVisibility',3)
        local actual=call(block,'GetText')
        assert((type(actual)=='string' and actual or actual:ToString())==value,'subtitle readback failed')
        assert(call(widget,'IsInViewport')==true,'not in viewport')
    end
    function self:draw(world,pc,player,value)
        if not settings.subtitles or not value then self:clear(); return end
        local ok,why=pcall(show,world,pc,player,value)
        if not ok then
            self:clear()
            if not self.warned then log('[Ink] 字幕控件不可用，语音可独立运行。'..tostring(why));self.warned=true end
        elseif not self.confirmed then
            self.confirmed=true
            log('[Ink] 字幕控件与文本已读回。')
        end
    end
    return self
end
return Hud
