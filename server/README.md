# Mneme 同步服务

该服务只用于用户点击 App 中“同步”后的完整资料库合并。它使用 Python 标准库，只监听 Tailscale 私网地址 `100.65.115.59:19487`；手机和 Mac 通过各自的 Tailscale VPN 直接连接，不向公网网卡开放端口。

服务器文件位于 `/home/jason/mneme-sync/`，持久数据位于 `/home/jason/mneme-sync/data/library.json`。systemd 单元名称为 `mneme-sync.service`，可用以下只读命令检查：

```sh
systemctl status mneme-sync.service
curl --fail http://100.65.115.59:19487/health
```

更新服务时，先替换 `mneme_sync_server.py`，再执行 `sudo systemctl restart mneme-sync.service`。服务端不需要第三方 Python 包，也不保存 App 或 SSH 密码。
