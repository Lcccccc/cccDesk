# ccc-server

Ccc Desk 的账号 / 设备在线状态 / 信令 / 更新文件服务，同时提供管理后台与旧版客户端的 TCP 中继。

- 独立 Rust crate（`axum` HTTP API + WebSocket），与根目录的 RustDesk 客户端内核互不依赖
- 数据保存在 `DATA_FILE`（默认 `data/db.json`），更新文件目录为 `UPDATES_DIR`（默认 `updates`）
- 远程桌面会话本身由 RustDesk 的 `hbbs` / `hbbr` 负责，本服务只负责账号、设备发现和在线状态

## 快速开始

### 本地运行

```bash
cd server
ADMIN_PASSWORD=change-me \
SIGNALING_HOST=127.0.0.1 SIGNALING_PORT=8877 RELAY_PORT=21117 \
RELAY_PUBLIC_HOST=your-domain.example \
DATA_FILE=./data/db.json UPDATES_DIR=./updates \
cargo run --release
```

### Docker Compose（推荐）

```bash
cd server
cp .env.example .env
# 编辑 .env：DOMAIN、ADMIN_PASSWORD，以及可选的 hbbs/hbbr 管理接口
docker compose up -d --build
docker compose ps
docker compose logs -f signal
```

`docker-compose.yml` 包含两个服务：

- `signal`：`ccc-server`（`127.0.0.1:8877` 仅本机可访问，`21117/TCP` 为旧版客户端中继端口）
- `caddy`：自动申请 HTTPS 证书并把 `https://${DOMAIN}` 反向代理到 `signal:8877`（支持 WebSocket）

`./data` 挂载为 `/app/data`（用户与设备数据库），`./updates` 挂载为 `/app/updates`（更新清单与安装包，只读）。

## 环境变量

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `SIGNALING_HOST` | `0.0.0.0` | 监听地址 |
| `SIGNALING_PORT` | `8877` | HTTP API / WebSocket / 管理后台 / 更新文件端口 |
| `RELAY_PORT` | `21117` | 旧版客户端 TCP 中继端口 |
| `RELAY_PUBLIC_HOST` | 空 | 对外公布的中继主机名（通常为你的域名） |
| `DATA_FILE` | `data/db.json` | 用户与设备数据库路径 |
| `UPDATES_DIR` | `updates` | 更新清单与安装包目录 |
| `ADMIN_PASSWORD` | 未设置时随机生成并打印到日志 | `/admin` 管理后台密码，**务必显式设置** |
| `RUSTDESK_HBBS_ADMIN` | 空 | hbbs 管理接口地址，如 `http://127.0.0.1:21120`（可选） |
| `RUSTDESK_HBBR_ADMIN` | 空 | hbbr 管理接口地址，如 `http://127.0.0.1:21121`（可选） |
| `RUSTDESK_ADMIN_TOKEN` | 空 | 与 hbbs / hbbr 的 `ADMIN_TOKEN` 保持一致（可选） |

## API 概览

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| `GET` | `/` | WebSocket 信令（兼容旧客户端）；普通 HTTP 请求返回服务名 |
| `GET` | `/ws` | WebSocket 信令（账号在线状态 / 配对 / 会话） |
| `GET` | `/health` | 健康检查，返回 `Ccc Desk signaling + relay service` |
| `POST` | `/api/auth/register` | 手机号注册（`phone`、`password`、`nickname`） |
| `POST` | `/api/auth/login` | 手机号登录（`phone`、`password`、`deviceId`） |
| `GET` | `/api/me` | 当前账号信息（Bearer Token） |
| `GET` | `/api/devices` | 当前账号设备列表（Bearer Token） |
| `GET` | `/api/devices/:id/connect-password` | 获取设备同步的连接密码（Bearer Token） |
| `GET` | `/updates/:file` | 更新清单与安装包（支持 Range） |
| `GET` | `/admin` | 管理后台页面 |
| `POST` | `/api/admin/login` | 管理后台登录（`password`） |
| `GET` | `/api/admin/overview` | 用户、设备、在线会话概览 |
| `DELETE` | `/api/admin/users/:id` | 删除用户 |
| `*` | `/api/admin/rustdesk/*` | hbbs / hbbr 管理（需要配置 `RUSTDESK_*_ADMIN`） |

WebSocket 消息（JSON）：

- 客户端 → 服务端：`auth`、`devices:list`、`device:rename`、`device:delete`、`device:password`
- 服务端 → 客户端：`auth:ok`、`auth:error`、`devices:update`、`device:error`

## 与 hbbs / hbbr 配合

客户端通过 `hbbs`（默认 `21116/TCP+UDP`）注册 ID 并打洞，通过 `hbbr`（本项目约定 `21127/TCP`）中继。
`ccc-server` 管理后台中的「远程服务（hbbs / hbbr）」面板依赖增强版 hbbs / hbbr 提供的管理接口
（`ADMIN_TOKEN`、`ADMIN_PORT=21120/21121`、`ADMIN_BIND=127.0.0.1`）。使用官方
[rustdesk-server](https://github.com/rustdesk/rustdesk-server) 时，管理后台的基础账号/设备功能仍然可用，
仅 hbbs / hbbr 管理面板不可用。

## 更新文件

把以下文件上传到 `updates/` 目录即可（无需重启服务）：

- Windows：`latest.yml` + `CccDesk-Setup-<版本>.exe`
- macOS：`latest-mac.yml` + `CccDesk-<版本>-macOS-<架构>.dmg`（或 `.zip`）
- Android：`android-latest.json` + `CccDesk-<版本>-android-arm64.apk`

清单格式见根目录 [`README.md`](../README.md) 的「自动更新」一节。

## 许可

AGPL-3.0，详见根目录 [`LICENCE`](../LICENCE)。
