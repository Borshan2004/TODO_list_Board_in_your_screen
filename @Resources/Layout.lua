-- Dynamic 3-column masonry auto-flow engine for MyGlassDashboard
-- Pure ASCII / UTF-8 without BOM (required by Rainmeter's embedded Lua 5.1)

local PAD_L = 40
local PAD_T = 36
local PAD_R = 36
local PAD_B = 44

local initTicks = 0

function Update()
    initTicks = initTicks + 1
    if initTicks <= 2 then
        Reflow()
        if initTicks == 2 then
            SKIN:Bang('!SetOption', 'MeasureLayout', 'UpdateDivider', '-1')
        end
    end
    return 0
end

local function trim(s)
    if s == nil then return '' end
    return (string.gsub(tostring(s), '^%s*(.-)%s*$', '%1'))
end

local function getVar(name)
    return trim(SKIN:GetVariable(name, ''))
end

local function hideMeter(name)
    local m = SKIN:GetMeter(name)
    if m == nil then return end
    SKIN:Bang('!SetOption', name, 'X', 0)
    SKIN:Bang('!SetOption', name, 'Y', 0)
    SKIN:Bang('!HideMeter', name)
    SKIN:Bang('!UpdateMeter', name)
end

local function setCardBg(meterName, px, py, pw, ph)
    SKIN:Bang('!SetOption', meterName, 'X', px - PAD_L)
    SKIN:Bang('!SetOption', meterName, 'Y', py - PAD_T)
    SKIN:Bang('!SetOption', meterName, 'W', pw + PAD_L + PAD_R)
    SKIN:Bang('!SetOption', meterName, 'H', ph + PAD_T + PAD_B)
    SKIN:Bang('!ShowMeter', meterName)
    SKIN:Bang('!UpdateMeter', meterName)
end

local function setFastener(meterName, x, y)
    SKIN:Bang('!SetOption', meterName, 'X', math.floor(x + 0.5))
    SKIN:Bang('!SetOption', meterName, 'Y', math.floor(y + 0.5))
    SKIN:Bang('!ShowMeter', meterName)
    SKIN:Bang('!UpdateMeter', meterName)
end

local function placeText(name, text, x, y, w)
    SKIN:Bang('!SetOption', name, 'X', math.floor(x + 0.5))
    SKIN:Bang('!SetOption', name, 'Y', math.floor(y + 0.5))
    SKIN:Bang('!SetOption', name, 'W', math.floor(w + 0.5))
    SKIN:Bang('!SetOption', name, 'Text', text)
    SKIN:Bang('!ShowMeter', name)
    SKIN:Bang('!UpdateMeter', name)
    local m = SKIN:GetMeter(name)
    if m == nil then return 0 end
    return m:GetH()
end

local function placeLine(name, x1, y1, x2, y2, color)
    local m = SKIN:GetMeter(name)
    if m == nil then return end
    local yy = math.floor(y1 + 0.5)
    local shape = string.format('Line %d,%d,%d,%d | StrokeWidth 1 | Stroke Color %s',
        math.floor(x1 + 0.5), yy, math.floor(x2 + 0.5), yy, color)
    SKIN:Bang('!SetOption', name, 'X', 0)
    SKIN:Bang('!SetOption', name, 'Y', 0)
    SKIN:Bang('!SetOption', name, 'Shape', shape)
    SKIN:Bang('!ShowMeter', name)
    SKIN:Bang('!UpdateMeter', name)
end

local function applyTodoStyle(index, isHover)
    local name = 'Todo' .. index
    local done = getVar('Todo' .. index .. 'Done') == '1'
    local ink = getVar('Ink')
    local inkDone = getVar('InkDone')
    local inkHover = '34,27,22,255'
    local boxOff = getVar('BoxOff')
    local boxOn = getVar('BoxOn')
    local text = getVar('Todo' .. index)
    if text == '' then return end

    local prefix = done and (boxOn .. '   ') or (boxOff .. '   ')
    local color = isHover and inkHover or (done and inkDone or ink)
    local pattern = done and '   .+' or '^$'

    SKIN:Bang('!SetOption', name, 'Text', prefix .. text)
    SKIN:Bang('!SetOption', name, 'FontColor', color)
    SKIN:Bang('!SetOption', name, 'InlineSetting', 'Strikethrough')
    SKIN:Bang('!SetOption', name, 'InlinePattern', pattern)
    SKIN:Bang('!UpdateMeter', name)
end

function ToggleTodo(index)
    local varName = 'Todo' .. index .. 'Done'
    local cur = getVar(varName) == '1'
    local nextVal = cur and '0' or '1'
    SKIN:Bang('!SetVariable', varName, nextVal)
    local dataFile = SKIN:ReplaceVariables('#@#UserData.inc')
    SKIN:Bang('!WriteKeyValue', 'Variables', varName, nextVal, dataFile)
    applyTodoStyle(index, false)
    SKIN:Bang('!Redraw')
end

function HoverTodo(index, isOver)
    applyTodoStyle(index, isOver == 1)
    SKIN:Bang('!Redraw')
end

local function countSlots(prefix)
    local i = 1
    while SKIN:GetMeter(prefix .. i) ~= nil do
        i = i + 1
    end
    return i - 1
end

local function layoutClassNotes(px, py, pw)
    local mx = 26
    local cw = pw - mx * 2
    local y = py + 26
    local bullet = getVar('Bullet')

    local heading = getVar('ClassHeadingText')
    if heading ~= '' then
        local h = placeText('ClassHeading', heading, px + pw * 0.5, y, cw)
        y = y + h + 10
    else
        hideMeter('ClassHeading')
    end

    placeLine('ClassRule', px + mx, y, px + pw - mx, y, '250,243,232,78')
    y = y + 12

    local tag = getVar('ClassTagText')
    if tag ~= '' then
        local h = placeText('ClassTag', tag, px + mx, y, cw)
        y = y + h + 10
    else
        hideMeter('ClassTag')
    end

    local n = countSlots('ClassLine')
    local visible = 0
    for i = 1, n do
        local mName = 'ClassLine' .. i
        local txt = getVar('ClassLine' .. i)
        if txt ~= '' then
            visible = visible + 1
            local first = string.sub(txt, 1, 1)
            local display = txt
            if first ~= '-' and first ~= '*' and string.sub(txt, 1, #bullet) ~= bullet then
                display = bullet .. '  ' .. txt
            end
            local h = placeText(mName, display, px + mx, y, cw)
            y = y + h + 9
        else
            hideMeter(mName)
        end
    end

    if visible > 0 then y = y - 9 end
    local ph = math.max(150, (y - py) + 28)
    setCardBg('CardClassBg', px, py, pw, ph)
    setFastener('TapeClass', px + 95 - 52, py - 22)
    return py + ph
end

local function layoutTodo(px, py, pw)
    local mx = 22
    local cw = pw - mx * 2
    local y = py + 34

    local heading = getVar('TodoHeadingText')
    if heading ~= '' then
        local h = placeText('TodoHeading', heading, px + pw * 0.5, y, cw)
        y = y + h + 3
    else
        hideMeter('TodoHeading')
    end

    local sub = getVar('TodoSubText')
    if sub ~= '' then
        local h = placeText('TodoSub', sub, px + pw * 0.5, y, cw)
        y = y + h + 11
    else
        hideMeter('TodoSub')
    end

    placeLine('TodoRule', px + mx, y, px + pw - mx, y, '198,184,164,148')
    y = y + 13

    local n = countSlots('Todo')
    local visibleList = {}
    for i = 1, n do
        local txt = getVar('Todo' .. i)
        if txt ~= '' then
            table.insert(visibleList, i)
        else
            hideMeter('Todo' .. i)
        end
    end

    local sepCount = countSlots('TodoSep')
    for s = 1, sepCount do
        hideMeter('TodoSep' .. s)
    end

    for idx, i in ipairs(visibleList) do
        local mName = 'Todo' .. i
        applyTodoStyle(i, false)
        SKIN:Bang('!SetOption', mName, 'X', px + mx)
        SKIN:Bang('!SetOption', mName, 'Y', math.floor(y + 0.5))
        SKIN:Bang('!SetOption', mName, 'W', cw)
        SKIN:Bang('!ShowMeter', mName)
        SKIN:Bang('!UpdateMeter', mName)
        local m = SKIN:GetMeter(mName)
        local h = m and m:GetH() or 20
        y = y + h

        if idx < #visibleList then
            y = y + 8
            if idx <= sepCount then
                placeLine('TodoSep' .. idx, px + mx, y, px + pw - mx, y, '204,192,174,78')
            end
            y = y + 8
        end
    end

    local ph = math.max(165, (y - py) + 28)
    setCardBg('CardTodoBg', px, py, pw, ph)
    setFastener('PinTodo', px + pw * 0.5 - 28, py + 8 - 28)
    return py + ph
end

local function layoutProjects(px, py, pw)
    local mx = 26
    local cw = pw - mx * 2
    local y = py + 28

    local heading = getVar('ProjectHeadingText')
    if heading ~= '' then
        local h = placeText('ProjectHeading', heading, px + pw * 0.5, y, cw)
        y = y + h + 3
    else
        hideMeter('ProjectHeading')
    end

    local sub = getVar('ProjectSubText')
    if sub ~= '' then
        local h = placeText('ProjectSub', sub, px + pw * 0.5, y, cw)
        y = y + h + 11
    else
        hideMeter('ProjectSub')
    end

    placeLine('ProjectRule', px + mx, y, px + pw - mx, y, '152,136,118,125')
    y = y + 13

    local n = countSlots('Project')
    local visibleList = {}
    for i = 1, n do
        local txt = getVar('Project' .. i)
        if txt ~= '' then
            table.insert(visibleList, { i = i, txt = txt })
        else
            hideMeter('Project' .. i)
        end
    end

    local sepCount = countSlots('ProjectSep')
    for s = 1, sepCount do
        hideMeter('ProjectSep' .. s)
    end

    local accent = getVar('AccentNum')
    for idx, entry in ipairs(visibleList) do
        local mName = 'Project' .. entry.i
        local display = entry.txt
        if not string.match(display, '^%d%d%s') then
            display = string.format('%02d   %s', idx, display)
        end
        SKIN:Bang('!SetOption', mName, 'InlineSetting', 'Color | ' .. accent)
        SKIN:Bang('!SetOption', mName, 'InlinePattern', '^%d%d')
        local h = placeText(mName, display, px + mx, y, cw)
        y = y + h

        if idx < #visibleList then
            y = y + 8
            if idx <= sepCount then
                placeLine('ProjectSep' .. idx, px + mx, y, px + pw - mx, y, '152,136,118,58')
            end
            y = y + 8
        end
    end

    local ph = math.max(165, (y - py) + 28)
    setCardBg('CardProjectsBg', px, py, pw, ph)
    setFastener('TapeProjects', px + pw * 0.5 - 52, py - 22)
    return py + ph
end

local function layoutQuote(px, py, pw)
    local mx = 16
    local cw = pw - mx * 2
    local y = py + 44

    local n = countSlots('QuoteLine')
    local visible = 0
    for i = 1, n do
        local mName = 'QuoteLine' .. i
        local txt = getVar('QuoteLine' .. i)
        if txt ~= '' then
            visible = visible + 1
            local h = placeText(mName, txt, px + pw * 0.5, y, cw)
            y = y + h + 4
        else
            hideMeter(mName)
        end
    end

    if visible > 0 then y = y - 4 end
    local ph = math.max(135, (y - py) + 34)
    setCardBg('CardQuoteBg', px, py, pw, ph)
    setFastener('PinQuote', px + pw * 0.5 - 28, py + 8 - 28)
    return py + ph
end

local function layoutWip(px, py, pw)
    local mx = 22
    local cw = pw - mx * 2
    local y = py + 24

    local heading = getVar('WipHeadingText')
    if heading ~= '' then
        local h = placeText('WipHeading', heading, px + pw * 0.5, y, cw)
        y = y + h + 10
    else
        hideMeter('WipHeading')
    end

    placeLine('WipRule', px + mx, y, px + pw - mx, y, '240,236,224,90')
    y = y + 12

    local sub = getVar('WipSubText')
    if sub ~= '' then
        local h = placeText('WipSub', sub, px + mx, y, cw)
        y = y + h + 8
    else
        hideMeter('WipSub')
    end

    local n = countSlots('WipLine')
    local visible = 0
    for i = 1, n do
        local mName = 'WipLine' .. i
        local txt = getVar('WipLine' .. i)
        if txt ~= '' then
            visible = visible + 1
            if visible == 1 then
                SKIN:Bang('!SetOption', mName, 'FontSize', 13)
                SKIN:Bang('!SetOption', mName, 'FontWeight', 600)
                SKIN:Bang('!SetOption', mName, 'FontColor', getVar('Cream'))
            else
                SKIN:Bang('!SetOption', mName, 'FontSize', 10)
                SKIN:Bang('!SetOption', mName, 'FontWeight', 400)
                SKIN:Bang('!SetOption', mName, 'FontColor', getVar('SageLight'))
            end
            local h = placeText(mName, txt, px + mx, y, cw)
            y = y + h + 6
        else
            hideMeter(mName)
        end
    end

    if visible > 0 then y = y - 6 end
    local ph = math.max(140, (y - py) + 26)
    setCardBg('CardWipBg', px, py, pw, ph)
    setFastener('TapeWip', px + pw * 0.5 - 52, py - 22)
    return py + ph
end

local function layoutPhoto(px, py, pw)
    -- Recessed instant-film photo window is fixed at top (y+15 .. y+169, x+15 .. x+257)
    local innerW = pw - 42
    local t1 = getVar('PhotoTitle1')
    local t2 = getVar('PhotoTitle2')
    local has1 = t1 ~= ''
    local has2 = t2 ~= ''

    if has1 and has2 then
        local h1 = placeText('PhotoTitle1', t1, px + pw * 0.5, py + 62, innerW)
        placeText('PhotoTitle2', t2, px + pw * 0.5, py + 62 + h1 + 2, innerW)
    elseif has1 then
        placeText('PhotoTitle1', t1, px + pw * 0.5, py + 76, innerW)
        hideMeter('PhotoTitle2')
    elseif has2 then
        hideMeter('PhotoTitle1')
        placeText('PhotoTitle2', t2, px + pw * 0.5, py + 76, innerW)
    else
        hideMeter('PhotoTitle1')
        hideMeter('PhotoTitle2')
    end

    -- Bottom white chin stretches smoothly if caption wraps onto multiple lines!
    local cap = getVar('PhotoCaption')
    local chinStart = py + 169
    local capY = chinStart + 18
    local capBottom = chinStart + 58
    if cap ~= '' then
        local ch = placeText('PhotoCaption', cap, px + pw * 0.5, capY, pw - 28)
        capBottom = math.max(chinStart + 68, capY + ch + 18)
    else
        hideMeter('PhotoCaption')
        capBottom = chinStart + 58
    end

    local ph = capBottom - py
    setCardBg('CardPhotoBg', px, py, pw, ph)
    setFastener('PinPhoto', px + pw * 0.5 - 28, py + 6 - 28)
    return py + ph
end

function Reflow()
    -- Column 1: Class Notes -> Quote
    local classBottom = layoutClassNotes(42, 58, 296)
    local quoteBottom = layoutQuote(72, classBottom + 36, 236)

    -- Column 2: To Do -> W I P
    local todoBottom = layoutTodo(366, 38, 216)
    local wipBottom = layoutWip(352, todoBottom + 32, 244)

    -- Column 3: Projects -> Polaroid
    local projBottom = layoutProjects(624, 58, 282)
    local photoBottom = layoutPhoto(629, projBottom + 32, 272)

    -- Explicitly update invisible CanvasBounds shape so DynamicWindowSize=1
    -- grows and shrinks the skin window instantaneously on every Reflow()
    local maxW = 942
    local maxH = math.max(quoteBottom, wipBottom, photoBottom) + PAD_B
    local boundsShape = string.format('Rectangle 0,0,%d,%d | Fill Color 0,0,0,1 | StrokeWidth 0',
        math.floor(maxW + 0.5), math.floor(maxH + 0.5))
    SKIN:Bang('!SetOption', 'CanvasBounds', 'Shape', boundsShape)
    SKIN:Bang('!UpdateMeter', 'CanvasBounds')
    SKIN:Bang('!Redraw')
end