-- SPDX-License-Identifier: GPL-3.0-only
module("luci.controller.luckybackup", package.seeall)
function index()
 if not require("nixio.fs").access("/etc/config/luckybackup") then return end
 entry({"admin","services","luckybackup"},cbi("luckybackup"),"Lucky 备份助手",61).dependent=true
 for _,action in ipairs({"status","run","test","download"}) do
  local node=entry({"admin","services","luckybackup",action},call("api_"..action));node.leaf=true
 end
end
local function response(data)
 local h=require("luci.http");h.header("Cache-Control","no-store");h.prepare_content("application/json");h.write(require("luci.jsonc").stringify(data))
end
local function authorized()
 local h,d=require("luci.http"),require("luci.dispatcher")
 local ctx=d.context
 if ctx.authuser~="root" then h.status(403,"Forbidden");return false end
 return true
end
local function post()
 local h,d=require("luci.http"),require("luci.dispatcher")
 if not authorized() then return false end
 if h.getenv("REQUEST_METHOD")~="POST" then h.status(405,"Method Not Allowed");return false end
 if tonumber(h.getenv("CONTENT_LENGTH") or "0")>256 then h.status(413,"Too Large");return false end
 if not d.context.authtoken or h.formvalue("token")~=d.context.authtoken then h.status(403,"Forbidden");response({error="登录已过期，请刷新页面"});return false end
 return true
end
function api_status()
 if not authorized() then return end
 local fs,j=require("nixio.fs"),require("luci.jsonc")
 local s=j.parse(fs.readfile("/tmp/luckybackup/status.json") or "") or {message="尚未执行备份",running=false}
 s.log=fs.readfile("/tmp/luckybackup/log") or ""
 s.download=fs.access("/tmp/luckybackup/latest.zip") and true or false
 s.configured=(require("luci.model.uci").cursor():get("luckybackup","main","open_token") or "")~=""
 response(s)
end
local function launch(mode)
 if not post() then return end
 local n=require("nixio")
 local pid=n.fork();if not pid then response({error="无法启动任务"});return end
 if pid==0 then
  n.setsid();local null=n.open("/dev/null","r+");n.dup(null,n.stdin);n.dup(null,n.stdout);n.dup(null,n.stderr);null:close()
  n.exec("/usr/libexec/luckybackup",mode);os.exit(127)
 end
 response({ok=true,message="任务已提交，请稍候查看状态"})
end
function api_run() launch("run") end
function api_test() launch("test") end
function api_download()
 if not post() then return end
 local h,fs=require("luci.http"),require("nixio.fs")
 local path="/tmp/luckybackup/latest.zip";local st=fs.lstat(path)
 if not st or st.type~="reg" or st.size>2097152 then h.status(404,"Not Found");return end
 local f=io.open(path,"rb");if not f then h.status(404,"Not Found");return end
 h.header("Cache-Control","no-store");h.header("X-Content-Type-Options","nosniff")
 h.header("Content-Disposition",'attachment; filename="lucky-backup.zip"');h.header("Content-Length",tostring(st.size));h.prepare_content("application/zip")
 while true do local block=f:read(16384);if not block then break end;h.write(block) end;f:close()
end
