local uv = vim.uv or vim.loop
local M = {}

--- Scan a directory for `.lua` header files (excluding `init.lua`).
---@param folder string
---@return string[]
function M.get_ascii_files(folder)
    local result = {}
    local clean_folder = folder:gsub("[/\\]+$", "")
    local handle = uv.fs_scandir(clean_folder)
    if not handle then
        return result
    end

    while true do
        local name, typ = uv.fs_scandir_next(handle)
        if not name then
            break
        end

        if name:sub(-4) == ".lua" then
            local base = name:sub(1, -5)
            if base ~= "init" then
                if typ == "file" then
                    result[#result + 1] = base
                elseif typ == "link" or not typ then
                    local stat = uv.fs_stat(clean_folder .. "/" .. name)
                    if stat and stat.type == "file" then
                        result[#result + 1] = base
                    end
                end
            end
        end
    end

    return result
end

--- Load a header Lua file and capture the highlight definitions it registers.
---@param name string
---@param path string
---@return table|nil header
---@return table|nil highlights
function M.load_ascii(name, path)
    local file = path:gsub("[/\\]+$", "") .. "/" .. name .. ".lua"
    local chunk, err = loadfile(file)
    if not chunk then
        print("[alpha_ascii] Failed to load file: " .. err)
        return nil, nil
    end

    local highlights = {}
    local orig_set_hl = vim.api.nvim_set_hl
    vim.api.nvim_set_hl = function(ns_id, hl_name, val)
        highlights[#highlights + 1] = { ns_id, hl_name, val }
        return orig_set_hl(ns_id, hl_name, val)
    end

    local ok, mod = pcall(chunk)
    vim.api.nvim_set_hl = orig_set_hl

    if not ok then
        print("[alpha_ascii] Failed to execute file: " .. tostring(mod))
        return nil, nil
    end

    if mod and mod.header then
        return mod.header, highlights
    end

    return nil, nil
end

--- Re-apply previously captured highlight definitions.
---@param highlights table
function M.apply_highlights(highlights)
    local set_hl = vim.api.nvim_set_hl
    for i = 1, #highlights do
        local hl = highlights[i]
        set_hl(hl[1], hl[2], hl[3])
    end
end

return M
