mod server;

#[tokio::main]
async fn main() {
    if let Err(error) = server::run_from_env().await {
        eprintln!("[ccc-server] fatal: {error:#}");
        std::process::exit(1);
    }
}
