use anyhow::{Result, anyhow};
use std::collections::HashSet;
use std::env;

use crate::storage::StorageProvider;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Module {
    Embed,
    Utils,
}

impl Module {
    fn parse(s: &str) -> Result<Self> {
        match s.trim().to_ascii_lowercase().as_str() {
            "embed" => Ok(Module::Embed),
            "utils" => Ok(Module::Utils),
            other => Err(anyhow!("unknown module: {other}")),
        }
    }
}

#[derive(Debug, Clone)]
pub struct Config {
    pub bind_addr: String,
    pub modules: HashSet<Module>,
    pub token: String,
    pub model_dir: String,
    /// `WAYVO_STORAGE_PROVIDER` (only `gcs`, the default). Must match core's.
    /// `kb_bucket` holds the GCS bucket name.
    pub storage_provider: StorageProvider,
    pub kb_bucket: String,
    pub embed_concurrency: usize,
}

impl Config {
    pub fn from_env() -> Result<Self> {
        let bind_addr = env::var("WAYVO_RS_BIND").unwrap_or_else(|_| "0.0.0.0:8787".to_string());

        let modules_raw =
            env::var("WAYVO_RS_MODULES").unwrap_or_else(|_| "embed,utils".to_string());
        if modules_raw.trim().is_empty() {
            return Err(anyhow!(
                "WAYVO_RS_MODULES is required (e.g. 'embed' or 'embed,utils')"
            ));
        }
        let modules: HashSet<Module> = modules_raw
            .split(',')
            .map(Module::parse)
            .collect::<Result<_>>()?;

        let token =
            env::var("WAYVO_RS_TOKEN").map_err(|_| anyhow!("WAYVO_RS_TOKEN is required"))?;
        if token.is_empty() {
            return Err(anyhow!("WAYVO_RS_TOKEN must not be empty"));
        }

        let model_dir = env::var("WAYVO_RS_MODEL_DIR").unwrap_or_else(|_| "./model".to_string());

        let storage_provider = match env::var("WAYVO_STORAGE_PROVIDER") {
            Ok(s) if !s.trim().is_empty() => StorageProvider::parse(&s)?,
            _ => StorageProvider::Gcs,
        };

        let kb_bucket = match env::var("KB_BUCKET") {
            Ok(b) if !b.is_empty() => b,
            _ => {
                if modules.contains(&Module::Embed) {
                    return Err(anyhow!(
                        "KB_BUCKET is required when the embed module is enabled"
                    ));
                }
                String::new()
            }
        };

        let embed_concurrency = env::var("WAYVO_RS_EMBED_CONCURRENCY")
            .ok()
            .and_then(|s| s.parse().ok())
            .unwrap_or_else(num_cpus_or_one);

        Ok(Self {
            bind_addr,
            modules,
            token,
            model_dir,
            storage_provider,
            kb_bucket,
            embed_concurrency,
        })
    }

    pub fn embed_enabled(&self) -> bool {
        self.modules.contains(&Module::Embed)
    }

    pub fn utils_enabled(&self) -> bool {
        self.modules.contains(&Module::Utils)
    }
}

fn num_cpus_or_one() -> usize {
    std::thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(1)
}
