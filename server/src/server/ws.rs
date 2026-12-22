use std::net::SocketAddr;
use std::sync::atomic::Ordering;
use std::time::Duration;

use axum::extract::ws::{Message, WebSocket, WebSocketUpgrade};
use axum::extract::{ConnectInfo, State};
use axum::http::HeaderMap;
use axum::response::{Html, IntoResponse, Response};
use futures_util::{SinkExt, StreamExt};
use rand::Rng;
use serde_json::{json, Value};
use tokio::sync::mpsc;

use super::state::{
    allow_attempt, is_valid_device_id, now_ms, random_hex, save_state_store, user_public,
    AppState, AuthedClient, ConnInfo, PendingRequest, RelayTicket, Room, Session,
    MAX_AUTH_ATTEMPTS, MAX_CREATE_ATTEMPTS, MAX_JOIN_ATTEMPTS, MAX_ROOMS,
    PENDING_REQUEST_LIFETIME_MS, ROOM_LIFETIME_MS,
};

fn host_header_value(headers: &HeaderMap) -> String {
    let raw = headers
        .get("host")
        .and_then(|value| value.to_str().ok())
        .unwrap_or("")
        .trim();
    if let Some(rest) = raw.strip_prefix('[') {
        return rest.split(']').next().unwrap_or("").to_string();
    }
    raw.split(':').next().unwrap_or("").to_string()
}

const SITE_HTML: &str = include_str!("site.html");

/// Handles both `GET /` (legacy clients connect to the bare signaling URL) and
/// `GET /ws`: WebSocket upgrade requests are accepted, plain HTTP gets the
/// product website.
pub async fn root_handler(
    ws: Result<
        WebSocketUpgrade,
        axum::extract::ws::rejection::WebSocketUpgradeRejection,
    >,
    State(state): State<AppState>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
) -> Response {
    match ws {
        Ok(ws) => {
            let host = host_header_value(&headers);
            let address = addr.to_string();
            ws.on_upgrade(move |socket| handle_socket(socket, state, address, host))
        }
        Err(_) => Html(SITE_HTML).into_response(),
    }
}

pub async fn ws_handler(
    ws: WebSocketUpgrade,
    State(state): State<AppState>,
    ConnectInfo(addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
) -> Response {
    let host = host_header_value(&headers);
    let address = addr.to_string();
    ws.on_upgrade(move |socket| handle_socket(socket, state, address, host))
}

async fn handle_socket(socket: WebSocket, state: AppState, address: String, host_header: String) {
    let conn_id = state.inner.next_conn.fetch_add(1, Ordering::SeqCst);
    let (mut sender, mut receiver) = socket.split();
    let (tx, mut rx) = mpsc::unbounded_channel::<Message>();
    {
        let mut conns = state.inner.conns.lock().unwrap();
        conns.insert(
            conn_id,
            ConnInfo {
                authed: None,
                room: None,
                tx: tx.clone(),
                last_activity: now_ms(),
            },
        );
    }
    let send_task = tokio::spawn(async move {
        while let Some(message) = rx.recv().await {
            if sender.send(message).await.is_err() {
                break;
            }
        }
    });

    while let Some(incoming) = receiver.next().await {
        let Ok(message) = incoming else {
            break;
        };
        touch_conn(&state, conn_id);
        match message {
            Message::Text(text) => match serde_json::from_str::<Value>(&text) {
                Ok(value) if value.is_object() => {
                    handle_message(conn_id, &state, &value, &host_header, &address).await;
                }
                _ => state.send_error(conn_id, "消息格式无效"),
            },
            Message::Binary(_) => state.send_error(conn_id, "不支持二进制消息"),
            Message::Close(_) => break,
            _ => {}
        }
    }

    cleanup_connection(conn_id, &state).await;
    drop(tx);
    send_task.abort();
}

async fn handle_message(
    conn_id: u64,
    state: &AppState,
    message: &Value,
    host_header: &str,
    address: &str,
) {
    let msg_type = message
        .get("type")
        .and_then(Value::as_str)
        .unwrap_or_default();
    if msg_type == "auth" {
        handle_auth(conn_id, state, message);
        return;
    }
    let is_authed = {
        let conns = state.inner.conns.lock().unwrap();
        conns
            .get(&conn_id)
            .map(|conn| conn.authed.is_some())
            .unwrap_or(false)
    };
    if is_authed {
        handle_authed_message(conn_id, state, message, host_header);
        return;
    }

    match msg_type {
        "host:create" => handle_host_create(conn_id, state, host_header, address),
        "viewer:join" => handle_viewer_join(conn_id, state, message, address),
        "host:accept" => handle_host_accept(conn_id, state, message, host_header),
        "signal" => handle_room_signal(conn_id, state, message),
        "viewer:leave" => handle_room_viewer_leave(conn_id, state),
        "host:disconnect" => handle_room_host_disconnect(conn_id, state),
        "host:close" => handle_room_host_close(conn_id, state),
        _ => {
            let in_room = {
                let conns = state.inner.conns.lock().unwrap();
                conns
                    .get(&conn_id)
                    .map(|conn| conn.room.is_some())
                    .unwrap_or(false)
            };
            if in_room {
                state.send_error(conn_id, "当前连接不支持该操作");
            } else {
                state.send_error(conn_id, "请先创建或加入房间");
            }
        }
    }
}

fn handle_auth(conn_id: u64, state: &AppState, message: &Value) {
    let already = {
        let conns = state.inner.conns.lock().unwrap();
        conns
            .get(&conn_id)
            .map(|conn| conn.authed.is_some())
            .unwrap_or(false)
    };
    if already {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "当前连接已登录" }),
        );
        return;
    }
    let token = message.get("token").and_then(Value::as_str).unwrap_or("");
    let payload = {
        let secret = state.inner.store.read().unwrap().secret.clone();
        super::state::verify_token(&secret, token)
    };
    let Some(payload) = payload else {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "登录已过期，请重新登录" }),
        );
        return;
    };
    let Some(user_id) = payload.get("uid").and_then(Value::as_str).map(str::to_string) else {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "登录已过期，请重新登录" }),
        );
        return;
    };
    let Some(user) = state.inner.user_by_id(&user_id) else {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "账号不存在或已注销" }),
        );
        return;
    };
    let device_id = message
        .get("deviceId")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_string();
    if !is_valid_device_id(&device_id) {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "设备编号无效" }),
        );
        return;
    }
    let was_removed = {
        let store = state.inner.store.read().unwrap();
        store
            .removed_devices
            .iter()
            .any(|item| item.user_id == user.id && item.device_id == device_id)
    };
    if was_removed {
        state.send_to(
            conn_id,
            &json!({
                "type": "auth:error",
                "message": "本设备已从账号中删除，登录已失效，请重新登录",
            }),
        );
        return;
    }
    let device_name = message
        .get("deviceName")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .chars()
        .take(60)
        .collect::<String>();
    let device_name = if device_name.is_empty() {
        "Windows 设备".to_string()
    } else {
        device_name
    };
    let platform = message
        .get("platform")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .chars()
        .take(20)
        .collect::<String>();
    let platform = if platform.is_empty() {
        "win32".to_string()
    } else {
        platform
    };

    let conflict = {
        let mut store = state.inner.store.write().unwrap();
        let conflict = store
            .devices
            .iter()
            .any(|device| device.id == device_id && device.user_id != user.id);
        if conflict {
            true
        } else if let Some(existing) = store
            .devices
            .iter_mut()
            .find(|device| device.id == device_id)
        {
            existing.name = device_name.clone();
            existing.platform = platform.clone();
            existing.last_seen_at = now_ms();
            false
        } else {
            store.devices.push(super::state::DeviceRecord {
                id: device_id.clone(),
                user_id: user.id.clone(),
                name: device_name.clone(),
                platform: platform.clone(),
                last_seen_at: now_ms(),
            });
            false
        }
    };
    if conflict {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "设备编号已被其他账号占用" }),
        );
        return;
    }
    save_state_store(state);

    eprintln!(
        "[ccc-conn] auth ok conn={} device={} name={}",
        conn_id, device_id, device_name
    );
    let auth = AuthedClient {
        user_id: user.id.clone(),
        device_id: device_id.clone(),
    };
    {
        let mut conns = state.inner.conns.lock().unwrap();
        if let Some(conn) = conns.get_mut(&conn_id) {
            conn.authed = Some(auth.clone());
        }
    }
    state
        .inner
        .user_conns
        .lock()
        .unwrap()
        .entry(user.id.clone())
        .or_default()
        .insert(conn_id);
    state
        .inner
        .device_conns
        .lock()
        .unwrap()
        .entry(format!("{}:{}", user.id, device_id))
        .or_default()
        .insert(conn_id);
    if let Some(password) = message.get("connectPassword").and_then(Value::as_str) {
        let password = password.trim();
        if !password.is_empty() && password.len() <= 64 {
            state
                .inner
                .set_device_password(&user.id, &device_id, password);
        }
    }
    state.send_to(
        conn_id,
        &json!({
            "type": "auth:ok",
            "user": user_public(&user),
            "devices": state.inner.list_devices(&user.id),
        }),
    );
    state.inner.broadcast_devices(&user.id);
}

fn handle_authed_message(conn_id: u64, state: &AppState, message: &Value, host_header: &str) {
    let Some(auth) = ({
        let conns = state.inner.conns.lock().unwrap();
        conns.get(&conn_id).and_then(|conn| conn.authed.clone())
    }) else {
        return;
    };
    let msg_type = message
        .get("type")
        .and_then(Value::as_str)
        .unwrap_or_default();

    match msg_type {
        "devices:list" => {
            state.send_to(
                conn_id,
                &json!({
                    "type": "devices:update",
                    "devices": state.inner.list_devices(&auth.user_id),
                }),
            );
        }
        "device:password" => {
            let password = message
                .get("password")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_string();
            if password.len() <= 64 {
                state
                    .inner
                    .set_device_password(&auth.user_id, &auth.device_id, &password);
            }
        }
        "device:rename" => {
            let device_id = message
                .get("deviceId")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_string();
            let name: String = message
                .get("name")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .chars()
                .take(60)
                .collect();
            if name.is_empty() {
                state.send_to(
                    conn_id,
                    &json!({ "type": "device:error", "message": "设备名称不能为空" }),
                );
                return;
            }
            let changed = {
                let mut store = state.inner.store.write().unwrap();
                match store
                    .devices
                    .iter_mut()
                    .find(|device| device.id == device_id && device.user_id == auth.user_id)
                {
                    Some(device) => {
                        device.name = name.clone();
                        true
                    }
                    None => false,
                }
            };
            if changed {
                save_state_store(state);
                state.inner.broadcast_devices(&auth.user_id);
            } else {
                state.send_to(
                    conn_id,
                    &json!({ "type": "device:error", "message": "设备不存在或无权操作" }),
                );
            }
        }
        "device:delete" => {
            let device_id = message
                .get("deviceId")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_string();
            let removed = {
                let mut store = state.inner.store.write().unwrap();
                let before = store.devices.len();
                store
                    .devices
                    .retain(|device| !(device.id == device_id && device.user_id == auth.user_id));
                let removed = store.devices.len() < before;
                if removed {
                    store
                        .removed_devices
                        .retain(|item| !(item.user_id == auth.user_id && item.device_id == device_id));
                    store.removed_devices.push(super::state::RemovedDevice {
                        user_id: auth.user_id.clone(),
                        device_id: device_id.clone(),
                        removed_at: now_ms(),
                    });
                }
                removed
            };
            if removed {
                state.inner.remove_device_password(&auth.user_id, &device_id);
                save_state_store(state);
                state.inner.broadcast_devices(&auth.user_id);
                let notify_state = state.clone();
                let notify_id = device_id.clone();
                tokio::spawn(async move {
                    super::http::notify_hbbs_device_deleted(&notify_state, &notify_id).await;
                });
                let conn_ids: Vec<u64> = state
                    .inner
                    .device_conns
                    .lock()
                    .unwrap()
                    .get(&format!("{}:{}", auth.user_id, device_id))
                    .map(|set| set.iter().copied().collect())
                    .unwrap_or_default();
                for target in conn_ids {
                    state.send_to(
                        target,
                        &json!({
                            "type": "auth:error",
                            "message": "本设备已从账号中删除，登录已失效，请重新登录",
                        }),
                    );
                    let tx = {
                        let conns = state.inner.conns.lock().unwrap();
                        conns.get(&target).map(|conn| conn.tx.clone())
                    };
                    if let Some(tx) = tx {
                        let _ = tx.send(Message::Close(None));
                    }
                }
            } else {
                state.send_to(
                    conn_id,
                    &json!({ "type": "device:error", "message": "设备不存在或无权操作" }),
                );
            }
        }
        "connect:request" => {
            if state.session_for_conn(conn_id).is_some() {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "当前正在会话中" }),
                );
                return;
            }
            let target_device_id = message
                .get("deviceId")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            if target_device_id == auth.device_id {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "不能连接本机" }),
                );
                return;
            }
            let target_device = {
                let store = state.inner.store.read().unwrap();
                store
                    .devices
                    .iter()
                    .find(|device| device.id == target_device_id && device.user_id == auth.user_id)
                    .cloned()
            };
            let Some(target_device) = target_device else {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "设备不存在或不属于当前账号" }),
                );
                return;
            };
            let candidates: Vec<u64> = {
                let key = format!("{}:{}", auth.user_id, target_device.id);
                let guard = state.inner.device_conns.lock().unwrap();
                guard
                    .get(&key)
                    .map(|set| set.iter().copied().collect())
                    .unwrap_or_default()
            };
            let online: Vec<u64> = candidates
                .into_iter()
                .filter(|id| state.session_for_conn(*id).is_none())
                .filter(|id| {
                    let conns = state.inner.conns.lock().unwrap();
                    conns.contains_key(id)
                })
                .collect();
            if online.is_empty() {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "对方设备不在线" }),
                );
                return;
            }
            let busy = {
                let pending = state.inner.pending.lock().unwrap();
                pending.values().any(|item| {
                    item.user_id == auth.user_id && item.to_device_id == target_device.id
                })
            };
            if busy {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "对方正在处理其他连接请求" }),
                );
                return;
            }
            let target_conn = online[0];
            let request_id = uuid::Uuid::new_v4().to_string();
            eprintln!(
                "[ccc-conn] connect:request conn={} from={} -> target={} conn={} request={}",
                conn_id, auth.device_id, target_device.id, target_conn, request_id
            );
            let view_only = message
                .get("viewOnly")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let pending_request = PendingRequest {
                request_id: request_id.clone(),
                user_id: auth.user_id.clone(),
                from_conn: conn_id,
                from_device_id: auth.device_id.clone(),
                to_conn: target_conn,
                to_device_id: target_device.id.clone(),
                view_only,
                created_at: now_ms(),
            };
            state
                .inner
                .pending
                .lock()
                .unwrap()
                .insert(request_id.clone(), pending_request);
            let user = state.inner.user_by_id(&auth.user_id);
            state.send_to(
                target_conn,
                &json!({
                    "type": "connect:request",
                    "requestId": request_id,
                    "viewOnly": view_only,
                    "from": {
                        "deviceId": auth.device_id,
                        "deviceName": state.inner.device_name(&auth.user_id, &auth.device_id),
                        "phone": user.as_ref().map(|u| super::state::mask_phone(&u.phone)).unwrap_or_default(),
                        "nickname": user.as_ref().map(|u| u.nickname.clone()).unwrap_or_default(),
                    },
                }),
            );
            state.send_to(
                conn_id,
                &json!({
                    "type": "connect:waiting",
                    "requestId": request_id,
                    "deviceId": target_device.id,
                    "deviceName": target_device.name,
                }),
            );
        }
        "connect:response" => {
            let request_id = message
                .get("requestId")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let pending = state.inner.pending.lock().unwrap().remove(&request_id);
            let Some(pending) = pending else {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "连接请求已失效" }),
                );
                return;
            };
            if pending.to_conn != conn_id {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "连接请求已失效" }),
                );
                return;
            }
            let accepted = message
                .get("accepted")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            eprintln!(
                "[ccc-conn] connect:response conn={} request={} accepted={}",
                conn_id, request_id, accepted
            );
            if !accepted {
                state.send_to(
                    pending.from_conn,
                    &json!({
                        "type": "connect:rejected",
                        "requestId": request_id,
                        "message": "对方拒绝了连接请求",
                    }),
                );
                return;
            }
            if state.session_for_conn(conn_id).is_some()
                || state.session_for_conn(pending.from_conn).is_some()
            {
                state.send_to(
                    pending.from_conn,
                    &json!({ "type": "connect:failed", "message": "设备正在会话中" }),
                );
                return;
            }
            let session_id = uuid::Uuid::new_v4().to_string();
            let host_token = random_hex(24);
            let viewer_token = random_hex(24);
            state.inner.relay_tickets.lock().unwrap().insert(
                session_id.clone(),
                RelayTicket {
                    session_id: session_id.clone(),
                    host_token: host_token.clone(),
                    viewer_token: viewer_token.clone(),
                },
            );
            let control_allowed = message
                .get("allowControl")
                .and_then(Value::as_bool)
                .unwrap_or(false)
                && !pending.view_only;
            let session = Session {
                id: session_id.clone(),
                user_id: auth.user_id.clone(),
                host_conn: conn_id,
                viewer_conn: pending.from_conn,
                host_device_id: auth.device_id.clone(),
                viewer_device_id: pending.from_device_id.clone(),
                control_allowed,
                view_only: pending.view_only,
                created_at: now_ms(),
            };
            {
                let mut sessions = state.inner.sessions.lock().unwrap();
                sessions.insert(session_id.clone(), session.clone());
            }
            {
                let mut socket_sessions = state.inner.socket_sessions.lock().unwrap();
                socket_sessions.insert(conn_id, session_id.clone());
                socket_sessions.insert(pending.from_conn, session_id.clone());
            }
            let relay = state.relay_info(host_header);
            let host_device = state.inner.device_name(&auth.user_id, &auth.device_id);
            state.send_to(
                pending.from_conn,
                &json!({
                    "type": "connect:accepted",
                    "sessionId": session_id,
                    "controlAllowed": control_allowed,
                    "viewOnly": pending.view_only,
                    "relay": relay,
                    "relayToken": viewer_token,
                    "hostDevice": { "id": auth.device_id, "name": host_device },
                }),
            );
            state.send_to(
                conn_id,
                &json!({
                    "type": "connect:accepted",
                    "sessionId": session_id,
                    "controlAllowed": control_allowed,
                    "viewOnly": pending.view_only,
                    "relay": relay,
                    "relayToken": host_token,
                }),
            );
        }
        "connect:cancel" => {
            let request_id = message
                .get("requestId")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let pending = {
                let mut pending_map = state.inner.pending.lock().unwrap();
                if pending_map
                    .get(&request_id)
                    .map(|item| item.from_conn == conn_id)
                    .unwrap_or(false)
                {
                    pending_map.remove(&request_id)
                } else {
                    None
                }
            };
            if let Some(pending) = pending {
                state.send_to(
                    pending.to_conn,
                    &json!({ "type": "connect:cancelled", "requestId": request_id }),
                );
            }
        }
        "signal" => {
            let Some(session) = state.session_for_conn(conn_id) else {
                state.send_to(
                    conn_id,
                    &json!({ "type": "connect:failed", "message": "当前没有进行中的会话" }),
                );
                return;
            };
            let peer = if session.host_conn == conn_id {
                session.viewer_conn
            } else {
                session.host_conn
            };
            state.send_to(
                peer,
                &json!({
                    "type": "rtc:signal",
                    "payload": message.get("payload").cloned().unwrap_or(Value::Null),
                }),
            );
        }
        "viewer:leave" => {
            if let Some(session) = state.session_for_conn(conn_id) {
                if session.viewer_conn == conn_id {
                    state.end_session(&session.id, true);
                }
            }
        }
        "host:disconnect" => {
            if let Some(session) = state.session_for_conn(conn_id) {
                if session.host_conn == conn_id {
                    state.end_session(&session.id, false);
                    state.send_to(conn_id, &json!({ "type": "viewer:left" }));
                }
            }
        }
        _ => state.send_error(conn_id, "当前连接不支持该操作"),
    }
}

fn new_room_code(state: &AppState) -> String {
    let mut rng = rand::thread_rng();
    loop {
        let code = format!("{:08}", rng.gen_range(0..100_000_000u32));
        if !state.inner.rooms.lock().unwrap().contains_key(&code) {
            return code;
        }
    }
}

fn handle_host_create(conn_id: u64, state: &AppState, host_header: &str, address: &str) {
    let already_in_room = {
        let conns = state.inner.conns.lock().unwrap();
        conns
            .get(&conn_id)
            .map(|conn| conn.room.is_some() || conn.authed.is_some())
            .unwrap_or(false)
    };
    if already_in_room {
        state.send_error(conn_id, "当前连接已加入房间");
        return;
    }
    if !allow_attempt(&state.inner.create_attempts, address, MAX_CREATE_ATTEMPTS) {
        state.send_error(conn_id, "创建配对码过于频繁，请稍后再试");
        return;
    }
    if state.inner.rooms.lock().unwrap().len() >= MAX_ROOMS {
        state.send_error(conn_id, "信令服务繁忙，请稍后再试");
        return;
    }
    let code = new_room_code(state);
    let expires_at = now_ms() + ROOM_LIFETIME_MS;
    let relay_session_id = format!("room-{code}");
    let host_token = random_hex(24);
    let viewer_token = random_hex(24);
    state.inner.relay_tickets.lock().unwrap().insert(
        relay_session_id.clone(),
        RelayTicket {
            session_id: relay_session_id.clone(),
            host_token: host_token.clone(),
            viewer_token: viewer_token.clone(),
        },
    );
    let room = Room {
        code: code.clone(),
        host: conn_id,
        viewer: None,
        expires_at,
        accepted: false,
        view_only: None,
        host_token: host_token.clone(),
        viewer_token,
        relay_session_id: relay_session_id.clone(),
    };
    state.inner.rooms.lock().unwrap().insert(code.clone(), room);
    {
        let mut conns = state.inner.conns.lock().unwrap();
        if let Some(conn) = conns.get_mut(&conn_id) {
            conn.room = Some(("host".to_string(), code.clone()));
        }
    }
    state.send_to(
        conn_id,
        &json!({
            "type": "host:ready",
            "roomCode": code,
            "expiresAt": expires_at,
            "relay": state.relay_info(host_header),
            "relayToken": host_token,
            "sessionId": relay_session_id,
        }),
    );
}

fn handle_viewer_join(conn_id: u64, state: &AppState, message: &Value, address: &str) {
    if !allow_attempt(&state.inner.join_attempts, address, MAX_JOIN_ATTEMPTS) {
        state.send_error(conn_id, "尝试次数过多，请稍后再试");
        return;
    }
    let already_in_room = {
        let conns = state.inner.conns.lock().unwrap();
        conns
            .get(&conn_id)
            .map(|conn| conn.room.is_some() || conn.authed.is_some())
            .unwrap_or(false)
    };
    if already_in_room {
        state.send_error(conn_id, "当前连接已加入房间");
        return;
    }
    let code = message
        .get("roomCode")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    if code.len() != 8 || !code.chars().all(|ch| ch.is_ascii_digit()) {
        state.send_error(conn_id, "请输入 8 位数字配对码");
        return;
    }
    let view_only = message
        .get("viewOnly")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let join_result: Result<u64, &'static str> = {
        let mut rooms = state.inner.rooms.lock().unwrap();
        let snapshot = rooms
            .get(&code)
            .map(|room| (room.expires_at <= now_ms(), room.viewer.is_none(), room.host));
        match snapshot {
            Some((false, true, host)) => {
                if let Some(room) = rooms.get_mut(&code) {
                    room.viewer = Some(conn_id);
                    room.accepted = false;
                    room.view_only = Some(view_only);
                }
                Ok(host)
            }
            Some((true, _, _)) => {
                rooms.remove(&code);
                Err("配对码无效、已过期或正在使用中")
            }
            _ => Err("配对码无效、已过期或正在使用中"),
        }
    };
    let host_conn = match join_result {
        Ok(host_conn) => host_conn,
        Err(message) => {
            state.send_error(conn_id, message);
            return;
        }
    };
    {
        let mut conns = state.inner.conns.lock().unwrap();
        if let Some(conn) = conns.get_mut(&conn_id) {
            conn.room = Some(("viewer".to_string(), code));
        }
    }
    state.send_to(conn_id, &json!({ "type": "viewer:waiting" }));
    state.send_to(
        host_conn,
        &json!({ "type": "viewer:request", "viewOnly": view_only }),
    );
}

fn room_of(state: &AppState, conn_id: u64) -> Option<(String, String)> {
    let conns = state.inner.conns.lock().unwrap();
    conns.get(&conn_id).and_then(|conn| conn.room.clone())
}

fn handle_host_accept(
    conn_id: u64,
    state: &AppState,
    message: &Value,
    host_header: &str,
) {
    let Some((role, code)) = room_of(state, conn_id) else {
        state.send_error(conn_id, "请先创建或加入房间");
        return;
    };
    if role != "host" {
        state.send_error(conn_id, "当前连接不支持该操作");
        return;
    }
    let accepted_choice = message
        .get("accepted")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let allow_control = message
        .get("allowControl")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let (viewer_conn, accepted, control_allowed, relay_session_id, viewer_token, host_token) = {
        let mut rooms = state.inner.rooms.lock().unwrap();
        let Some(room) = rooms.get_mut(&code) else {
            state.send_error(conn_id, "配对码已过期");
            return;
        };
        let Some(viewer_conn) = room.viewer else {
            state.send_error(conn_id, "控制端已断开，请等待对方重新连接");
            return;
        };
        let accepted = accepted_choice;
        room.accepted = accepted;
        let control_allowed = accepted && allow_control && room.view_only != Some(true);
        (
            viewer_conn,
            accepted,
            control_allowed,
            room.relay_session_id.clone(),
            room.viewer_token.clone(),
            room.host_token.clone(),
        )
    };
    if !accepted {
        state.send_to(
            viewer_conn,
            &json!({ "type": "host:rejected", "controlAllowed": false }),
        );
        {
            let mut conns = state.inner.conns.lock().unwrap();
            if let Some(conn) = conns.get_mut(&viewer_conn) {
                conn.room = None;
            }
        }
        if let Some(room) = state.inner.rooms.lock().unwrap().get_mut(&code) {
            room.viewer = None;
            room.accepted = false;
            room.view_only = None;
        }
        return;
    }
    state
        .inner
        .relay_tickets
        .lock()
        .unwrap()
        .entry(relay_session_id.clone())
        .or_insert_with(|| RelayTicket {
            session_id: relay_session_id.clone(),
            host_token: host_token.clone(),
            viewer_token: viewer_token.clone(),
        });
    state
        .inner
        .relay_waiting
        .lock()
        .unwrap()
        .remove(&relay_session_id);
    let relay = state.relay_info(host_header);
    let viewer_message = json!({
        "type": "host:accepted",
        "controlAllowed": control_allowed,
        "sessionId": relay_session_id,
        "relay": relay,
        "relayToken": viewer_token,
    });
    let host_message = json!({
        "type": "host:accepted",
        "controlAllowed": control_allowed,
        "sessionId": relay_session_id,
        "relay": relay,
        "relayToken": host_token,
    });
    state.send_to(viewer_conn, &viewer_message);
    state.send_to(conn_id, &host_message);
}

fn handle_room_signal(conn_id: u64, state: &AppState, message: &Value) {
    let Some((role, code)) = room_of(state, conn_id) else {
        state.send_error(conn_id, "请先创建或加入房间");
        return;
    };
    let peer = {
        let rooms = state.inner.rooms.lock().unwrap();
        let Some(room) = rooms.get(&code) else {
            state.send_error(conn_id, "配对码已过期");
            return;
        };
        if !room.accepted {
            state.send_error(conn_id, "本机尚未同意本次连接");
            return;
        }
        if role == "host" {
            room.viewer
        } else {
            Some(room.host)
        }
    };
    if let Some(peer) = peer {
        state.send_to(
            peer,
            &json!({
                "type": "rtc:signal",
                "payload": message.get("payload").cloned().unwrap_or(Value::Null),
            }),
        );
    }
}

fn handle_room_viewer_leave(conn_id: u64, state: &AppState) {
    let Some((role, code)) = room_of(state, conn_id) else {
        return;
    };
    if role != "viewer" {
        return;
    }
    let (host_conn, relay_session_id) = {
        let mut rooms = state.inner.rooms.lock().unwrap();
        let Some(room) = rooms.get_mut(&code) else {
            return;
        };
        if room.viewer != Some(conn_id) {
            return;
        }
        room.viewer = None;
        room.accepted = false;
        room.view_only = None;
        (room.host, room.relay_session_id.clone())
    };
    state
        .inner
        .relay_tickets
        .lock()
        .unwrap()
        .remove(&relay_session_id);
    state
        .inner
        .relay_waiting
        .lock()
        .unwrap()
        .remove(&relay_session_id);
    {
        let mut conns = state.inner.conns.lock().unwrap();
        if let Some(conn) = conns.get_mut(&conn_id) {
            conn.room = None;
        }
    }
    state.send_to(host_conn, &json!({ "type": "viewer:left" }));
}

fn handle_room_host_disconnect(conn_id: u64, state: &AppState) {
    let Some((role, code)) = room_of(state, conn_id) else {
        return;
    };
    if role != "host" {
        return;
    }
    let (viewer, relay_session_id) = {
        let mut rooms = state.inner.rooms.lock().unwrap();
        let Some(room) = rooms.get_mut(&code) else {
            return;
        };
        let viewer = room.viewer.take();
        room.accepted = false;
        room.view_only = None;
        (viewer, room.relay_session_id.clone())
    };
    if viewer.is_some() {
        state
            .inner
            .relay_tickets
            .lock()
            .unwrap()
            .remove(&relay_session_id);
        state
            .inner
            .relay_waiting
            .lock()
            .unwrap()
            .remove(&relay_session_id);
    }
    if let Some(viewer) = viewer {
        {
            let mut conns = state.inner.conns.lock().unwrap();
            if let Some(conn) = conns.get_mut(&viewer) {
                conn.room = None;
            }
        }
        state.send_to(viewer, &json!({ "type": "host:closed" }));
        state.send_to(conn_id, &json!({ "type": "viewer:left" }));
    }
}

fn handle_room_host_close(conn_id: u64, state: &AppState) {
    let Some((role, code)) = room_of(state, conn_id) else {
        return;
    };
    if role != "host" {
        return;
    }
    close_room(state, &code, false);
}

fn close_room(state: &AppState, code: &str, notify_host: bool) {
    let room = state.inner.rooms.lock().unwrap().remove(code);
    let Some(room) = room else {
        return;
    };
    {
        let mut conns = state.inner.conns.lock().unwrap();
        if let Some(conn) = conns.get_mut(&room.host) {
            if conn.room.as_ref().map(|(_, c)| c.as_str()) == Some(code) {
                conn.room = None;
            }
        }
        if let Some(viewer) = room.viewer {
            if let Some(conn) = conns.get_mut(&viewer) {
                if conn.room.as_ref().map(|(_, c)| c.as_str()) == Some(code) {
                    conn.room = None;
                }
            }
        }
    }
    if let Some(viewer) = room.viewer {
        state.send_to(viewer, &json!({ "type": "host:closed" }));
    }
    if notify_host {
        state.send_to(room.host, &json!({ "type": "room:closed" }));
    }
    state
        .inner
        .relay_tickets
        .lock()
        .unwrap()
        .remove(&room.relay_session_id);
    state
        .inner
        .relay_waiting
        .lock()
        .unwrap()
        .remove(&room.relay_session_id);
}

fn touch_conn(state: &AppState, conn_id: u64) {
    let mut conns = state.inner.conns.lock().unwrap();
    if let Some(conn) = conns.get_mut(&conn_id) {
        conn.last_activity = now_ms();
    }
}

async fn cleanup_connection(conn_id: u64, state: &AppState) {
    forget_connection(conn_id, state);
}

/// Removes a connection from the routing tables without waiting for the socket
/// read loop to notice. Returns the removed connection (including its sender).
fn forget_connection(conn_id: u64, state: &AppState) -> Option<ConnInfo> {
    let conn = state.inner.conns.lock().unwrap().remove(&conn_id)?;
    if let Some(auth) = &conn.authed {
        eprintln!(
            "[ccc-conn] disconnect conn={} device={}",
            conn_id, auth.device_id
        );
    }
    if let Some(auth) = conn.authed.clone() {
        if let Some(session) = state.session_for_conn(conn_id) {
            let viewer_left = session.viewer_conn == conn_id;
            state.end_session(&session.id, viewer_left);
        }
        {
            let mut user_conns = state.inner.user_conns.lock().unwrap();
            if let Some(set) = user_conns.get_mut(&auth.user_id) {
                set.remove(&conn_id);
                if set.is_empty() {
                    user_conns.remove(&auth.user_id);
                }
            }
        }
        let device_key = format!("{}:{}", auth.user_id, auth.device_id);
        let device_offline = {
            let mut device_conns = state.inner.device_conns.lock().unwrap();
            if let Some(set) = device_conns.get_mut(&device_key) {
                set.remove(&conn_id);
                if set.is_empty() {
                    device_conns.remove(&device_key);
                    true
                } else {
                    false
                }
            } else {
                false
            }
        };
        if device_offline {
            state
                .inner
                .remove_device_password(&auth.user_id, &auth.device_id);
            let mut store = state.inner.store.write().unwrap();
            if let Some(device) = store
                .devices
                .iter_mut()
                .find(|device| device.id == auth.device_id && device.user_id == auth.user_id)
            {
                device.last_seen_at = now_ms();
            }
            drop(store);
            save_state_store(state);
        }
        let pending_to_cancel: Vec<PendingRequest> = {
            let mut pending = state.inner.pending.lock().unwrap();
            let matching: Vec<String> = pending
                .iter()
                .filter(|(_, item)| item.from_conn == conn_id || item.to_conn == conn_id)
                .map(|(key, _)| key.clone())
                .collect();
            matching
                .into_iter()
                .filter_map(|key| pending.remove(&key))
                .collect()
        };
        for pending in pending_to_cancel {
            if pending.from_conn == conn_id {
                state.send_to(
                    pending.to_conn,
                    &json!({ "type": "connect:cancelled", "requestId": pending.request_id }),
                );
            } else {
                state.send_to(
                    pending.from_conn,
                    &json!({
                        "type": "connect:rejected",
                        "requestId": pending.request_id,
                        "message": "对方设备已离线",
                    }),
                );
            }
        }
        state.inner.broadcast_devices(&auth.user_id);
        return Some(conn);
    }
    if let Some((role, code)) = conn.room.clone() {
        if role == "host" {
            close_room(state, &code, false);
        } else {
            let (host_conn, relay_session_id) = {
                let mut rooms = state.inner.rooms.lock().unwrap();
                let Some(room) = rooms.get_mut(&code) else {
                    return None;
                };
                if room.viewer != Some(conn_id) {
                    return None;
                }
                room.viewer = None;
                room.accepted = false;
                room.view_only = None;
                (room.host, room.relay_session_id.clone())
            };
            state
                .inner
                .relay_tickets
                .lock()
                .unwrap()
                .remove(&relay_session_id);
            state
                .inner
                .relay_waiting
                .lock()
                .unwrap()
                .remove(&relay_session_id);
            state.send_to(host_conn, &json!({ "type": "viewer:left" }));
        }
    }
    Some(conn)
}

pub async fn maintenance_loop(state: AppState) {
    loop {
        tokio::time::sleep(Duration::from_secs(30)).await;
        let now = now_ms();
        // Heartbeat: ping every connection and drop sockets that stopped
        // responding (e.g. crashed clients behind NAT) so they don't stay
        // "online" and swallow connect requests.
        let conn_snapshot: Vec<(u64, mpsc::UnboundedSender<Message>, i64)> = {
            let conns = state.inner.conns.lock().unwrap();
            conns
                .iter()
                .map(|(id, conn)| (*id, conn.tx.clone(), conn.last_activity))
                .collect()
        };
        for (_, tx, _) in &conn_snapshot {
            let _ = tx.send(Message::Ping(Vec::new()));
        }
        for (conn_id, _, last_activity) in &conn_snapshot {
            if now - *last_activity > 90_000 {
                if let Some(conn) = forget_connection(*conn_id, &state) {
                    eprintln!("[ccc-conn] heartbeat timeout conn={}", conn_id);
                    let _ = conn.tx.send(Message::Close(None));
                }
            }
        }
        let expired_codes: Vec<String> = {
            let rooms = state.inner.rooms.lock().unwrap();
            rooms
                .iter()
                .filter(|(_, room)| {
                    room.expires_at <= now && !(room.viewer.is_some() && room.accepted)
                })
                .map(|(code, _)| code.clone())
                .collect()
        };
        for code in expired_codes {
            close_room(&state, &code, true);
        }
        let expired_pending: Vec<PendingRequest> = {
            let mut pending = state.inner.pending.lock().unwrap();
            let keys: Vec<String> = pending
                .iter()
                .filter(|(_, item)| now - item.created_at >= PENDING_REQUEST_LIFETIME_MS)
                .map(|(key, _)| key.clone())
                .collect();
            keys.into_iter().filter_map(|key| pending.remove(&key)).collect()
        };
        for pending in expired_pending {
            eprintln!(
                "[ccc-conn] connect:request expired request={}",
                pending.request_id
            );
            state.send_to(
                pending.from_conn,
                &json!({
                    "type": "connect:rejected",
                    "requestId": pending.request_id,
                    "message": "对方未在时限内响应",
                }),
            );
            state.send_to(
                pending.to_conn,
                &json!({ "type": "connect:cancelled", "requestId": pending.request_id }),
            );
        }
        for map in [
            &state.inner.join_attempts,
            &state.inner.create_attempts,
            &state.inner.auth_attempts,
        ] {
            map.lock()
                .unwrap()
                .retain(|_, attempt| now - attempt.started_at < super::state::JOIN_WINDOW_MS);
        }
        {
            let mut waiting = state.inner.relay_waiting.lock().unwrap();
            for peers in waiting.values_mut() {
                peers.retain(|_, peer| peer.inserted_at.elapsed() < Duration::from_secs(60));
            }
            waiting.retain(|_, peers| !peers.is_empty());
        }
    }
}
