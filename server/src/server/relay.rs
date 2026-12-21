use std::net::SocketAddr;
use std::time::{Duration, Instant};

use anyhow::{bail, Context};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::time::timeout;

use super::state::{AppState, RelayPeer};

pub async fn bind_relay(state: &AppState) -> anyhow::Result<TcpListener> {
    let address = format!("{}:{}", state.inner.config.host, state.inner.config.relay_port);
    TcpListener::bind(&address)
        .await
        .with_context(|| format!("failed to bind TCP relay on {address}"))
}

pub async fn run_relay_listener(state: AppState, listener: TcpListener) {
    loop {
        match listener.accept().await {
            Ok((stream, _addr)) => {
                let state = state.clone();
                tokio::spawn(async move {
                    if let Err(error) = handle_relay_connection(stream, state).await {
                        eprintln!("[relay] {error}");
                    }
                });
            }
            Err(error) => {
                eprintln!("[relay] accept failed: {error}");
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        }
    }
}

async fn handle_relay_connection(mut stream: TcpStream, state: AppState) -> anyhow::Result<()> {
    let _ = stream.set_nodelay(true);
    let line = timeout(Duration::from_secs(5), read_line(&mut stream))
        .await
        .context("relay handshake timed out")??;
    let parts: Vec<&str> = line.split_whitespace().collect();
    if parts.len() != 4 || parts[0] != "CCC1" {
        bail!("bad relay handshake");
    }
    let session_id = parts[1];
    let role = parts[2];
    let token = parts[3];
    if role != "host" && role != "viewer" {
        bail!("bad relay role");
    }
    let valid = {
        let tickets = state.inner.relay_tickets.lock().unwrap();
        tickets
            .get(session_id)
            .map(|ticket| match role {
                "host" => super::state::secret_equals(&ticket.host_token, token),
                _ => super::state::secret_equals(&ticket.viewer_token, token),
            })
            .unwrap_or(false)
    };
    if !valid {
        bail!("invalid relay ticket");
    }

    let other_role = if role == "host" { "viewer" } else { "host" };
    let peer = {
        let mut waiting = state.inner.relay_waiting.lock().unwrap();
        let entry = waiting.entry(session_id.to_string()).or_default();
        entry.remove(other_role)
    };

    if let Some(peer) = peer {
        let mut first = peer.stream;
        let mut second = stream;
        let _ = tokio::io::copy_bidirectional(&mut first, &mut second).await;
        state
            .inner
            .relay_tickets
            .lock()
            .unwrap()
            .remove(session_id);
        state
            .inner
            .relay_waiting
            .lock()
            .unwrap()
            .remove(session_id);
    } else {
        let mut waiting = state.inner.relay_waiting.lock().unwrap();
        let entry = waiting.entry(session_id.to_string()).or_default();
        entry.insert(
            role.to_string(),
            RelayPeer {
                stream,
                inserted_at: Instant::now(),
            },
        );
    }
    Ok(())
}

async fn read_line(stream: &mut TcpStream) -> anyhow::Result<String> {
    let mut line = Vec::with_capacity(96);
    loop {
        let byte = stream.read_u8().await.context("relay read failed")?;
        if byte == b'\n' {
            break;
        }
        if byte != b'\r' {
            line.push(byte);
        }
        if line.len() > 300 {
            bail!("relay handshake too long");
        }
    }
    String::from_utf8(line).context("relay handshake is not UTF-8")
}

#[allow(dead_code)]
pub async fn connect_relay(
    relay: &str,
    port: u16,
    session_id: &str,
    role: &str,
    token: &str,
) -> anyhow::Result<TcpStream> {
    let address: SocketAddr = tokio::net::lookup_host((relay, port))
        .await
        .context("relay host lookup failed")?
        .next()
        .context("relay host has no address")?;
    let mut stream = timeout(Duration::from_secs(8), TcpStream::connect(address))
        .await
        .context("relay connect timed out")?
        .context("relay connect failed")?;
    let _ = stream.set_nodelay(true);
    let handshake = format!("CCC1 {session_id} {role} {token}\n");
    stream
        .write_all(handshake.as_bytes())
        .await
        .context("relay handshake write failed")?;
    Ok(stream)
}
