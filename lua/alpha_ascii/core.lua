local U = require("alpha_ascii.util")

math.randomseed((vim.uv or vim.loop).hrtime())

local DEFAULT_OPTIONS = {
    header = "random",
    exclude = {},
    user_path = nil,
    use_default = true,
}

local function get_default_headers_dir()
    local source = debug.getinfo(1, "S").source:sub(2)
    local lua_root = source:match("^(.*[/\\])alpha_ascii[/\\]core%.lua$")
    return (lua_root or "") .. "headers"
end

local function collect_headers(folder, exclude, out)
    for _, name in ipairs(U.get_ascii_files(folder)) do
        if not exclude[name] then
            out[#out + 1] = { name = name, path = folder }
        end
    end
end

local M = {
    defaults = DEFAULT_OPTIONS,
    options = vim.deepcopy(DEFAULT_OPTIONS),
    _ascii_list = {},
    _index = 1,
    _current_item = nil,
    _current_highlights = nil,
}

local function load_item(idx)
    local item = M._ascii_list[idx]
    if not item then
        return nil
    end

    local header, highlights = U.load_ascii(item.name, item.path)
    if header then
        M._index = idx
        M._current_item = item
        M._current_highlights = highlights
        return header
    end

    return nil
end

function M.apply_dashboard_header(header)
    local ok, dashboard = pcall(require, "alpha.themes.dashboard")
    if ok and dashboard and dashboard.config and dashboard.config.layout then
        dashboard.config.layout[2] = header
        return true
    end
    return false
end

function M.init_list()
    M._current_item = nil
    M._current_highlights = nil

    local exclude = {}
    for _, name in ipairs(M.options.exclude or {}) do
        exclude[name] = true
    end

    local list = {}
    if M.options.use_default then
        collect_headers(get_default_headers_dir(), exclude, list)
    end

    if M.options.user_path then
        collect_headers(vim.fn.expand(M.options.user_path), exclude, list)
    end

    table.sort(list, function(a, b)
        return a.name < b.name
    end)

    M._ascii_list = list
end

function M.get_random_index(exclude_idx)
    local count = #M._ascii_list
    if count == 0 then
        return nil
    end

    if count == 1 or not exclude_idx or exclude_idx < 1 or exclude_idx > count then
        return math.random(count)
    end

    local idx = math.random(count - 1)
    return idx >= exclude_idx and (idx + 1) or idx
end

function M.get_index_by_name(name)
    for i, v in ipairs(M._ascii_list) do
        if v.name == name then
            return i
        end
    end
    return nil
end

function M.get_header()
    if #M._ascii_list == 0 then
        return nil
    end

    local idx
    if M.options.header == "random" or not M.options.header then
        idx = M.get_random_index()
    else
        idx = M.get_index_by_name(M.options.header)
    end

    if idx then
        return load_item(idx)
    end

    return nil
end

function M.set_header_by_index(idx)
    local item = M._ascii_list[idx]
    if not item then
        return
    end

    local header = load_item(idx)
    if header then
        M.apply_dashboard_header(header)
        pcall(vim.cmd, "AlphaRedraw")
    else
        print("[alpha_ascii] Failed to load header: " .. item.name)
    end
end

function M.reload_highlights(force)
    local highlights = M._current_highlights
    if not highlights or #highlights == 0 then
        return
    end

    if not force then
        local first = highlights[1]
        if not vim.tbl_isempty(vim.api.nvim_get_hl(first[1], { name = first[2] })) then
            return
        end
    end

    U.apply_highlights(highlights)
    pcall(vim.cmd, "AlphaRedraw")
end

function M.setup_autocmds()
    local group = vim.api.nvim_create_augroup("AlphaAsciiHighlights", { clear = true })

    vim.api.nvim_create_autocmd("ColorScheme", {
        group = group,
        callback = function()
            M.reload_highlights(true)
        end,
    })

    vim.api.nvim_create_autocmd("OptionSet", {
        group = group,
        pattern = "background",
        callback = function()
            M.reload_highlights(true)
            -- Defer a fast sentinel check so highlights survive colorschemes that run `hi clear` in their own OptionSet handler.
            vim.schedule(function()
                M.reload_highlights(false)
            end)
        end,
    })
end

return M
