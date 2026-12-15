require("mini.basics").setup()
require("mini.icons").setup()
require("mini.pairs").setup()
require("mini.comment").setup()
require("mini.surround").setup()
require("mini.cursorword").setup()

require("mini.files").setup({
    windows = {
        max_number = 3,
        preview = true,
    },
})

require("mini.git").setup()
require("mini.diff").setup({
    view = {
        style = "sign",
        signs = { add = "+", change = "~", delete = "-" },
    },
})

local indentscope = require("mini.indentscope")
indentscope.setup({
    draw = {
        delay = 50,
        animation = indentscope.gen_animation.linear({
            duration = 50,
            unit = "total",
        }),
    },
    symbol = "│",
})

local statusline = require("mini.statusline")
statusline.setup({
    use_icons = true,
    content = {
        active = function()
            local mode, mode_hl = statusline.section_mode({ trunc_width = 120 })
            local git = statusline.section_git({ trunc_width = 40 })
            local diff = statusline.section_diff({ trunc_width = 75 })
            local diagnostics = statusline.section_diagnostics({ trunc_width = 75 })
            local filename = statusline.section_filename({ trunc_width = 140 })
            local fileinfo = statusline.section_fileinfo({ trunc_width = 120 })
            local search = statusline.section_searchcount({ trunc_width = 75 })

            return statusline.combine_groups({
                { hl = mode_hl, strings = { mode } },
                { hl = "MiniStatuslineDevinfo", strings = { git, diff, diagnostics } },
                "%<",
                { hl = "MiniStatuslineFilename", strings = { filename } },
                "%=",
                { hl = "MiniStatuslineFileinfo", strings = { fileinfo } },
                { hl = mode_hl, strings = { search, "%l:%c" } },
            })
        end,
    },
})

local treesitter_spec = require("mini.ai").gen_spec.treesitter
require("nvim-treesitter-textobjects").setup()
require("mini.ai").setup({
    custom_textobjects = {
        f = treesitter_spec({ a = "@function.outer", i = "@function.inner" }, {}),
        c = treesitter_spec({ a = "@class.outer", i = "@class.inner" }, {}),
    },
})

local function update_minifiles_windows()
    local state = MiniFiles.get_explorer_state()
    if not state then
        return
    end

    local windows = state.windows
    local n = #windows

    if n == 0 then
        return
    end

    local height = 15
    local row = vim.o.lines - height - 2

    -- Window width excludes its border. Reserve two columns for every
    -- bordered window so the complete layout still fits inside the editor.
    local border_width = 2
    local content_width = vim.o.columns - border_width * n
    local base_width = math.floor(content_width / n)
    local remainder = content_width % n

    local col = 0

    for i, win in ipairs(windows) do
        local width = base_width

        -- Distribute the remaining columns among the first windows.
        if i <= remainder then
            width = width + 1
        end

        local config = vim.api.nvim_win_get_config(win.win_id)

        config.width = width
        config.height = height
        config.row = row
        config.col = col

        vim.api.nvim_win_set_config(win.win_id, config)

        -- mini.files initially sizes unfocused windows using `width_nofocus`.
        -- That narrow width can horizontally scroll their content. Resizing
        -- the window does not reset this view state, so restore the left edge.
        vim.api.nvim_win_call(win.win_id, function()
            local view = vim.fn.winsaveview()
            view.leftcol = 0
            vim.fn.winrestview(view)
        end)

        col = col + width + border_width
    end
end

vim.api.nvim_create_autocmd("User", {
    pattern = "MiniFilesWindowUpdate",
    callback = update_minifiles_windows,
})

vim.keymap.set("n", "<leader>e", MiniFiles.open, { desc = "Navigate Files" })
vim.keymap.set("n", "<leader>E", function()
    local path = vim.api.nvim_buf_get_name(0)

    if path == "" or vim.fn.filereadable(path) == 0 then
        vim.notify("Current buffer is not a file", vim.log.levels.INFO)
        return
    end

    MiniFiles.open(path)
end, { desc = "Navigate Current File" })

require("flash").setup()

vim.keymap.set({ "n", "x", "o" }, "gl", function()
    require("flash").jump()
end, { desc = "Flash Jump" })
vim.keymap.set({ "n", "x", "o" }, "gL", function()
    require("flash").treesitter()
end, { desc = "Flash Treesitter" })

require("snacks").setup({
    notifier = {
        enabled = true,
        style = "minimal",
        top_down = false,
        margin = { top = 0, right = 1, bottom = 2 },
    },
    terminal = {
        win = {
            position = "float",
            width = 0.9,
            height = 0.9,
            border = "rounded",
        },
    },
    lazygit = {
        win = {
            position = "float",
            width = 0.9,
            height = 0.9,
            border = "rounded",
        },
    },
})

---@type table<number, {token: lsp.ProgressToken, msg: string, done: boolean}[]>
local lsp_progress = vim.defaulttable()
vim.api.nvim_create_autocmd("LspProgress", {
    ---@param ev {data: {client_id: integer, params: lsp.ProgressParams}}
    callback = function(ev)
        local client = vim.lsp.get_client_by_id(ev.data.client_id)
        local value = ev.data.params.value
        if not client or type(value) ~= "table" then
            return
        end
        local p = lsp_progress[client.id]

        for i = 1, #p + 1 do
            if i == #p + 1 or p[i].token == ev.data.params.token then
                p[i] = {
                    token = ev.data.params.token,
                    msg = ("[%3d%%] %s%s"):format(
                        value.kind == "end" and 100 or value.percentage or 100,
                        value.title or "",
                        value.message and (" **%s**"):format(value.message) or ""
                    ),
                    done = value.kind == "end",
                }
                break
            end
        end

        local msg = {} ---@type string[]
        lsp_progress[client.id] = vim.tbl_filter(function(v)
            return table.insert(msg, v.msg) or not v.done
        end, p)

        local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
        vim.notify(table.concat(msg, "\n"), "info", {
            id = "lsp_progress",
            title = client.name,
            opts = function(notif)
                notif.icon = #lsp_progress[client.id] == 0 and " " or spinner[math.floor(vim.uv.hrtime() / (1e6 * 80)) % #spinner + 1]
            end,
        })
    end,
})

vim.api.nvim_create_user_command("LazyGit", function()
    Snacks.lazygit()
end, { desc = "Open LazyGit" })

vim.api.nvim_create_user_command("Leaf", function(args)
    local command = { "leaf" }
    local cwd

    if args.bang then
        local path = vim.api.nvim_buf_get_name(0)

        if path == "" or vim.fn.filereadable(path) == 0 then
            vim.notify("Current buffer is not a saved file", vim.log.levels.ERROR)
            return
        end

        table.insert(command, path)
        cwd = vim.fs.dirname(path)
    end

    Snacks.terminal.open(command, { cwd = cwd })
end, {
    bang = true,
    desc = "Open Leaf; ! opens the current saved file",
})

require("which-key").setup({ preset = "helix" })
