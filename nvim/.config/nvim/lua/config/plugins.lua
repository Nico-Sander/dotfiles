vim.pack.add({
  "https://github.com/folke/tokyonight.nvim",                                                     -- TokyoNight Colorscheme
  "https://github.com/nvim-treesitter/nvim-treesitter",                                           -- Parser installer (highlighting itself is built in)
  "https://github.com/nvim-mini/mini.nvim",                                                       -- Collection of modules (files, surround, pairs, diff, ...)
  "https://github.com/folke/snacks.nvim",                                                         -- Picker, indent guides, vim.ui.input, smooth scrolling
  "https://github.com/stevearc/conform.nvim",                                                     -- Formatting
  { src = "https://github.com/saghen/blink.cmp",            version = vim.version.range("1.*") }, -- Completions
  { src = "https://github.com/obsidian-nvim/obsidian.nvim", version = vim.version.range("3.*") }, -- Obsidian vault support
})

----------------------------------------------------------------------------------
-- Tokyonight colorscheme with custom colors to match wezterm
----------------------------------------------------------------------------------
require("tokyonight").setup({
  style = "night",
  on_colors = function(colors)
    colors.bg = "#15161a"
  end,
  -- hl: every highlight group tokyonight is about to apply (hl.Comment, ...)
  -- c:  the palette, including the on_colors changes above (c.blue, c.comment, ...)
  on_highlights = function(hl, c)
    hl.StatusLine.fg = c.yellow
    -- Inactive windows get a darker background (NormalNC: "not current"),
    -- nvim switches between Normal and NormalNC on focus change
    local inactive = "#111219"
    hl.NormalNC.bg = inactive
    hl.SignColumn.bg = c.none -- follow the window's bg instead of a fixed one
    -- Split lines (horizontal too, with laststatus=3). Without a bg they'd use
    -- Normal's, a bright strip next to the dimmed windows
    hl.WinSeparator = { fg = c.yellow, bg = inactive }
  end,
})

vim.cmd.colorscheme("tokyonight")

----------------------------------------------------------------------------------
-- Treesitter
----------------------------------------------------------------------------------
-- Parsers to install, by language name (not filetype: sh files use "bash").
-- All names: SUPPORTED_LANGUAGES.md in the nvim-treesitter repo, or
-- :lua =require("nvim-treesitter").get_available()
-- Bundled with nvim, no install needed: c, lua, vim, vimdoc, query, markdown
require("nvim-treesitter").install {
  "rust",
  "python",
  "bash",
  "toml",
  "json",
  "yaml",
  "sql",
}

----------------------------------------------------------------------------------
-- Mini Files (disabled for now, replaced by the snacks explorer sidebar below)
----------------------------------------------------------------------------------
-- require("mini.files").setup({
--   mappings = { -- Mappings only apply when plugin runs, so they stay defined here
--     go_in = "L",
--     go_in_plus = "<CR>",
--     go_out = "-",
--     go_out_plus = "H",
--   },
-- })

----------------------------------------------------------------------------------
-- Mini Surround
----------------------------------------------------------------------------------
require("mini.surround").setup()
-- Default mappings
-- | `sa` | Add surrounding |
-- | `sd` | Delete surrounding |
-- | `sr` | Replace surrounding |

----------------------------------------------------------------------------------
-- Mini Pairs
----------------------------------------------------------------------------------
require("mini.pairs").setup()

----------------------------------------------------------------------------------
-- Mini Diff (Git)
----------------------------------------------------------------------------------
require("mini.diff").setup({
  view = {
    style = "sign",
    signs = {
      add = "|",
      change = "|",
      delete = "-",
    },
  },
})

----------------------------------------------------------------------------------
-- Mini Trailspace
----------------------------------------------------------------------------------
require("mini.trailspace").setup({})

----------------------------------------------------------------------------------
-- Mini Clue
----------------------------------------------------------------------------------
local miniclue = require("mini.clue")
miniclue.setup({
  -- Keys that open the clue window. Each one gets a mapping of mini.clue's
  -- own, which then reads the following keys itself
  triggers = {
    -- Leader triggers
    { mode = { "n", "x" }, keys = "<leader>" },
    -- "[" and "]"
    { mode = "n",          keys = "[" },
    { mode = "n",          keys = "]" },
    -- "g"
    { mode = { "n", "x" }, keys = "g" },
    -- Marks
    { mode = { "n", "x" }, keys = "'" },
    { mode = { "n", "x" }, keys = "`" },
    -- Window commands
    { mode = "n",          keys = "<C-w>" },
  },
  -- The window lists mappings (with their desc) on its own. Built-in
  -- commands like <C-w>v or gg aren't mappings, so they need these lists
  clues = {
    miniclue.gen_clues.g(),
    miniclue.gen_clues.marks(),
    miniclue.gen_clues.windows(),
  },
  window = {
    delay = 500,
    config = { width = 50 }, -- columns (default 30, "auto" fits the longest description)
  },
})

----------------------------------------------------------------------------------
-- Snacks
----------------------------------------------------------------------------------
-- Only modules with enabled = true are active; the rest of snacks (dashboard,
-- ...) stays off. Snacks.rename has no config and is always available; the
-- explorer already uses it, so renames there update LSP imports.
require("snacks").setup({
  -- Picker docs: :h snacks-picker, keys inside a picker: press ? while it's open.
  picker = {
    enabled = true,

    -- Per-source defaults (:h snacks-picker-sources). Both finders run rg:
    --   hidden  = true  adds --hidden     (dotfiles and dot-directories)
    --   ignored = true  adds --no-ignore  (files listed in .gitignore)
    -- .git itself is always excluded. Both off (snacks' default), toggle them
    -- at runtime with the keys below.
    sources = {
      files = {
        hidden = false,
        ignored = false,
      },
      grep = {
        hidden = false,
        ignored = false,
      },
      -- File explorer sidebar (:h snacks-explorer). It's a picker, so it
      -- shares the toggle keys below. Toggled with "-" (keys.lua).
      -- Defaults kept: j/k move, <CR>/l open file or expand dir, a add
      -- (end with / for a dir), d delete (to trash), r rename, m move,
      -- c copy, y/p yank/paste, H/I hidden/ignored, ? all keys.
      explorer = {
        -- The explorer uses snacks' "sidebar" layout preset (width 40,
        -- min_width 40). This table is deep-merged over the preset, so only
        -- the sizes need overriding. min_width must go down too, or it wins
        -- over any width below 40.
        layout = {
          layout = {
            width = 30,
            min_width = 20,
          },
        },
        win = {
          list = {
            keys = {
              -- Collapse the folder under the cursor, or the one containing
              -- the file. nowait: fire immediately instead of waiting
              -- timeoutlen for a possible <leader> mapping (Space is leader,
              -- so leader maps don't work while the explorer is focused).
              ["<space>"] = { "explorer_close", nowait = true },
              ["<leader>/"] = false, -- default grep-in-dir key, would clash with <space>
            },
          },
        },
      },
    },

    -- A picker consists of several windows, each with its own buffer-local keys
    -- (they exist only while the picker is open, so they live here and not in
    -- keys.lua):
    --
    --   input    the search field at the top. Opens in insert mode, because
    --            you start typing right away; Esc switches it to normal mode.
    --            Keys need mode = { "i", "n" } to work while typing.
    --   list     the results. You only get here explicitly: with the mouse or
    --            the cycle_win action (default Alt+w, which tmux takes). It's
    --            always in normal mode, so a plain action name is enough.
    --            Moving through results from the input (Ctrl+j/k) doesn't
    --            need the list window to have focus.
    --   preview  the file preview on the right (not configured here).
    --
    -- The same keys are set in both windows so they work wherever the cursor
    -- is. Alt instead of Shift: in the input window Shift+h would just type
    -- "H". Alt+h (snacks' default for hidden) is taken by tmux, hence Alt+.
    win = {
      input = {
        keys = {
          ["<a-.>"] = { "toggle_hidden", mode = { "i", "n" } },
          ["<a-i>"] = { "toggle_ignored", mode = { "i", "n" } },
        },
      },
      list = {
        keys = {
          ["<a-.>"] = "toggle_hidden",
          ["<a-i>"] = "toggle_ignored",
        },
      },
    },
  },

  -- General explorer settings (the picker part is under picker.sources):
  -- replaces netrw, so `nvim .` / `:e dir` open the sidebar.
  explorer = { enabled = true },

  indent = {
    enabled = true,
    indent = {
      char = "|",
      only_scope = false,
      only_current = true,
    },
  },

  input = { -- floating window for vim.ui.input() prompts (LSP rename, ...), not the cmdline
    enabled = true,
  },

  scroll = { -- smooth scrolling
    enabled = true,
  },

  notifier = {
    enabled = true,
    timeout = 6000,
  },
})

----------------------------------------------------------------------------------
-- Conform Formatting
----------------------------------------------------------------------------------
require("conform").setup({
  formatters_by_ft = {
    -- Available formatters: :h conform-formatters. A list runs in order.
    python = { "ruff_organize_imports", "ruff_format" },
    rust = { "rustfmt" },
    bash = { "shfmt" },
    sh = { "shfmt" },
  },

  -- Format on :w, options as for conform.format() (:h conform.format)
  format_on_save = {
    lsp_format = "fallback", -- no formatter listed above -> ask the LSP (Lua)
    timeout_ms = 500,
  },
})

----------------------------------------------------------------------------------
-- Blink Completions
----------------------------------------------------------------------------------
require("blink.cmp").setup({
  -- Completion config for Buffer
  keymap = { preset = "default" },
  completion = {
    documentation = { auto_show = true },
    ghost_text = { enabled = true },
    list = { selection = { preselect = false, auto_insert = false } },
  },
  signature = { enabled = true },


  -- Completion config for Cmdline
  cmdline = {
    enabled = true,
    completion = {
      list = { selection = { preselect = false, auto_insert = false } },
      menu = { auto_show = true },
      ghost_text = { enabled = true },
    },
  },
})

----------------------------------------------------------------------------------
-- Obsidian (FLEX-E vault)
----------------------------------------------------------------------------------
-- Only active for buffers inside a workspace path. Docs: :Obsidian help
-- setup() throws if no workspace exists, which would abort the rest of the
-- config (init.lua stops at the failing require, so config.lsp never runs).
-- So keep only vaults present on this machine, and skip setup if there are none.
local obsidian_workspaces = vim.tbl_filter(function(ws)
  return vim.fn.isdirectory(vim.fn.expand(ws.path)) == 1
end, {
  { name = "flex-e", path = "~/workspace/vaults/flex-e" },
})

if #obsidian_workspaces > 0 then
  require("obsidian").setup({
    legacy_commands = false, -- only ":Obsidian <sub>", no ":ObsidianToday" etc.
    workspaces = obsidian_workspaces,

    -- :Obsidian new puts notes in inbox/ (vault rule: unsure where it goes -> inbox)
    notes_subdir = "inbox",
    new_notes_location = "notes_subdir",
    -- File name from the title: "Load Duration Curve" -> load-duration-curve.md
    note_id_func = require("obsidian.builtin").title_id,

    -- The vault has its own frontmatter schema; never rewrite it on save
    frontmatter = { enabled = false },

    -- obsidian.nvim's type (obsidian.config.TemplateOpts) marks time_format
    -- and substitutions as required, though its defaults fill both in.
    ---@diagnostic disable-next-line: missing-fields
    templates = {
      folder = "00-meta/templates", -- {{date}} and {{title}} are filled in
      date_format = "YYYY-MM-DD",
    },
    daily_notes = {
      folder = "07-journal",
      date_format = "YYYY-MM-DD",
      template = "daily.md",
      default_tags = {},
    },
    attachments = { folder = "attachments" },

    picker = { name = "snacks.picker" },
    completion = { min_chars = 1 }, -- suggest notes after [[ plus one letter
  })
end
