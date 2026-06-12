local Dispatcher = require("dispatcher")
local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local LuaSettings = require("luasettings")
local CheckButton = require("ui/widget/checkbutton")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local Device = require("device")
local FileManager = require("apps/filemanager/filemanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local ffiUtil = require("ffi/util")
local http = require("socket.http")
local ltn12 = require("ltn12")
local logger = require("logger")
local socket = require("socket")
local socketutil = require("socketutil")
local util = require("util")
local lfs = require("libs/libkoreader-lfs")
local _ = require("gettext")
local T = ffiUtil.template

local HTTP_MONTH = {
    Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6,
    Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12,
}

-- Parse an HTTP-date (RFC 2822) into a Unix timestamp.
local function parseHttpDate(str)
    if not str then return nil end
    local day, mon, year, h, m, s = str:match("(%d+) (%a+) (%d+) (%d+):(%d+):(%d+)")
    if not day or not HTTP_MONTH[mon] then return nil end
    local ts = os.time({
        year = tonumber(year), month = HTTP_MONTH[mon], day = tonumber(day),
        hour = tonumber(h), min = tonumber(m), sec = tonumber(s),
    })
    if not ts then return nil end
    -- os.time() treats the fields as local time, but HTTP dates are GMT;
    -- shift by the local UTC offset (copying isdst keeps DST periods correct)
    local utc = os.date("!*t", ts)
    utc.isdst = os.date("*t", ts).isdst
    return ts + os.difftime(ts, os.time(utc))
end

local WebDavFetcher = WidgetContainer:extend{
    name = "webdavfetcher",
    is_doc_only = false,
}

function WebDavFetcher:onDispatcherRegisterActions()
    Dispatcher:registerAction("webdavfetcher_sync", {
        category = "none",
        event = "WebDavFetch",
        title = _("WebDAV fetcher"),
        general = true,
    })
end

function WebDavFetcher:init()
    self.settings = LuaSettings:open(
        ("%s/%s"):format(DataStorage:getSettingsDir(), "webdavfetcher_settings.lua")
    )
    if not self.ui or not self.ui.menu then return end
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
end

function WebDavFetcher:onWebDavFetch()
    NetworkMgr:runWhenOnline(function()
        self:fetchFiles()
    end)
    return true
end

function WebDavFetcher:addToMainMenu(menu_items)
    menu_items.webdavfetcher = {
        text = _("WebDAV fetcher"),
        sorting_hint = "tools",
        keep_menu_open = true,
        callback = function()
            self:onWebDavFetch()
        end,
        hold_callback = function()
            self:showSettings()
        end,
    }
end

-- WebDAV: PROPFIND a single folder (Depth: 1).
-- Returns a list of files ({name=, href=, rel_path=}) and a list of subfolder paths, or nil on error.
function WebDavFetcher:propfindFolder(address, user, pass, folder_path, rel_prefix)
    local path = folder_path or ""
    path = path:match("^/*(.-)/*$") or ""
    address = address:match("^(.-)/*$") or address

    local webdav_url = address .. "/" .. path:gsub("[^%w%-%.%_%~%!%*%'%(%)/]", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
    if webdav_url:sub(-1) ~= "/" then
        webdav_url = webdav_url .. "/"
    end

    local sink = {}
    local data = [[<?xml version="1.0"?><a:propfind xmlns:a="DAV:"><a:prop><a:resourcetype/><a:getlastmodified/></a:prop></a:propfind>]]
    socketutil:set_timeout()
    local code, headers, status = socket.skip(1, http.request{
        url      = webdav_url,
        method   = "PROPFIND",
        headers  = {
            ["Content-Type"]   = "application/xml",
            ["Depth"]          = "1",
            ["Content-Length"] = #data,
        },
        user     = user,
        password = pass,
        source   = ltn12.source.string(data),
        sink     = ltn12.sink.table(sink),
    })
    socketutil:reset_timeout()

    if headers == nil then
        logger.warn("WebDavFetcher: PROPFIND no response:", status or code)
        return nil, nil, T(_("Network error: %1"), status or code or "unknown")
    elseif not code or code < 200 or code > 299 then
        logger.warn("WebDavFetcher: PROPFIND failed:", status or code)
        return nil, nil, T(_("Server error: %1"), status or code)
    end

    local res_data = table.concat(sink)
    local files = {}
    local subdirs = {}

    for item in res_data:gmatch("<[^:]*:response[^>]*>(.-)</[^:]*:response>") do
        local item_fullpath = item:match("<[^:]*:href[^>]*>(.*)</[^:]*:href>")
        if item_fullpath then
            -- The href is XML-escaped on top of its percent-encoding (e.g. "&" arrives
            -- as "&amp;"); undo the XML layer here, keep the percent-encoding for URLs
            item_fullpath = util.htmlEntitiesToUtf8(item_fullpath)
            local item_name = ffiUtil.basename(util.urlDecode(item_fullpath))
            local is_current_dir = item_fullpath:match("^/*(.-)/*$") == path
            local is_collection = item:find("<[^:]*:collection[^<]*/>")
            local is_not_collection = item:find("<[^:]*:resourcetype%s*/>") or
                                      item:find("<[^:]*:resourcetype></[^:]*:resourcetype>")

            if item_name:sub(1, 1) == "." and item_name ~= ".adds" then
                -- skip hidden files and directories (except .adds)
            elseif is_collection and not is_current_dir then
                table.insert(subdirs, {
                    path = path .. "/" .. item_name,
                    rel_prefix = rel_prefix .. item_name .. "/",
                })
            elseif is_not_collection then
                local lastmod_str = item:match("<[^:]*:getlastmodified[^>]*>(.-)</[^:]*:getlastmodified>")
                table.insert(files, {
                    name = item_name,
                    href = item_fullpath,
                    rel_path = rel_prefix .. item_name,
                    mtime = parseHttpDate(lastmod_str),
                })
            end
        end
    end

    return files, subdirs
end

-- Recursively list all files under a remote folder.
-- Returns a flat list of {name=, href=, rel_path=}, or nil on error.
function WebDavFetcher:listRemoteFiles(address, user, pass, folder_path)
    local files, subdirs, err = self:propfindFolder(address, user, pass, folder_path, "")
    if not files then
        return nil, err
    end

    for _, subdir in ipairs(subdirs) do
        local sub_files, sub_subdirs, sub_err = self:propfindFolder(address, user, pass, subdir.path, subdir.rel_prefix)
        if sub_files then
            for _, file in ipairs(sub_files) do
                table.insert(files, file)
            end
            for _, s in ipairs(sub_subdirs) do
                table.insert(subdirs, s)
            end
        else
            logger.warn("WebDavFetcher: failed to list subfolder:", subdir.path, sub_err)
        end
    end

    return files
end

-- WebDAV: Download a single file. Returns HTTP status code and Last-Modified timestamp (or nil).
function WebDavFetcher:downloadFile(url, user, pass, local_path)
    socketutil:set_timeout(socketutil.FILE_BLOCK_TIMEOUT, socketutil.FILE_TOTAL_TIMEOUT)
    local code, headers, status = socket.skip(1, http.request{
        url      = url,
        method   = "GET",
        sink     = ltn12.sink.file(io.open(local_path, "w")),
        user     = user,
        password = pass,
    })
    socketutil:reset_timeout()
    if code ~= 200 then
        logger.warn("WebDavFetcher: download failed:", status or code)
        return code
    end
    local mtime = headers and parseHttpDate(headers["last-modified"])
    return code, mtime
end

-- WebDAV: Delete a remote file. Returns HTTP status code.
function WebDavFetcher:deleteRemoteFile(url, user, pass)
    socketutil:set_timeout()
    local code, headers, status = socket.skip(1, http.request{
        url      = url,
        method   = "DELETE",
        user     = user,
        password = pass,
    })
    socketutil:reset_timeout()
    if code ~= 200 and code ~= 204 then
        logger.warn("WebDavFetcher: delete failed:", status or code)
    end
    return code
end

-- Build a full URL for a file given its href from PROPFIND.
function WebDavFetcher:buildFileUrl(address, href)
    local scheme, host = address:match("^(https?://)([^/]+)")
    if scheme and host then
        return scheme .. host .. href
    end
    return address:match("^(.-)/*$") .. "/" .. href:match("^/*(.*)")
end

function WebDavFetcher:fetchFiles()
    local address = self.settings:readSetting("address")
    local user = self.settings:readSetting("username")
    local pass = self.settings:readSetting("password")
    local remote_path = self.settings:readSetting("remote_path")
    local local_dir = self.settings:readSetting("local_dir")
    local delete_remote = self.settings:isTrue("delete_remote")

    if not address or address == "" then
        UIManager:show(InfoMessage:new{
            text = _("Please configure the WebDAV server in WebDAV fetcher settings first."),
        })
        return
    end

    if not local_dir or local_dir == "" then
        local_dir = Device.home_dir
    else
        local_dir = Device.home_dir .. "/" .. local_dir
    end

    local Trapper = require("ui/trapper")
    Trapper:wrap(function()
        Trapper:setPausedText(_("Fetch interrupted"), _("Abort"), _("Continue"))

        local go_on = Trapper:info(_("Listing remote files..."))
        if not go_on then return end

        local files, err = self:listRemoteFiles(address, user, pass, remote_path)
        if not files then
            Trapper:reset()
            UIManager:show(InfoMessage:new{
                text = T(_("Failed to list remote folder.\n%1"), err or ""),
            })
            return
        end

        if #files == 0 then
            Trapper:reset()
            UIManager:show(InfoMessage:new{
                text = _("No files found on the server."),
            })
            return
        end

        local fetched = 0
        local failed = 0
        local deleted = 0
        local failed_files = {}

        for i, file in ipairs(files) do
            go_on = Trapper:info(T(_("Downloading %1 of %2:\n%3"), i, #files, file.rel_path))
            if not go_on then break end

            local local_path = local_dir .. "/" .. file.rel_path
            local parent = local_path:match("(.+)/")
            if parent then
                util.makePath(parent)
            end
            local file_url = self:buildFileUrl(address, file.href)

            -- Download to temp file, then rename, so a failed download
            -- never leaves a truncated file behind
            local tmp_path = local_path .. ".webdavfetcher.tmp"
            local code, header_mtime = self:downloadFile(file_url, user, pass, tmp_path)
            if code == 200 then
                local ok, err = os.rename(tmp_path, local_path)
                if ok then
                    local mtime = file.mtime or header_mtime
                    if mtime then
                        lfs.touch(local_path, mtime, mtime)
                    end
                    fetched = fetched + 1
                    if delete_remote then
                        local del_code = self:deleteRemoteFile(file_url, user, pass)
                        if del_code == 200 or del_code == 204 then
                            deleted = deleted + 1
                        else
                            logger.warn("WebDavFetcher: failed to delete remote file:", file.name, del_code)
                        end
                    end
                else
                    logger.warn("WebDavFetcher: failed to rename temp file:", err)
                    os.remove(tmp_path)
                    failed = failed + 1
                    table.insert(failed_files, file.rel_path .. ": rename failed")
                end
            else
                failed = failed + 1
                table.insert(failed_files, file.rel_path .. ": HTTP " .. tostring(code))
                os.remove(tmp_path)
            end
        end

        Trapper:reset()
        if fetched > 0 and FileManager.instance then
            FileManager.instance:onRefresh()
        end
        NetworkMgr:afterWifiAction()
        local summary = T(_("Fetch complete.\n\nDownloaded: %1\nFailed: %2"), fetched, failed)
        if delete_remote then
            summary = T(_("Fetch complete.\n\nDownloaded: %1\nDeleted from server: %2\nFailed: %3"),
                        fetched, deleted, failed)
        end
        if #failed_files > 0 then
            summary = summary .. "\n\n" .. table.concat(failed_files, "\n")
        end
        UIManager:show(InfoMessage:new{ text = summary })
    end)
end

function WebDavFetcher:showSettings()
    local address = self.settings:readSetting("address") or ""
    local user = self.settings:readSetting("username") or ""
    local pass = self.settings:readSetting("password") or ""
    local remote_path = self.settings:readSetting("remote_path") or ""
    local local_dir = self.settings:readSetting("local_dir") or ""

    local delete_checkbox
    self.settings_dialog = MultiInputDialog:new{
        title = _("WebDAV fetcher settings"),
        fields = {
            {
                text = address,
                hint = _("WebDAV address (e.g. https://uXXXXXX.your-storagebox.de)"),
            },
            {
                text = user,
                hint = _("Username"),
            },
            {
                text = pass,
                text_type = "password",
                hint = _("Password"),
            },
            {
                text = remote_path,
                hint = _("Remote folder (e.g. /books/inbox)"),
            },
            {
                text = local_dir,
                hint = _("Local folder, relative to home (e.g. Books)"),
            },
        },
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        self.settings_dialog:onClose()
                        UIManager:close(self.settings_dialog)
                    end,
                },
                {
                    text = _("Save"),
                    callback = function()
                        local fields = self.settings_dialog:getFields()
                        self.settings:saveSetting("address", fields[1])
                        self.settings:saveSetting("username", fields[2])
                        self.settings:saveSetting("password", fields[3])
                        self.settings:saveSetting("remote_path", fields[4])
                        self.settings:saveSetting("local_dir", fields[5])
                        self.settings:saveSetting("delete_remote", delete_checkbox.checked)
                        self.settings:flush()
                        self.settings_dialog:onClose()
                        UIManager:close(self.settings_dialog)
                        UIManager:show(InfoMessage:new{
                            text = _("Settings saved."),
                            timeout = 2,
                        })
                    end,
                },
            },
        },
    }
    delete_checkbox = CheckButton:new{
        text = _("Delete files from server after download"),
        checked = self.settings:isTrue("delete_remote"),
        parent = self.settings_dialog,
    }
    self.settings_dialog:addWidget(delete_checkbox)
    UIManager:show(self.settings_dialog)
    self.settings_dialog:onShowKeyboard()
end

return WebDavFetcher
