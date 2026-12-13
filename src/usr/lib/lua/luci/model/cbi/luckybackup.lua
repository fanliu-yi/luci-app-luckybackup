-- SPDX-License-Identifier: GPL-3.0-only
local m=Map("luckybackup","Lucky 备份助手","版本 0.1.0-3 · 导出 Lucky 原生 ZIP，支持 WebDAV 上传及下载回读校验。无常驻后台进程；不修改 Lucky 业务规则、不重启 Lucky。")
local s=m:section(NamedSection,"main","luckybackup","备份设置")
s.addremove=false
s:tab("lucky","Lucky 连接")
s:tab("webdav","WebDAV")
s:tab("schedule","计划任务")
local o=s:taboption("lucky",Value,"host","Lucky 管理地址","包含安全入口；本机访问优先使用 127.0.0.1。不要填写 #/set 等前端路径。")
o.rmempty=false;o.default="http://127.0.0.1:16601"
function o.validate(self,value)
 if #value>1024 or not value:match("^https?://[^/]+") or value:find("[%s?#%z]") or value:match("^https?://[^/]*@") then return nil,"请填写正确的HTTP/HTTPS地址，可包含安全入口" end
 return value:gsub("/+$","")
end
o=s:taboption("lucky",Value,"open_token","OpenToken","从 Lucky 设置中取得。不是登录密码；请勿发送到聊天或截图。留空时可以先查看界面。")
o.password=true;o.rmempty=true
local w=s:taboption("webdav",Flag,"webdav_enabled","启用 WebDAV 上传");w.default="0";w.rmempty=false
o=s:taboption("webdav",Value,"webdav_url","WebDAV 根地址","例如 https://nas.example/dav；必须是WebDAV服务端点，不是网盘分享链接。")
o:depends("webdav_enabled","1")
o=s:taboption("webdav",Value,"webdav_dir","专用备份目录","请先在WebDAV上创建目录。第一版不自动删除任何远端历史文件。")
o.default="LuckyBackup";o:depends("webdav_enabled","1")
o=s:taboption("webdav",Value,"username","WebDAV 用户名");o:depends("webdav_enabled","1")
o=s:taboption("webdav",Value,"password","WebDAV 密码");o.password=true;o:depends("webdav_enabled","1")
o=s:taboption("webdav",ListValue,"auth_mode","认证方式");o:value("basic","Basic（建议配合HTTPS）");o:value("digest","Digest");o.default="basic";o:depends("webdav_enabled","1")
o=s:taboption("schedule",Flag,"enabled","启用定时备份","先保存配置，再完成一次导出测试和立即备份。计划任务只有启用WebDAV时才会添加。")
o.default="0";o.rmempty=false
o=s:taboption("schedule",Value,"cron","Cron 表达式","五字段格式；默认每天04:00。关闭时不会添加任务。")
o.default="0 4 * * *"
function o.validate(self,value)
 local count=0
 for field in value:gmatch("%S+") do if not field:match("^[%d%*/,%-%s]+$") then return nil,"只允许五字段数字Cron表达式" end;count=count+1 end
 if count~=5 or #value>100 then return nil,"Cron必须有五个字段" end
 return value
end
function m.on_after_commit(self)
 require("nixio.fs").chmod("/etc/config/luckybackup","600")
 local code=require("luci.sys").call("/usr/libexec/luckybackup cron >/tmp/luckybackup-cron-result 2>&1")
 if code~=0 then self.message="配置已保存，但定时任务未生效：请检查WebDAV及Cron设置。" end
end
m:section(SimpleSection).template="luckybackup/status"
return m
