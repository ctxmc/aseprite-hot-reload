local function hash_bytes(h, s)
  if s == nil then return h end
  s = tostring(s)
  for i = 1, #s do
    h = h ~ string.byte(s, i)
    h = (h * 16777619) & 0xFFFFFFFF
  end
  return h
end

local function hash_value(h, v)
  h = hash_bytes(h, tostring(v))
  h = hash_bytes(h, "|")
  return h
end

local function hash_color(h, c)
  if c == nil then
    return hash_bytes(h, "nilcolor|")
  end
  h = hash_value(h, c.red)
  h = hash_value(h, c.green)
  h = hash_value(h, c.blue)
  h = hash_value(h, c.alpha)
  return h
end

local function clone_color(c)
  if c == nil then return nil end
  return Color{ red = c.red, green = c.green, blue = c.blue, alpha = c.alpha }
end

local function mode_to_format(mode)
  if mode == ColorMode.RGB then return "rgb" end
  if mode == ColorMode.GRAYSCALE then return "grayscale" end
  if mode == ColorMode.INDEXED then return "indexed" end
  return nil
end

local function hash_rect(h, r)
  if r == nil then return hash_bytes(h, "nilrect|") end
  h = hash_value(h, r.x)
  h = hash_value(h, r.y)
  h = hash_value(h, r.width)
  h = hash_value(h, r.height)
  return h
end

local function hash_image(h, img)
  if img == nil then return hash_bytes(h, "nilimg|") end
  h = hash_value(h, img.width)
  h = hash_value(h, img.height)
  h = hash_value(h, img.colorMode)
  h = hash_bytes(h, img.bytes)
  return h
end

local function hash_tileset(h, ts)
  h = hash_value(h, ts.name)
  h = hash_value(h, ts.baseIndex)
  h = hash_value(h, ts.data)
  h = hash_rect(h, ts.grid and Rectangle(ts.grid.origin.x, ts.grid.origin.y,
                                         ts.grid.tileSize.width, ts.grid.tileSize.height))
  h = hash_value(h, #ts)
  for i = 0, #ts - 1 do
    local tile = ts:tile(i)
    if tile then
      h = hash_image(h, tile.image)
    end
  end
  return h
end

local function hash_layer(h, layer, depth)
  h = hash_bytes(h, "LAYER{")
  h = hash_value(h, depth)
  h = hash_value(h, layer.name)
  h = hash_value(h, layer.isGroup)
  h = hash_value(h, layer.isVisible)
  h = hash_value(h, layer.isEditable)
  h = hash_value(h, layer.isBackground)
  h = hash_value(h, layer.isTilemap)
  h = hash_value(h, layer.isContinuous)
  if layer.isGroup then
    h = hash_value(h, layer.isCollapsed)
    h = hash_value(h, layer.isExpanded)
  else
    h = hash_value(h, layer.opacity)
    h = hash_value(h, layer.blendMode)
  end
  h = hash_color(h, layer.color)
  h = hash_value(h, layer.data)
  if layer.isGroup then
    for _, child in ipairs(layer.layers) do
      h = hash_layer(h, child, depth + 1)
    end
  end
  h = hash_bytes(h, "}LAYER")
  return h
end

-- Hash the content of a sprite (or a Sprite loaded from disk).
function sprite_signature(spr)
  local h = 2166136261
  h = hash_bytes(h, "SPRITE{")
  h = hash_value(h, spr.width)
  h = hash_value(h, spr.height)
  h = hash_value(h, spr.colorMode)
  h = hash_value(h, spr.transparentColor)
  local g = spr.gridBounds
  if g then h = hash_rect(h, g) end
  h = hash_value(h, spr.data)
  if spr.color then h = hash_color(h, spr.color) end

  -- Palettes
  h = hash_value(h, #spr.palettes)
  for pi = 1, #spr.palettes do
    local pal = spr.palettes[pi]
    h = hash_value(h, #pal)
    for ci = 0, #pal - 1 do
      h = hash_color(h, pal:getColor(ci))
    end
  end

  -- Frames / durations
  h = hash_value(h, #spr.frames)
  for i = 1, #spr.frames do
    h = hash_value(h, string.format("%.9g", spr.frames[i].duration or 0))
  end

  -- Layers
  for _, layer in ipairs(spr.layers) do
    h = hash_layer(h, layer, 0)
  end

  -- Cels in layer+frame order
  local function hash_cels(layers)
    for _, layer in ipairs(layers) do
      if layer.isGroup then
        hash_cels(layer.layers)
      else
        for fi = 1, #spr.frames do
          local cel = layer:cel(fi)
          if cel then
            h = hash_bytes(h, "CEL{")
            h = hash_value(h, layer.name)
            h = hash_value(h, fi)
            h = hash_value(h, cel.position.x)
            h = hash_value(h, cel.position.y)
            h = hash_value(h, cel.opacity)
            h = hash_value(h, cel.zIndex)
            h = hash_color(h, cel.color)
            h = hash_value(h, cel.data)
            h = hash_image(h, cel.image)
            h = hash_bytes(h, "}CEL")
          end
        end
      end
    end
  end
  hash_cels(spr.layers)

  -- Tilesets
  h = hash_value(h, #spr.tilesets)
  for _, ts in ipairs(spr.tilesets) do
    h = hash_bytes(h, "TS{")
    h = hash_tileset(h, ts)
    h = hash_bytes(h, "}TS")
  end

  -- Tags
  h = hash_value(h, #spr.tags)
  for _, tag in ipairs(spr.tags) do
    h = hash_bytes(h, "TAG{")
    h = hash_value(h, tag.name)
    h = hash_value(h, tag.fromFrame.frameNumber)
    h = hash_value(h, tag.toFrame.frameNumber)
    h = hash_value(h, tag.aniDir)
    h = hash_value(h, tag.repeats)
    h = hash_color(h, tag.color)
    h = hash_value(h, tag.data)
    h = hash_bytes(h, "}TAG")
  end

  -- Slices
  h = hash_value(h, #spr.slices)
  for _, sl in ipairs(spr.slices) do
    h = hash_bytes(h, "SL{")
    h = hash_value(h, sl.name)
    h = hash_rect(h, sl.bounds)
    h = hash_rect(h, sl.center)
    local p = sl.pivot
    if p then
      h = hash_value(h, p.x)
      h = hash_value(h, p.y)
    else
      h = hash_bytes(h, "nopiv|")
    end
    h = hash_color(h, sl.color)
    h = hash_value(h, sl.data)
    h = hash_bytes(h, "}SL")
  end

  h = hash_bytes(h, "}SPRITE")
  return h
end

local function copy_tileset(dst, src_ts)
  local grid = Grid(src_ts.grid)
  local dst_ts = dst:newTileset(grid)
  dst_ts.name = src_ts.name
  dst_ts.baseIndex = src_ts.baseIndex
  dst_ts.data = src_ts.data
  if src_ts.color ~= nil then
    pcall(function() dst_ts.color = clone_color(src_ts.color) end)
  end
  local n = #src_ts
  for i = 1, n - 1 do
    dst:newTile(dst_ts)
  end
  for i = 1, n - 1 do
    local st = src_ts:tile(i)
    local dt = dst_ts:tile(i)
    if st and dt and st.image then
      dt.image = st.image:clone()
    end
  end
  return dst_ts
end

local function collect_layers_postorder(layers, out)
  for _, layer in ipairs(layers) do
    if layer.isGroup then
      collect_layers_postorder(layer.layers, out)
    end
    out[#out + 1] = layer
  end
end

local function collect_layers_flat(layers, out)
  for _, layer in ipairs(layers) do
    out[#out + 1] = layer
    if layer.isGroup then
      collect_layers_flat(layer.layers, out)
    end
  end
end

local function collect_source_entries(layers, prefix, out)
  for i, layer in ipairs(layers) do
    local p = prefix ~= "" and (prefix .. "/" .. i) or tostring(i)
    out[#out + 1] = { layer = layer, path = p }
    if layer.isGroup then
      collect_source_entries(layer.layers, p, out)
    end
  end
  return out
end

local function apply_layer_props(src_layer, dst_layer)
  dst_layer.name = src_layer.name
  dst_layer.isVisible = src_layer.isVisible
  dst_layer.isEditable = src_layer.isEditable
  if src_layer.isGroup then
    if src_layer.isCollapsed ~= nil then
      pcall(function() dst_layer.isCollapsed = src_layer.isCollapsed end)
    end
  else
    if not src_layer.isBackground then
      dst_layer.opacity = src_layer.opacity
      dst_layer.blendMode = src_layer.blendMode
    end
    if src_layer.isContinuous ~= nil then
      pcall(function() dst_layer.isContinuous = src_layer.isContinuous end)
    end
  end
  if src_layer.color ~= nil then
    pcall(function() dst_layer.color = clone_color(src_layer.color) end)
  end
  dst_layer.data = src_layer.data
end

local function layer_index_path(layers, target, prefix)
  prefix = prefix or ""
  for i, layer in ipairs(layers) do
    local p = prefix .. i
    if layer == target then return p end
    if layer.isGroup then
      local found = layer_index_path(layer.layers, target, p .. "/")
      if found then return found end
    end
  end
  return nil
end

local function layer_by_index_path(layers, path)
  local pos = 1
  for part in string.gmatch(path, "[^/]+") do
    local idx = tonumber(part)
    if not idx or not layers[idx] then return nil end
    local layer = layers[idx]
    pos = pos + #part + 1
    if pos > #path then return layer end
    if not layer.isGroup then return nil end
    layers = layer.layers
  end
  return nil
end

-- Synchronize `dst` in place from `src` (a Sprite loaded from disk).
-- Returns true on success, or nil, err.
function sync_sprite(dst, src, prev_active_override, saved_view)
  local prev_active = prev_active_override
  if prev_active == nil then prev_active = app.activeSprite end
  local was_active = (prev_active == dst)
  local prev_frame = nil
  local prev_layer_path = nil
  if was_active then
    if saved_view then
      prev_frame = saved_view.frame
      prev_layer_path = saved_view.layer_path
    else
      prev_frame = app.frame and app.frame.frameNumber or nil
      local ly = app.activeLayer
      if ly then prev_layer_path = layer_index_path(dst.layers, ly) end
    end
  end

  local mode = mode_to_format(src.colorMode)
  if dst.colorMode ~= src.colorMode and mode == nil then
    return nil, "unsupported sprite color mode"
  end

  app.activeSprite = dst

  local ok, err = pcall(function()
    app.transaction("Hot reload", function()
      if dst.colorMode ~= src.colorMode then
        app.command.ChangePixelFormat{ format = mode, ui = false }
        if dst.colorMode ~= src.colorMode then
          error("could not change color mode")
        end
      end
      if dst.width ~= src.width or dst.height ~= src.height then
        dst:resize(src.width, src.height)
      end

      -- Snapshot source structure and destination old pieces.
      local src_entries = collect_source_entries(src.layers, "", {})

      local src_tilesets = {}
      for i, ts in ipairs(src.tilesets) do src_tilesets[i] = ts end
      local old_tilesets = {}
      for i, ts in ipairs(dst.tilesets) do old_tilesets[i] = ts end
      local old_layers = {}
      collect_layers_postorder(dst.layers, old_layers)
      local old_frame_count = #dst.frames

      -- Copy tilesets first (so tilemap layers can reference them).
      local new_tilesets = {}
      for i, sts in ipairs(src_tilesets) do
        new_tilesets[i] = copy_tileset(dst, sts)
      end

      -- Create all new layers.
      local layer_map = {}
      local cleanup_tilesets = {}
      local function create_layers(slayers, prefix)
        for i, slayer in ipairs(slayers) do
          local p = prefix ~= "" and (prefix .. "/" .. i) or tostring(i)
          local nl
          if slayer.isGroup then
            nl = dst:newGroup()
          elseif slayer.isTilemap then
            app.command.NewLayer{ tilemap = true, top = true }
            nl = app.activeLayer
            local src_ts = slayer.tileset
            local copied = nil
            for j, sts in ipairs(src_tilesets) do
              if sts == src_ts then copied = new_tilesets[j] break end
            end
            if not copied then error("tilemap layer has unknown tileset") end
            local default_ts = nl.tileset
            nl.tileset = copied
            if default_ts and default_ts ~= copied then
              cleanup_tilesets[#cleanup_tilesets + 1] = default_ts
            end
          else
            nl = dst:newLayer()
          end
          layer_map[p] = nl
          if slayer.isGroup then
            create_layers(slayer.layers, p)
          end
        end
      end
      create_layers(src.layers, "")

      -- Append empty frames for the new content.
      for i = 1, #src.frames do
        dst:newEmptyFrame(#dst.frames + 1)
      end

      -- Delete old layers (children first) and old frames.
      for _, old in ipairs(old_layers) do
        dst:deleteLayer(old)
      end
      for i = 1, old_frame_count do
        if #dst.frames > 0 then
          dst:deleteFrame(dst.frames[1])
        end
      end

      -- Delete old tilesets and temporary default tilesets.
      for _, ts in ipairs(old_tilesets) do
        pcall(function() dst:deleteTileset(ts) end)
      end
      for _, ts in ipairs(cleanup_tilesets) do
        pcall(function() dst:deleteTileset(ts) end)
      end

      -- Rebuild layer hierarchy and ordering.
      local function arrange(slayers, parent_new, prefix)
        for i, slayer in ipairs(slayers) do
          local p = prefix ~= "" and (prefix .. "/" .. i) or tostring(i)
          local nl = layer_map[p]
          if parent_new then
            nl.parent = parent_new
          end
          nl.stackIndex = i
          if slayer.isGroup then
            arrange(slayer.layers, nl, p)
          end
        end
      end
      arrange(src.layers, nil, "")

      -- Background conversion first, then properties.
      for _, entry in ipairs(src_entries) do
        if entry.layer.isBackground then
          local nl = layer_map[entry.path]
          app.activeLayer = nl
          app.command.BackgroundFromLayer()
          if not nl.isBackground then
            error("could not convert layer to background")
          end
        end
      end
      for _, entry in ipairs(src_entries) do
        apply_layer_props(entry.layer, layer_map[entry.path])
      end

      -- Frame durations, grid, metadata.
      for i = 1, #src.frames do
        dst.frames[i].duration = src.frames[i].duration
      end
      local g = src.gridBounds
      if g then
        dst.gridBounds = Rectangle(g.x, g.y, g.width, g.height)
      end
      dst.data = src.data
      if src.color ~= nil then
        pcall(function() dst.color = clone_color(src.color) end)
      end
      pcall(function() dst.transparentColor = src.transparentColor end)

      -- Palette.
      if #src.palettes > 0 then
        local src_pal = src.palettes[1]
        local pal = Palette(#src_pal)
        for i = 0, #src_pal - 1 do
          local c = src_pal:getColor(i)
          pal:setColor(i, clone_color(c))
        end
        dst:setPalette(pal)
      end

      -- Cels.
      for _, entry in ipairs(src_entries) do
        local slayer = entry.layer
        if not slayer.isGroup then
          local nl = layer_map[entry.path]
          for _, scel in ipairs(slayer.cels) do
            local fi = scel.frameNumber
            local img = scel.image:clone()
            local cel
            if slayer.isTilemap then
              cel = dst:newCel(nl, dst.frames[fi], img, Point(0, 0))
            else
              cel = dst:newCel(nl, dst.frames[fi], img,
                               Point(scel.position.x, scel.position.y))
            end
            if not cel then error("could not create cel") end
            cel.opacity = scel.opacity
            cel.zIndex = scel.zIndex
            if scel.color ~= nil then
              pcall(function() cel.color = clone_color(scel.color) end)
            end
            cel.data = scel.data
          end
        end
      end

      -- Tags.
      while #dst.tags > 0 do
        dst:deleteTag(dst.tags[#dst.tags])
      end
      for _, stag in ipairs(src.tags) do
        local ntag = dst:newTag(stag.fromFrame.frameNumber, stag.toFrame.frameNumber)
        ntag.name = stag.name
        ntag.aniDir = stag.aniDir
        ntag.repeats = stag.repeats
        if stag.color ~= nil then
          pcall(function() ntag.color = clone_color(stag.color) end)
        end
        ntag.data = stag.data
      end

      -- Slices.
      while #dst.slices > 0 do
        dst:deleteSlice(dst.slices[#dst.slices])
      end
      for _, sslice in ipairs(src.slices) do
        local b = sslice.bounds
        local nslice = dst:newSlice(Rectangle(b.x, b.y, b.width, b.height))
        nslice.name = sslice.name
        if sslice.center then
          local c = sslice.center
          nslice.center = Rectangle(c.x, c.y, c.width, c.height)
        end
        if sslice.pivot then
          local p = sslice.pivot
          nslice.pivot = Point(p.x, p.y)
        end
        if sslice.color ~= nil then
          pcall(function() nslice.color = clone_color(sslice.color) end)
        end
        nslice.data = sslice.data
      end
    end)
  end)

  if ok and dst.isValid and was_active then
    pcall(function()
      if prev_frame and #dst.frames > 0 then
        local f = math.max(1, math.min(prev_frame, #dst.frames))
        app.frame = f
      end
      if prev_layer_path then
        local ly = layer_by_index_path(dst.layers, prev_layer_path)
        if ly then app.activeLayer = ly end
      end
    end)
  end

  if prev_active and prev_active.isValid and prev_active ~= dst then
    app.activeSprite = prev_active
  elseif dst.isValid then
    app.activeSprite = dst
  end

  if ok then return true end
  return nil, err
end


-- ===========================================================================
-- Extension lifecycle and file watcher
-- ===========================================================================

local poll_timer = nil
local watched = {} -- sprite.id -> { filename=..., file_sig=... }
local enabled = true
local access_blocked = false
local interval = 0.35

local function is_watched_file(filename)
  if type(filename) ~= "string" then return false end
  local lower = string.lower(filename)
  return lower:sub(-9) == ".aseprite" or lower:sub(-4) == ".ase"
end

local function read_file(filename)
  local f, err = io.open(filename, "rb")
  if not f then return nil, err end
  local data, rerr = f:read("a")
  f:close()
  if not data then return nil, rerr end
  return data
end

-- Hash the raw file only when it looks fully written. Aseprite files start
-- with a 4-byte total size and the 0xA5E0 magic; a half-written save has a
-- size that doesn't match and is skipped until the next poll.
local function complete_file_sig(data)
  if not data or #data < 16 then return nil end
  local ok, size, magic = pcall(function()
    return string.unpack("<I4", data, 1), string.unpack("<I2", data, 5)
  end)
  if not ok or size ~= #data or magic ~= 0xA5E0 then return nil end
  return hash_bytes(2166136261, data)
end

local function process_sprite(dst, force)
  if not dst or not dst.isValid then return end
  if not dst.hasAssociatedFile then return end
  local filename = dst.filename
  if not is_watched_file(filename) then return end

  local state = watched[dst.id]
  if not state or state.filename ~= filename then
    state = { filename = filename, file_sig = nil }
    watched[dst.id] = state
  end

  local ok, data, read_err = pcall(read_file, filename)
  if not ok then
    access_blocked = true
    print("hot-reload: file read access denied: " .. tostring(data))
    pcall(function()
      app.tip("Hot Reload: file read access was denied. Re-enable via File > Scripts.", 3)
    end)
    return
  end
  if not data then return end -- missing or unreadable right now
  access_blocked = false

  local file_sig = complete_file_sig(data)
  if not file_sig then return end -- partial write; wait for the next poll

  if state.file_sig == nil then
    state.file_sig = file_sig -- first sight: remember, don't reload
    return
  end
  if file_sig == state.file_sig and not force then
    return
  end

  -- Load a fresh copy of the file from disk. Aseprite's Sprite{fromFile}
  -- deadlocks when called from a GUI Timer, so use the OpenFile command and
  -- close the temporary document right after copying its content.
  local prev_active = app.activeSprite
  local saved_view = nil
  if prev_active == dst then
    local frame = app.frame and app.frame.frameNumber or nil
    local ly = app.activeLayer
    local path = ly and layer_index_path(dst.layers, ly) or nil
    saved_view = { frame = frame, layer_path = path }
  end
  local open_ok, open_res = pcall(function()
    return app.command.OpenFile{ filename = filename, ui = false }
  end)
  if not open_ok or not open_res then
    return
  end
  local src = app.activeSprite
  if not src or not src.isValid or src == dst then
    if src and src.isValid and src ~= dst then src:close() end
    return
  end

  local work_ok, work_err = pcall(function()
    local src_sig = sprite_signature(src)
    local dst_sig = sprite_signature(dst)
    if dst_sig == src_sig then
      -- The open sprite already matches disk (e.g. the user just saved it).
      state.file_sig = file_sig
      state.error_sig = nil
      return
    end

    local synced, sync_err = sync_sprite(dst, src, prev_active, saved_view)
    if synced then
      state.file_sig = file_sig
      state.error_sig = nil
      if dst == prev_active or prev_active == src then
        pcall(function()
          app.tip(string.format("Hot reloaded %s", app.fs.fileName(filename)), 1.5)
        end)
      end
    else
      if state.error_sig ~= file_sig then
        state.error_sig = file_sig
        print("hot-reload: failed for " .. filename .. ": " .. tostring(sync_err))
      end
    end
  end)

  if src.isValid then
    src:close()
  end
  if prev_active and prev_active.isValid then
    app.activeSprite = prev_active
  end

  if not work_ok then
    print("hot-reload: error for " .. filename .. ": " .. tostring(work_err))
  end
end

local function poll(force)
  if not enabled and not force then return end
  if access_blocked and not force then return end

  local snapshot = {}
  for _, spr in ipairs(app.sprites) do
    snapshot[#snapshot + 1] = spr
  end

  local alive = {}
  for _, dst in ipairs(snapshot) do
    if dst.isValid then
      alive[dst.id] = true
      local ok, err = pcall(process_sprite, dst, force)
      if not ok then
        print("hot-reload: poll error: " .. tostring(err))
      end
    end
  end

  for id in pairs(watched) do
    if not alive[id] then
      watched[id] = nil
    end
  end
end

function init(plugin)
  if plugin.preferences.enabled == nil then
    plugin.preferences.enabled = true
  end
  if plugin.preferences.interval == nil then
    plugin.preferences.interval = interval
  end
  enabled = plugin.preferences.enabled and true or false
  local iv = tonumber(plugin.preferences.interval) or 0.35
  if iv < 0.1 then iv = 0.1 end

  plugin:newCommand{
    id = "HotReloadToggle",
    title = "Hot Reload: Enable/Disable",
    group = "file_scripts",
    onclick = function()
      enabled = not enabled
      plugin.preferences.enabled = enabled
      if enabled then
        access_blocked = false
      end
      pcall(function()
        app.tip("Hot reload " .. (enabled and "enabled" or "disabled"), 1.5)
      end)
    end,
    onchecked = function()
      return enabled
    end,
  }

  plugin:newCommand{
    id = "HotReloadSyncNow",
    title = "Hot Reload: Sync Open Sprites Now",
    group = "file_scripts",
    onclick = function()
      access_blocked = false
      poll(true)
    end,
  }

  poll_timer = Timer{
    interval = iv,
    ontick = function()
      poll(false)
    end,
  }
  poll_timer:start()
end

function exit(plugin)
  if poll_timer then
    poll_timer:stop()
    poll_timer = nil
  end
  watched = {}
end
