pub mod http;
pub mod relay;
pub mod state;
pub mod ws;

use std::net::SocketAddr;

use anyhow::Context;
use axum::routing::{delete, get, post};
use axum::Router;
use tower_http::cors::CorsLayer;

pub use state::{AppState, ServerConfig};

/// Runs the signaling HTTP/WebSocket service and the TCP relay on the same
/// Tokio runtime. Both ports are bound before this function starts serving.
pub async fn run_server(config: ServerConfig) -> anyhow::Result<()> {
    let bind_address = format!("{}:{}", config.host, config.port);
    let listener = tokio::net::TcpListener::bind(&bind_address)
        .await
        .with_context(|| format!("failed to bind signaling service on {bind_address}"))?;
    let state = AppState::new(config);
    let relay_listener = relay::bind_relay(&state).await?;
    eprintln!(
        "[ccc-server] signaling on ws://{}:{} , relay on tcp://{}:{}",
        state.inner.config.host,
        state.inner.config.port,
        state.inner.config.host,
        state.inner.config.relay_port
    );
    tokio::spawn(relay::run_relay_listener(state.clone(), relay_listener));
    tokio::spawn(ws::maintenance_loop(state.clone()));

    let app = Router::new()
        .route("/", get(ws::root_handler))
        .route("/health", get(http::health))
        .route("/admin", get(http::admin_page))
        .route("/admin/", get(http::admin_page))
        .route("/updates/:file", get(http::update_file))
        .route("/api/auth/register", post(http::api_register))
        .route("/api/auth/login", post(http::api_login))
        .route("/api/me", get(http::api_me))
        .route("/api/devices", get(http::api_devices))
        .route(
            "/api/devices/:id/connect-password",
            get(http::api_device_connect_password),
        )
        .route("/api/admin/login", post(http::api_admin_login))
        .route("/api/admin/overview", get(http::api_admin_overview))
        .route("/api/admin/users/:id", delete(http::api_admin_delete_user))
        .route(
            "/api/admin/rustdesk/overview",
            get(http::api_admin_rustdesk_overview),
        )
        .route(
            "/api/admin/rustdesk/peers/:id/kick",
            post(http::api_admin_rustdesk_kick),
        )
        .route(
            "/api/admin/rustdesk/peers/:id/block",
            post(http::api_admin_rustdesk_block).delete(http::api_admin_rustdesk_unblock),
        )
        .route(
            "/api/admin/rustdesk/peers/:id",
            delete(http::api_admin_rustdesk_delete_device),
        )
        .route(
            "/api/admin/rustdesk/config",
            post(http::api_admin_rustdesk_config),
        )
        .route(
            "/api/admin/rustdesk/blocklist",
            post(http::api_admin_rustdesk_blocklist),
        )
        .route(
            "/api/admin/rustdesk/blacklist",
            post(http::api_admin_rustdesk_blacklist),
        )
        .route("/ws", get(ws::ws_handler))
        .layer(CorsLayer::permissive())
        .with_state(state);

    axum::serve(
        listener,
        app.into_make_service_with_connect_info::<SocketAddr>(),
    )
    .await
    .context("signaling server stopped unexpectedly")
}

pub async fn run_from_env() -> anyhow::Result<()> {
    run_server(ServerConfig::from_env()).await
}
