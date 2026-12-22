use std::collections::HashSet;
use std::path::PathBuf;
use std::time::Duration;

use axum::body::Body;
use axum::extract::ws::Message;
use axum::extract::{Path, State};
use axum::http::header::{ACCEPT_RANGES, CACHE_CONTROL, CONTENT_LENGTH, CONTENT_RANGE, CONTENT_TYPE, RANGE};
use axum::http::{HeaderMap, HeaderValue, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::Json;
use serde_json::{json, Value};
use tokio::io::{AsyncReadExt, AsyncSeekExt};
use tokio_util::io::ReaderStream;

use super::state::{
    allow_attempt, hash_password, is_valid_device_id, is_valid_phone, issue_admin_token,
    issue_user_token, load_store, mask_phone, now_ms, password_matches, random_hex,
    save_state_store, secret_equals, user_public, verify_token, AppState, DeviceRecord,
    UserRecord, MAX_AUTH_ATTEMPTS,
};

pub fn client_addr(headers: &HeaderMap) -> String {
    headers
        .get("x-forwarded-for")
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.split(',').next())
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty())
        .or_else(|| {
            headers
                .get("x-real-ip")
                .and_then(|value| value.to_str().ok())
                .map(|value| value.to_string())
        })
        .unwrap_or_else(|| "unknown".to_string())
}

fn json_response(status: StatusCode, body: Value) -> Response {
    let mut response = (status, Json(body)).into_response();
    response
        .headers_mut()
        .insert(CACHE_CONTROL, HeaderValue::from_static("no-store"));
    response
}

fn error_response(status: StatusCode, message: &str) -> Response {
    json_response(status, json!({ "error": message }))
}

fn bearer_token(headers: &HeaderMap) -> String {
    headers
        .get("authorization")
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
        .map(|value| value.trim().to_string())
        .unwrap_or_default()
}

fn body_string(body: &Value, key: &str) -> String {
    body.get(key)
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string()
}

fn store_secret(state: &AppState) -> String {
    state.inner.store.read().unwrap().secret.clone()
}

pub async fn health() -> &'static str {
    "Ccc Desk signaling + relay service\n"
}

pub async fn admin_page(State(state): State<AppState>) -> Response {
    Response::builder()
        .status(StatusCode::OK)
        .header(CONTENT_TYPE, "text/html; charset=utf-8")
        .header(CACHE_CONTROL, "no-store")
        .body(Body::from(state.inner.admin_html.clone()))
        .unwrap_or_else(|_| StatusCode::INTERNAL_SERVER_ERROR.into_response())
}

pub async fn update_file(
    State(state): State<AppState>,
    Path(file_name): Path<String>,
    headers: HeaderMap,
) -> Response {
    let valid_name = !file_name.is_empty()
        && file_name
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || matches!(ch, '.' | '_' | '-'))
        && file_name
            .chars()
            .next()
            .map(|ch| ch.is_ascii_alphanumeric())
            .unwrap_or(false);
    if !valid_name || file_name.contains("..") {
        return (StatusCode::NOT_FOUND, "Not found\n").into_response();
    }
    let file_path: PathBuf = state.inner.config.updates_dir.join(&file_name);
    let metadata = match tokio::fs::metadata(&file_path).await {
        Ok(metadata) if metadata.is_file() => metadata,
        _ => return (StatusCode::NOT_FOUND, "Not found\n").into_response(),
    };
    let total = metadata.len();
    let content_type = if file_name.ends_with(".yml") || file_name.ends_with(".yaml") {
        "text/yaml; charset=utf-8"
    } else if file_name.ends_with(".json") {
        "application/json; charset=utf-8"
    } else if file_name.ends_with(".png") {
        "image/png"
    } else if file_name.ends_with(".jpg") || file_name.ends_with(".jpeg") {
        "image/jpeg"
    } else if file_name.ends_with(".svg") {
        "image/svg+xml"
    } else if file_name.ends_with(".ico") {
        "image/x-icon"
    } else if file_name.ends_with(".css") {
        "text/css; charset=utf-8"
    } else if file_name.ends_with(".js") {
        "application/javascript; charset=utf-8"
    } else {
        "application/octet-stream"
    };

    let mut start = 0u64;
    let mut end = total.saturating_sub(1);
    let mut partial = false;
    if total == 0 {
        return Response::builder()
            .status(StatusCode::OK)
            .header(CONTENT_TYPE, content_type)
            .header(CACHE_CONTROL, "no-cache")
            .body(Body::empty())
            .unwrap_or_else(|_| StatusCode::INTERNAL_SERVER_ERROR.into_response());
    }
    if let Some(range_header) = headers.get(RANGE).and_then(|value| value.to_str().ok()) {
        if let Some(spec) = range_header.trim().strip_prefix("bytes=") {
            if let Some((from, to)) = spec.split_once('-') {
                let parsed = if from.is_empty() {
                    to.parse::<u64>().ok().map(|suffix| {
                        let start = total.saturating_sub(suffix);
                        (start, total - 1)
                    })
                } else {
                    let start = from.parse::<u64>().ok();
                    let end = if to.is_empty() {
                        Some(total - 1)
                    } else {
                        to.parse::<u64>().ok()
                    };
                    match (start, end) {
                        (Some(start), Some(end)) => Some((start, end)),
                        _ => None,
                    }
                };
                match parsed {
                    Some((req_start, req_end))
                        if req_start <= req_end && req_start < total =>
                    {
                        start = req_start;
                        end = req_end.min(total - 1);
                        partial = true;
                    }
                    _ => {
                        return Response::builder()
                            .status(StatusCode::RANGE_NOT_SATISFIABLE)
                            .header(CONTENT_RANGE, format!("bytes */{total}"))
                            .body(Body::empty())
                            .unwrap_or_else(|_| StatusCode::RANGE_NOT_SATISFIABLE.into_response());
                    }
                }
            }
        }
    }

    let length = end - start + 1;
    let mut file = match tokio::fs::File::open(&file_path).await {
        Ok(file) => file,
        Err(_) => return (StatusCode::NOT_FOUND, "Not found\n").into_response(),
    };
    if partial {
        if file.seek(std::io::SeekFrom::Start(start)).await.is_err() {
            return StatusCode::INTERNAL_SERVER_ERROR.into_response();
        }
    }
    let stream = ReaderStream::new(file.take(length));
    let mut builder = Response::builder()
        .status(if partial {
            StatusCode::PARTIAL_CONTENT
        } else {
            StatusCode::OK
        })
        .header(CONTENT_TYPE, content_type)
        .header(ACCEPT_RANGES, "bytes")
        .header(CACHE_CONTROL, "no-cache")
        .header(CONTENT_LENGTH, length.to_string());
    if partial {
        builder = builder.header(CONTENT_RANGE, format!("bytes {start}-{end}/{total}"));
    }
    builder
        .body(Body::from_stream(stream))
        .unwrap_or_else(|_| StatusCode::INTERNAL_SERVER_ERROR.into_response())
}

pub async fn api_register(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Response {
    let address = client_addr(&headers);
    if !allow_attempt(&state.inner.auth_attempts, &address, MAX_AUTH_ATTEMPTS) {
        return error_response(StatusCode::TOO_MANY_REQUESTS, "操作过于频繁，请稍后再试");
    }
    let phone = body_string(&body, "phone").trim().to_string();
    let password = body_string(&body, "password");
    let nickname = body_string(&body, "nickname").trim().chars().take(30).collect::<String>();
    if !is_valid_phone(&phone) {
        return error_response(StatusCode::BAD_REQUEST, "请输入 11 位手机号");
    }
    if password.len() < 6 || password.len() > 64 {
        return error_response(StatusCode::BAD_REQUEST, "密码长度需为 6-64 位");
    }
    let mut store = state.inner.store.write().unwrap();
    if store.users.iter().any(|user| user.phone == phone) {
        return error_response(StatusCode::CONFLICT, "该手机号已注册，请直接登录");
    }
    let salt = random_hex(16);
    let now = now_ms();
    let user = UserRecord {
        id: uuid::Uuid::new_v4().to_string(),
        phone: phone.clone(),
        password_hash: hash_password(&password, &salt),
        salt,
        nickname: if nickname.is_empty() {
            format!("用户{}", &phone[phone.len() - 4..])
        } else {
            nickname
        },
        created_at: now,
        last_login_at: now,
    };
    store.users.push(user.clone());
    let secret = store.secret.clone();
    drop(store);
    save_state_store(&state);
    json_response(
        StatusCode::OK,
        json!({ "token": issue_user_token(&secret, &user.id), "user": user_public(&user) }),
    )
}

pub async fn api_login(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Response {
    let address = client_addr(&headers);
    if !allow_attempt(&state.inner.auth_attempts, &address, MAX_AUTH_ATTEMPTS) {
        return error_response(StatusCode::TOO_MANY_REQUESTS, "操作过于频繁，请稍后再试");
    }
    let phone = body_string(&body, "phone").trim().to_string();
    let password = body_string(&body, "password");
    let found = {
        let store = state.inner.store.read().unwrap();
        store
            .users
            .iter()
            .find(|user| user.phone == phone)
            .map(|user| (user.clone(), store.secret.clone()))
    };
    let Some((user, secret)) = found else {
        return error_response(StatusCode::UNAUTHORIZED, "手机号或密码错误");
    };
    if !password_matches(&password, &user.salt, &user.password_hash) {
        return error_response(StatusCode::UNAUTHORIZED, "手机号或密码错误");
    }
    let mut updated = user.clone();
    updated.last_login_at = now_ms();
    let device_id = body_string(&body, "deviceId").trim().to_string();
    {
        let mut store = state.inner.store.write().unwrap();
        if let Some(target) = store.users.iter_mut().find(|item| item.id == user.id) {
            target.last_login_at = updated.last_login_at;
        }
        if is_valid_device_id(&device_id) {
            store
                .removed_devices
                .retain(|item| !(item.user_id == user.id && item.device_id == device_id));
        }
    }
    save_state_store(&state);
    if is_valid_device_id(&device_id) {
        notify_hbbs_device_unblocked(&state, &device_id).await;
    }
    json_response(
        StatusCode::OK,
        json!({ "token": issue_user_token(&secret, &updated.id), "user": user_public(&updated) }),
    )
}

fn require_user(state: &AppState, headers: &HeaderMap) -> Option<UserRecord> {
    let secret = store_secret(state);
    let token = bearer_token(headers);
    let payload = verify_token(&secret, &token)?;
    let user_id = payload.get("uid")?.as_str()?;
    state.inner.user_by_id(user_id)
}

pub async fn api_me(State(state): State<AppState>, headers: HeaderMap) -> Response {
    let Some(user) = require_user(&state, &headers) else {
        return error_response(StatusCode::UNAUTHORIZED, "未登录或登录已过期");
    };
    json_response(
        StatusCode::OK,
        json!({ "user": user_public(&user), "devices": state.inner.list_devices(&user.id) }),
    )
}

pub async fn api_devices(State(state): State<AppState>, headers: HeaderMap) -> Response {
    let Some(user) = require_user(&state, &headers) else {
        return error_response(StatusCode::UNAUTHORIZED, "未登录或登录已过期");
    };
    json_response(
        StatusCode::OK,
        json!({ "devices": state.inner.list_devices(&user.id) }),
    )
}

pub async fn api_device_connect_password(
    State(state): State<AppState>,
    Path(device_id): Path<String>,
    headers: HeaderMap,
) -> Response {
    let Some(user) = require_user(&state, &headers) else {
        return error_response(StatusCode::UNAUTHORIZED, "未登录或登录已过期");
    };
    let device_id = device_id.trim().replace(' ', "");
    let owned = {
        let store = state.inner.store.read().unwrap();
        store
            .devices
            .iter()
            .any(|device| device.id == device_id && device.user_id == user.id)
    };
    if !owned {
        return error_response(StatusCode::NOT_FOUND, "设备不存在或无权操作");
    }
    match state.inner.device_password(&user.id, &device_id) {
        Some(password) if !password.is_empty() => json_response(
            StatusCode::OK,
            json!({ "password": password }),
        ),
        _ => error_response(
            StatusCode::CONFLICT,
            "设备未同步连接凭据，请确认设备在线且已升级到最新版 Ccc Desk",
        ),
    }
}

pub async fn api_admin_login(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Response {
    let address = client_addr(&headers);
    if !allow_attempt(&state.inner.auth_attempts, &address, MAX_AUTH_ATTEMPTS) {
        return error_response(StatusCode::TOO_MANY_REQUESTS, "操作过于频繁，请稍后再试");
    }
    let password = body_string(&body, "password");
    if !secret_equals(&password, &state.inner.config.admin_password) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员密码错误");
    }
    let secret = store_secret(&state);
    json_response(StatusCode::OK, json!({ "token": issue_admin_token(&secret) }))
}

fn require_admin(state: &AppState, headers: &HeaderMap) -> bool {
    let secret = store_secret(state);
    let token = bearer_token(headers);
    verify_token(&secret, &token)
        .and_then(|payload| payload.get("admin").and_then(Value::as_bool))
        .unwrap_or(false)
}

pub async fn api_admin_overview(State(state): State<AppState>, headers: HeaderMap) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let (users, devices) = {
        let store = state.inner.store.read().unwrap();
        (store.users.clone(), store.devices.clone())
    };
    let user_rows: Vec<Value> = users
        .iter()
        .map(|user| {
            let user_devices: Vec<Value> = devices
                .iter()
                .filter(|device| device.user_id == user.id)
                .map(|device| {
                    json!({
                        "id": device.id,
                        "name": device.name,
                        "platform": device.platform,
                        "online": state.inner.is_device_online(&device.user_id, &device.id),
                        "lastSeenAt": device.last_seen_at,
                    })
                })
                .collect();
            json!({
                "id": user.id,
                "phone": user.phone,
                "nickname": user.nickname,
                "createdAt": user.created_at,
                "lastLoginAt": user.last_login_at,
                "devices": user_devices,
            })
        })
        .collect();
    let sessions: Vec<Value> = {
        let guard = state.inner.sessions.lock().unwrap();
        guard
            .values()
            .map(|session| {
                json!({
                    "id": session.id,
                    "hostDevice": state.inner.device_name(&session.user_id, &session.host_device_id),
                    "viewerDevice": state.inner.device_name(&session.user_id, &session.viewer_device_id),
                    "controlAllowed": session.control_allowed,
                    "viewOnly": session.view_only,
                    "createdAt": session.created_at,
                })
            })
            .collect()
    };
    let online_devices = devices
        .iter()
        .filter(|device| state.inner.is_device_online(&device.user_id, &device.id))
        .count();
    json_response(
        StatusCode::OK,
        json!({
            "summary": {
                "totalUsers": users.len(),
                "totalDevices": devices.len(),
                "onlineDevices": online_devices,
                "activeSessions": sessions.len(),
            },
            "users": user_rows,
            "sessions": sessions,
        }),
    )
}


async fn rustdesk_admin_request(
    state: &AppState,
    which: &str,
    method: reqwest::Method,
    path: &str,
    body: Option<Value>,
) -> Result<Value, String> {
    let (base, token) = {
        let cfg = &state.inner.config;
        let base = if which == "hbbs" {
            cfg.rustdesk_hbbs_admin.clone()
        } else {
            cfg.rustdesk_hbbr_admin.clone()
        };
        (base, cfg.rustdesk_admin_token.clone())
    };
    if base.trim().is_empty() || token.trim().is_empty() {
        return Err("RustDesk 服务端管理接口未配置".to_string());
    }
    let url = format!("{}{}", base.trim_end_matches('/'), path);
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(6))
        .build()
        .map_err(|e| e.to_string())?;
    let mut req = client.request(method, &url).header("x-admin-token", &token);
    if let Some(body) = body {
        req = req.json(&body);
    }
    let resp = req
        .send()
        .await
        .map_err(|e| format!("无法连接 RustDesk 服务端（{url}）：{e}"))?;
    let status = resp.status();
    let data: Value = resp.json().await.unwrap_or_else(|_| json!({}));
    if !status.is_success() {
        return Err(data
            .get("error")
            .and_then(Value::as_str)
            .unwrap_or("RustDesk 服务端请求失败")
            .to_string());
    }
    Ok(data)
}

pub async fn notify_hbbs_device_deleted(state: &AppState, device_id: &str) {
    if let Err(err) = rustdesk_admin_request(
        state,
        "hbbs",
        reqwest::Method::DELETE,
        &format!("/peers/{}", device_id),
        None,
    )
    .await
    {
        eprintln!("[ccc-server] hbbs delete {device_id} failed: {err}");
    }
}

pub async fn notify_hbbs_device_unblocked(state: &AppState, device_id: &str) {
    if let Err(err) = rustdesk_admin_request(
        state,
        "hbbs",
        reqwest::Method::DELETE,
        &format!("/block/{}", device_id),
        None,
    )
    .await
    {
        eprintln!("[ccc-server] hbbs unblock {device_id} failed: {err}");
    }
}

pub async fn api_admin_rustdesk_overview(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let (hbbs_res, hbbr_res) = tokio::join!(
        rustdesk_admin_request(&state, "hbbs", reqwest::Method::GET, "/peers", None),
        rustdesk_admin_request(&state, "hbbr", reqwest::Method::GET, "/stats", None),
    );
    let mut errors: Vec<String> = Vec::new();
    let hbbs = match hbbs_res {
        Ok(v) => Some(v),
        Err(e) => {
            errors.push(format!("hbbs: {e}"));
            None
        }
    };
    let hbbr = match hbbr_res {
        Ok(v) => Some(v),
        Err(e) => {
            errors.push(format!("hbbr: {e}"));
            None
        }
    };
    let (users, devices) = {
        let store = state.inner.store.read().unwrap();
        (store.users.clone(), store.devices.clone())
    };
    let blocked: Vec<String> = hbbs
        .as_ref()
        .and_then(|h| h.get("stats"))
        .and_then(|s| s.get("blocked"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_str().map(str::to_string))
                .collect()
        })
        .unwrap_or_default();
    let mut rows: Vec<Value> = Vec::new();
    let mut seen: HashSet<String> = HashSet::new();
    if let Some(h) = &hbbs {
        if let Some(peers) = h.get("peers").and_then(Value::as_array) {
            for peer in peers {
                let id = peer["id"].as_str().unwrap_or("").to_string();
                if id.is_empty() || !seen.insert(id.clone()) {
                    continue;
                }
                let device = devices.iter().find(|d| d.id == id);
                let owner = device.and_then(|d| users.iter().find(|u| u.id == d.user_id));
                rows.push(json!({
                    "id": id,
                    "name": device.map(|d| d.name.clone()).unwrap_or_default(),
                    "platform": device.map(|d| d.platform.clone()).unwrap_or_default(),
                    "ownerNickname": owner.map(|u| u.nickname.clone()).unwrap_or_default(),
                    "ownerPhone": owner.map(|u| u.phone.clone()).unwrap_or_default(),
                    "online": peer["online"].as_bool().unwrap_or(false),
                    "registered": peer["registered"].as_bool().unwrap_or(false),
                    "ip": peer["ip"].as_str().unwrap_or(""),
                    "blocked": blocked.iter().any(|b| b == &id),
                }));
            }
        }
    }
    for device in &devices {
        if !seen.insert(device.id.clone()) {
            continue;
        }
        let owner = users.iter().find(|u| u.id == device.user_id);
        rows.push(json!({
            "id": device.id,
            "name": device.name,
            "platform": device.platform,
            "ownerNickname": owner.map(|u| u.nickname.clone()).unwrap_or_default(),
            "ownerPhone": owner.map(|u| u.phone.clone()).unwrap_or_default(),
            "online": false,
            "registered": false,
            "ip": "",
            "blocked": blocked.iter().any(|b| b == &device.id),
        }));
    }
    rows.sort_by(|a, b| a["id"].as_str().unwrap_or("").cmp(b["id"].as_str().unwrap_or("")));
    json_response(
        StatusCode::OK,
        json!({
            "configured": !state.inner.config.rustdesk_hbbs_admin.trim().is_empty()
                && !state.inner.config.rustdesk_admin_token.trim().is_empty(),
            "errors": errors,
            "hbbs": hbbs,
            "hbbr": hbbr,
            "devices": rows,
        }),
    )
}

pub async fn api_admin_rustdesk_kick(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<String>,
    Json(body): Json<Value>,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let block = body.get("block").and_then(Value::as_bool).unwrap_or(true);
    match rustdesk_admin_request(
        &state,
        "hbbs",
        reqwest::Method::POST,
        &format!("/peers/{}/kick", id),
        Some(json!({"block": block})),
    )
    .await
    {
        Ok(data) => json_response(StatusCode::OK, data),
        Err(e) => error_response(StatusCode::BAD_GATEWAY, &e),
    }
}

pub async fn api_admin_rustdesk_block(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<String>,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    match rustdesk_admin_request(
        &state,
        "hbbs",
        reqwest::Method::POST,
        &format!("/block/{}", id),
        Some(json!({})),
    )
    .await
    {
        Ok(data) => json_response(StatusCode::OK, data),
        Err(e) => error_response(StatusCode::BAD_GATEWAY, &e),
    }
}

pub async fn api_admin_rustdesk_unblock(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<String>,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    match rustdesk_admin_request(
        &state,
        "hbbs",
        reqwest::Method::DELETE,
        &format!("/block/{}", id),
        None,
    )
    .await
    {
        Ok(data) => json_response(StatusCode::OK, data),
        Err(e) => error_response(StatusCode::BAD_GATEWAY, &e),
    }
}

pub async fn api_admin_rustdesk_delete_device(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<String>,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let removed_user = {
        let mut store = state.inner.store.write().unwrap();
        if let Some(pos) = store.devices.iter().position(|d| d.id == id) {
            let device = store.devices.remove(pos);
            store
                .removed_devices
                .retain(|item| !(item.user_id == device.user_id && item.device_id == device.id));
            store.removed_devices.push(super::state::RemovedDevice {
                user_id: device.user_id.clone(),
                device_id: device.id.clone(),
                removed_at: now_ms(),
            });
            Some(device.user_id)
        } else {
            None
        }
    };
    let Some(user_id) = removed_user else {
        return error_response(StatusCode::NOT_FOUND, "设备不存在");
    };
    save_state_store(&state);
    state.inner.broadcast_devices(&user_id);
    let conn_ids: Vec<u64> = state
        .inner
        .device_conns
        .lock()
        .unwrap()
        .get(&format!("{}:{}", user_id, id))
        .map(|set| set.iter().copied().collect())
        .unwrap_or_default();
    for target in conn_ids {
        state.send_to(
            target,
            &json!({"type": "auth:error", "message": "本设备已从账号中删除，登录已失效，请重新登录"}),
        );
        let tx = {
            let conns = state.inner.conns.lock().unwrap();
            conns.get(&target).map(|conn| conn.tx.clone())
        };
        if let Some(tx) = tx {
            let _ = tx.send(Message::Close(None));
        }
    }
    notify_hbbs_device_deleted(&state, &id).await;
    json_response(StatusCode::OK, json!({"ok": true, "id": id}))
}

pub async fn api_admin_rustdesk_config(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let mut errors: Vec<String> = Vec::new();
    let mut hbbr_result = Value::Null;
    let mut hbbs_result = Value::Null;
    if let Some(force) = body.get("alwaysUseRelay").and_then(Value::as_bool) {
        match rustdesk_admin_request(
            &state,
            "hbbs",
            reqwest::Method::POST,
            "/relay",
            Some(json!({"always_use_relay": force})),
        )
        .await
        {
            Ok(v) => hbbs_result = v,
            Err(e) => errors.push(format!("hbbs: {e}")),
        }
    }
    let mut relay_body = serde_json::Map::new();
    for key in [
        "singleBandwidthMbps",
        "totalBandwidthMbps",
        "limitSpeedMbps",
        "downgradeThreshold",
        "downgradeStartCheckSec",
    ] {
        if let Some(v) = body.get(key) {
            relay_body.insert(key.to_string(), v.clone());
        }
    }
    if !relay_body.is_empty() {
        match rustdesk_admin_request(
            &state,
            "hbbr",
            reqwest::Method::POST,
            "/config",
            Some(Value::Object(relay_body)),
        )
        .await
        {
            Ok(v) => hbbr_result = v,
            Err(e) => errors.push(format!("hbbr: {e}")),
        }
    }
    json_response(
        if errors.is_empty() {
            StatusCode::OK
        } else {
            StatusCode::BAD_GATEWAY
        },
        json!({"ok": errors.is_empty(), "hbbs": hbbs_result, "hbbr": hbbr_result, "errors": errors}),
    )
}

async fn api_admin_rustdesk_ip_list(
    state: &AppState,
    headers: &HeaderMap,
    body: Value,
    which: &str,
) -> Response {
    if !require_admin(state, headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let ip = body.get("ip").and_then(Value::as_str).unwrap_or("").trim().to_string();
    let action = body
        .get("action")
        .and_then(Value::as_str)
        .unwrap_or("add")
        .to_string();
    if ip.is_empty() {
        return error_response(StatusCode::BAD_REQUEST, "请输入 IP 地址");
    }
    match rustdesk_admin_request(
        state,
        "hbbr",
        reqwest::Method::POST,
        &format!("/{}", which),
        Some(json!({"ip": ip, "action": action})),
    )
    .await
    {
        Ok(data) => json_response(StatusCode::OK, data),
        Err(e) => error_response(StatusCode::BAD_GATEWAY, &e),
    }
}

pub async fn api_admin_rustdesk_blocklist(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Response {
    api_admin_rustdesk_ip_list(&state, &headers, body, "blocklist").await
}

pub async fn api_admin_rustdesk_blacklist(
    State(state): State<AppState>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Response {
    api_admin_rustdesk_ip_list(&state, &headers, body, "blacklist").await
}

pub async fn api_admin_delete_user(
    State(state): State<AppState>,
    Path(user_id): Path<String>,
    headers: HeaderMap,
) -> Response {
    if !require_admin(&state, &headers) {
        return error_response(StatusCode::UNAUTHORIZED, "管理员登录已过期");
    }
    let existed = {
        let mut store = state.inner.store.write().unwrap();
        let before = store.users.len();
        store.users.retain(|user| user.id != user_id);
        store.devices.retain(|device| device.user_id != user_id);
        store.removed_devices.retain(|item| item.user_id != user_id);
        store.users.len() != before
    };
    if !existed {
        return error_response(StatusCode::NOT_FOUND, "用户不存在");
    }
    save_state_store(&state);
    let conn_ids: HashSet<u64> = {
        let mut user_conns = state.inner.user_conns.lock().unwrap();
        user_conns.remove(&user_id).unwrap_or_default()
    };
    for conn_id in conn_ids {
        state.send_to(
            conn_id,
            &json!({ "type": "auth:error", "message": "账号已被管理员删除" }),
        );
        let tx = {
            let conns = state.inner.conns.lock().unwrap();
            conns.get(&conn_id).map(|conn| conn.tx.clone())
        };
        if let Some(tx) = tx {
            let _ = tx.send(axum::extract::ws::Message::Close(None));
        }
    }
    let session_ids: Vec<String> = {
        let sessions = state.inner.sessions.lock().unwrap();
        sessions
            .values()
            .filter(|session| session.user_id == user_id)
            .map(|session| session.id.clone())
            .collect()
    };
    for session_id in session_ids {
        state.end_session(&session_id, false);
    }
    json_response(StatusCode::OK, json!({ "ok": true }))
}

#[allow(dead_code)]
pub fn reload_store(state: &AppState) {
    let fresh = load_store(&state.inner.config.data_file);
    *state.inner.store.write().unwrap() = fresh;
}

#[allow(dead_code)]
pub fn masked(phone: &str) -> String {
    mask_phone(phone)
}

#[allow(dead_code)]
fn _device_type_anchor(_device: &DeviceRecord) {}
