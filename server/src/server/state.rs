use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::atomic::AtomicU64;
use std::sync::{Arc, Mutex, RwLock};
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use axum::extract::ws::Message;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use hmac::{Hmac, Mac};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::Sha256;
use subtle::ConstantTimeEq;
use tokio::sync::mpsc::UnboundedSender;

pub const ROOM_LIFETIME_MS: i64 = 10 * 60 * 1000;
pub const PENDING_REQUEST_LIFETIME_MS: i64 = 60 * 1000;
pub const JOIN_WINDOW_MS: i64 = 60 * 1000;
pub const MAX_JOIN_ATTEMPTS: u32 = 8;
pub const MAX_CREATE_ATTEMPTS: u32 = 20;
pub const MAX_AUTH_ATTEMPTS: u32 = 40;
pub const MAX_ROOMS: usize = 5000;
pub const USER_TOKEN_LIFETIME_MS: i64 = 30 * 24 * 60 * 60 * 1000;
pub const ADMIN_TOKEN_LIFETIME_MS: i64 = 12 * 60 * 60 * 1000;

type HmacSha256 = Hmac<Sha256>;

#[derive(Clone, Debug)]
pub struct ServerConfig {
    pub host: String,
    pub port: u16,
    pub relay_port: u16,
    /// Host name advertised to clients for the TCP relay. When empty, the host
    /// name used by the client for its WebSocket connection is echoed back.
    pub relay_public_host: String,
    pub data_file: PathBuf,
    pub updates_dir: PathBuf,
    pub admin_password: String,
    pub rustdesk_hbbs_admin: String,
    pub rustdesk_hbbr_admin: String,
    pub rustdesk_admin_token: String,
}

impl ServerConfig {
    pub fn from_env() -> Self {
        let host = std::env::var("SIGNALING_HOST").unwrap_or_else(|_| "0.0.0.0".to_string());
        let port = std::env::var("SIGNALING_PORT")
            .ok()
            .and_then(|value| value.parse().ok())
            .unwrap_or(8877);
        let relay_port = std::env::var("RELAY_PORT")
            .ok()
            .and_then(|value| value.parse().ok())
            .unwrap_or(21117);
        let relay_public_host = std::env::var("RELAY_PUBLIC_HOST").unwrap_or_default();
        let data_file = std::env::var("DATA_FILE")
            .map(PathBuf::from)
            .unwrap_or_else(|_| std::env::current_dir().unwrap_or_default().join("data").join("db.json"));
        let updates_dir = std::env::var("UPDATES_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|_| std::env::current_dir().unwrap_or_default().join("updates"));
        let admin_password = std::env::var("ADMIN_PASSWORD")
            .ok()
            .filter(|value| !value.trim().is_empty())
            .unwrap_or_else(|| {
                let generated = random_hex(12);
                eprintln!(
                    "[ccc-server] ADMIN_PASSWORD not set; generated admin password for this run: {generated}"
                );
                generated
            });
        let rustdesk_hbbs_admin = std::env::var("RUSTDESK_HBBS_ADMIN").unwrap_or_default();
        let rustdesk_hbbr_admin = std::env::var("RUSTDESK_HBBR_ADMIN").unwrap_or_default();
        let rustdesk_admin_token = std::env::var("RUSTDESK_ADMIN_TOKEN").unwrap_or_default();
        Self {
            host,
            port,
            relay_port,
            relay_public_host,
            data_file,
            updates_dir,
            admin_password,
            rustdesk_hbbs_admin,
            rustdesk_hbbr_admin,
            rustdesk_admin_token,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UserRecord {
    pub id: String,
    pub phone: String,
    pub password_hash: String,
    pub salt: String,
    pub nickname: String,
    pub created_at: i64,
    pub last_login_at: i64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DeviceRecord {
    pub id: String,
    pub user_id: String,
    pub name: String,
    pub platform: String,
    pub last_seen_at: i64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RemovedDevice {
    pub user_id: String,
    pub device_id: String,
    pub removed_at: i64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Store {
    pub secret: String,
    pub users: Vec<UserRecord>,
    pub devices: Vec<DeviceRecord>,
    /// Devices removed from a user's list stay unbound until that device logs in
    /// again with the account password.
    #[serde(default)]
    pub removed_devices: Vec<RemovedDevice>,
}

#[derive(Clone, Debug)]
pub struct AuthedClient {
    pub user_id: String,
    pub device_id: String,
}

#[derive(Clone, Debug)]
pub struct ConnInfo {
    pub authed: Option<AuthedClient>,
    /// (role, room code) for pair-code rooms.
    pub room: Option<(String, String)>,
    pub tx: UnboundedSender<Message>,
    /// Timestamp of the last frame received from this connection (heartbeat).
    pub last_activity: i64,
}

#[derive(Clone, Debug)]
pub struct Room {
    pub code: String,
    pub host: u64,
    pub viewer: Option<u64>,
    pub expires_at: i64,
    pub accepted: bool,
    pub view_only: Option<bool>,
    pub host_token: String,
    pub viewer_token: String,
    pub relay_session_id: String,
}

#[derive(Clone, Debug)]
pub struct Session {
    pub id: String,
    pub user_id: String,
    pub host_conn: u64,
    pub viewer_conn: u64,
    pub host_device_id: String,
    pub viewer_device_id: String,
    pub control_allowed: bool,
    pub view_only: bool,
    pub created_at: i64,
}

#[derive(Clone, Debug)]
pub struct PendingRequest {
    pub request_id: String,
    pub user_id: String,
    pub from_conn: u64,
    pub from_device_id: String,
    pub to_conn: u64,
    pub to_device_id: String,
    pub view_only: bool,
    pub created_at: i64,
}

#[derive(Clone, Debug)]
pub struct RelayTicket {
    pub session_id: String,
    pub host_token: String,
    pub viewer_token: String,
}

pub struct RelayPeer {
    pub stream: tokio::net::TcpStream,
    pub inserted_at: Instant,
}

#[derive(Clone, Debug)]
pub struct Attempt {
    pub started_at: i64,
    pub count: u32,
}

pub struct Inner {
    pub config: ServerConfig,
    pub store: RwLock<Store>,
    pub admin_html: String,
    pub rooms: Mutex<HashMap<String, Room>>,
    pub conns: Mutex<HashMap<u64, ConnInfo>>,
    pub user_conns: Mutex<HashMap<String, HashSet<u64>>>,
    pub device_conns: Mutex<HashMap<String, HashSet<u64>>>,
    pub device_passwords: Mutex<HashMap<String, String>>,
    pub sessions: Mutex<HashMap<String, Session>>,
    pub socket_sessions: Mutex<HashMap<u64, String>>,
    pub pending: Mutex<HashMap<String, PendingRequest>>,
    pub relay_tickets: Mutex<HashMap<String, RelayTicket>>,
    pub relay_waiting: Mutex<HashMap<String, HashMap<String, RelayPeer>>>,
    pub join_attempts: Mutex<HashMap<String, Attempt>>,
    pub create_attempts: Mutex<HashMap<String, Attempt>>,
    pub auth_attempts: Mutex<HashMap<String, Attempt>>,
    pub next_conn: AtomicU64,
}

#[derive(Clone)]
pub struct AppState {
    pub inner: Arc<Inner>,
}

impl AppState {
    pub fn new(config: ServerConfig) -> Self {
        let admin_html = include_str!("admin.html").to_string();
        let store = load_store(&config.data_file);
        let inner = Inner {
            config,
            store: RwLock::new(store),
            admin_html,
            rooms: Mutex::new(HashMap::new()),
            conns: Mutex::new(HashMap::new()),
            user_conns: Mutex::new(HashMap::new()),
            device_conns: Mutex::new(HashMap::new()),
            device_passwords: Mutex::new(HashMap::new()),
            sessions: Mutex::new(HashMap::new()),
            socket_sessions: Mutex::new(HashMap::new()),
            pending: Mutex::new(HashMap::new()),
            relay_tickets: Mutex::new(HashMap::new()),
            relay_waiting: Mutex::new(HashMap::new()),
            join_attempts: Mutex::new(HashMap::new()),
            create_attempts: Mutex::new(HashMap::new()),
            auth_attempts: Mutex::new(HashMap::new()),
            next_conn: AtomicU64::new(1),
        };
        Self {
            inner: Arc::new(inner),
        }
    }
}

pub fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|value| value.as_millis() as i64)
        .unwrap_or(0)
}

pub fn random_hex(bytes: usize) -> String {
    let mut buffer = vec![0u8; bytes];
    rand::thread_rng().fill_bytes(&mut buffer);
    hex::encode(buffer)
}

pub fn load_store(data_file: &PathBuf) -> Store {
    if let Ok(text) = std::fs::read_to_string(data_file) {
        if let Ok(mut store) = serde_json::from_str::<Store>(&text) {
            if store.secret.is_empty() {
                store.secret = random_hex(32);
            }
            return store;
        }
    }
    let store = Store {
        secret: random_hex(32),
        users: Vec::new(),
        devices: Vec::new(),
        removed_devices: Vec::new(),
    };
    save_store_to(data_file, &store);
    store
}

pub fn save_store_to(data_file: &PathBuf, store: &Store) {
    if let Some(parent) = data_file.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    if let Ok(text) = serde_json::to_string_pretty(store) {
        let tmp = data_file.with_extension("json.tmp");
        if std::fs::write(&tmp, text).is_ok() {
            let _ = std::fs::rename(&tmp, data_file);
        }
    }
}

pub fn save_store(store: &Store) {
    let data_file = std::env::var("DATA_FILE")
        .map(PathBuf::from)
        .unwrap_or_else(|_| std::env::current_dir().unwrap_or_default().join("data").join("db.json"));
    save_store_to(&data_file, store);
}

pub fn save_state_store(state: &AppState) {
    let store = state.inner.store.read().unwrap().clone();
    save_store_to(&state.inner.config.data_file, &store);
}

pub fn mask_phone(phone: &str) -> String {
    if phone.len() >= 7 {
        format!("{}****{}", &phone[..3], &phone[phone.len() - 4..])
    } else {
        phone.to_string()
    }
}

/// RustDesk peer IDs are numeric (desktop IDs may have fewer than 9 digits,
/// Android IDs are 10 digits) or custom alphanumeric IDs such as `my-desk-01`.
/// Keep the account service in sync with what hbbs accepts instead of
/// requiring exactly 9 digits.
pub fn is_valid_device_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 64
        && id
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || ch == '-' || ch == '_')
}

pub fn is_valid_phone(phone: &str) -> bool {
    phone.len() == 11
        && phone.chars().enumerate().all(|(index, ch)| {
            if index == 0 {
                ch == '1'
            } else {
                ch.is_ascii_digit()
            }
        })
}

pub fn hash_password(password: &str, salt: &str) -> String {
    // Matches Node's crypto.scryptSync(password, saltString, 64) with default
    // N=16384, r=8, p=1, so existing db.json password hashes stay valid.
    let params = scrypt::Params::new(14, 8, 1, 64).expect("valid scrypt parameters");
    let mut output = [0u8; 64];
    let _ = scrypt::scrypt(password.as_bytes(), salt.as_bytes(), &params, &mut output);
    hex::encode(output)
}

pub fn secret_equals(left: &str, right: &str) -> bool {
    let left = left.as_bytes();
    let right = right.as_bytes();
    left.len() == right.len() && bool::from(left.ct_eq(right))
}

pub fn password_matches(password: &str, salt: &str, expected_hash: &str) -> bool {
    let actual = hash_password(password, salt);
    secret_equals(&actual, expected_hash)
}

pub fn sign_token(secret: &str, payload: &Value) -> String {
    let body = URL_SAFE_NO_PAD.encode(serde_json::to_vec(payload).unwrap_or_default());
    let mut mac = HmacSha256::new_from_slice(secret.as_bytes()).expect("hmac accepts any key size");
    mac.update(body.as_bytes());
    let signature = URL_SAFE_NO_PAD.encode(mac.finalize().into_bytes());
    format!("{body}.{signature}")
}

pub fn verify_token(secret: &str, token: &str) -> Option<Value> {
    let (body, signature) = token.split_once('.')?;
    let signature_bytes = URL_SAFE_NO_PAD.decode(signature).ok()?;
    let mut mac = HmacSha256::new_from_slice(secret.as_bytes()).ok()?;
    mac.update(body.as_bytes());
    mac.verify_slice(&signature_bytes).ok()?;
    let payload: Value = serde_json::from_slice(&URL_SAFE_NO_PAD.decode(body).ok()?).ok()?;
    let exp = payload.get("exp")?.as_i64()?;
    if exp <= now_ms() {
        return None;
    }
    Some(payload)
}

pub fn issue_user_token(secret: &str, user_id: &str) -> String {
    let payload = json!({ "uid": user_id, "exp": now_ms() + USER_TOKEN_LIFETIME_MS });
    sign_token(secret, &payload)
}

pub fn issue_admin_token(secret: &str) -> String {
    let payload = json!({ "admin": true, "exp": now_ms() + ADMIN_TOKEN_LIFETIME_MS });
    sign_token(secret, &payload)
}

pub fn user_public(user: &UserRecord) -> Value {
    json!({
        "id": user.id,
        "phone": user.phone,
        "nickname": user.nickname,
        "createdAt": user.created_at,
        "lastLoginAt": user.last_login_at,
    })
}

pub fn allow_attempt(
    map: &Mutex<HashMap<String, Attempt>>,
    address: &str,
    max_attempts: u32,
) -> bool {
    let now = now_ms();
    let mut guard = map.lock().unwrap();
    let entry = guard.entry(address.to_string()).or_insert(Attempt {
        started_at: now,
        count: 0,
    });
    if now - entry.started_at >= JOIN_WINDOW_MS {
        entry.started_at = now;
        entry.count = 0;
    }
    if entry.count >= max_attempts {
        return false;
    }
    entry.count += 1;
    true
}

impl AppState {
    pub fn end_session(&self, session_id: &str, viewer_left: bool) {
        let session = {
            let mut sessions = self.inner.sessions.lock().unwrap();
            sessions.remove(session_id)
        };
        let Some(session) = session else {
            return;
        };
        {
            let mut socket_sessions = self.inner.socket_sessions.lock().unwrap();
            if socket_sessions.get(&session.host_conn) == Some(&session.id) {
                socket_sessions.remove(&session.host_conn);
            }
            if socket_sessions.get(&session.viewer_conn) == Some(&session.id) {
                socket_sessions.remove(&session.viewer_conn);
            }
        }
        if viewer_left {
            self.send_to(session.host_conn, &json!({ "type": "viewer:left" }));
        } else {
            self.send_to(session.viewer_conn, &json!({ "type": "host:closed" }));
        }
        self.inner.relay_tickets.lock().unwrap().remove(session_id);
        self.inner.relay_waiting.lock().unwrap().remove(session_id);
    }

    pub fn session_for_conn(&self, conn_id: u64) -> Option<Session> {
        let socket_sessions = self.inner.socket_sessions.lock().unwrap();
        let session_id = socket_sessions.get(&conn_id)?;
        let sessions = self.inner.sessions.lock().unwrap();
        sessions.get(session_id).cloned()
    }

    pub fn send_to(&self, conn_id: u64, message: &Value) {
        let tx = {
            let conns = self.inner.conns.lock().unwrap();
            conns.get(&conn_id).map(|conn| conn.tx.clone())
        };
        if let Some(tx) = tx {
            let _ = tx.send(Message::Text(message.to_string()));
        }
    }

    pub fn send_error(&self, conn_id: u64, message: &str) {
        self.send_to(conn_id, &json!({ "type": "error", "message": message }));
    }

    pub fn relay_info(&self, host_header: &str) -> Value {
        let host = if !self.inner.config.relay_public_host.is_empty() {
            self.inner.config.relay_public_host.clone()
        } else if !host_header.is_empty() {
            host_header.to_string()
        } else {
            "127.0.0.1".to_string()
        };
        json!({ "host": host, "port": self.inner.config.relay_port })
    }
}

impl Inner {
    pub fn is_device_online(&self, user_id: &str, device_id: &str) -> bool {
        let key = format!("{user_id}:{device_id}");
        let guard = self.device_conns.lock().unwrap();
        guard
            .get(&key)
            .map(|set| !set.is_empty())
            .unwrap_or(false)
    }

    pub fn set_device_password(&self, user_id: &str, device_id: &str, password: &str) {
        let key = format!("{user_id}:{device_id}");
        let mut guard = self.device_passwords.lock().unwrap();
        if password.is_empty() {
            guard.remove(&key);
        } else {
            guard.insert(key, password.to_string());
        }
    }

    pub fn device_password(&self, user_id: &str, device_id: &str) -> Option<String> {
        let key = format!("{user_id}:{device_id}");
        self.device_passwords.lock().unwrap().get(&key).cloned()
    }

    pub fn remove_device_password(&self, user_id: &str, device_id: &str) {
        let key = format!("{user_id}:{device_id}");
        self.device_passwords.lock().unwrap().remove(&key);
    }

    pub fn user_by_id(&self, user_id: &str) -> Option<UserRecord> {
        let store = self.store.read().unwrap();
        store.users.iter().find(|user| user.id == user_id).cloned()
    }

    pub fn list_devices(&self, user_id: &str) -> Vec<Value> {
        let store = self.store.read().unwrap();
        let mut devices: Vec<&DeviceRecord> = store
            .devices
            .iter()
            .filter(|device| device.user_id == user_id)
            .collect();
        devices.sort_by(|a, b| b.last_seen_at.cmp(&a.last_seen_at));
        devices
            .into_iter()
            .map(|device| {
                json!({
                    "id": device.id,
                    "name": device.name,
                    "platform": device.platform,
                    "online": self.is_device_online(&device.user_id, &device.id),
                    "lastSeenAt": device.last_seen_at,
                })
            })
            .collect()
    }

    pub fn device_name(&self, user_id: &str, device_id: &str) -> String {
        let store = self.store.read().unwrap();
        store
            .devices
            .iter()
            .find(|device| device.user_id == user_id && device.id == device_id)
            .map(|device| device.name.clone())
            .unwrap_or_else(|| "设备".to_string())
    }

    pub fn broadcast_devices(&self, user_id: &str) {
        let devices = self.list_devices(user_id);
        let conn_ids: Vec<u64> = {
            let guard = self.user_conns.lock().unwrap();
            guard
                .get(user_id)
                .map(|set| set.iter().copied().collect())
                .unwrap_or_default()
        };
        let message = json!({ "type": "devices:update", "devices": devices });
        let conns = self.conns.lock().unwrap();
        for conn_id in conn_ids {
            if let Some(conn) = conns.get(&conn_id) {
                let _ = conn.tx.send(Message::Text(message.to_string()));
            }
        }
    }
}
