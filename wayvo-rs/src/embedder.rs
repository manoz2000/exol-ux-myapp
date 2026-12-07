//! Embedder — Candle-backed nomic-embed-text-v1.5.
//!
//! Parity with core's TS `local-embedder.ts`: same model id, same mean-pool +
//! L2 normalize, 768 dims, f32. See the parity test in `tests/parity.rs`.

use anyhow::{Context, Result, anyhow};
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::models::nomic_bert::{self, Config, NomicBertModel};
use std::path::Path;
use std::sync::Arc;
use tokenizers::{PaddingParams, PaddingStrategy, Tokenizer};
use tokio::sync::Semaphore;

pub const EMBEDDING_DIMENSION: usize = 768;
pub const MAX_TOKENS: usize = 8192;

pub struct Embedder {
    model: NomicBertModel,
    tokenizer: Tokenizer,
    device: Device,
}

impl Embedder {
    /// Load model + tokenizer from `model_dir`. Expects:
    ///   {model_dir}/config.json
    ///   {model_dir}/tokenizer.json
    ///   {model_dir}/model.safetensors
    pub fn load(model_dir: &Path) -> Result<Self> {
        let config_path = model_dir.join("config.json");
        let tokenizer_path = model_dir.join("tokenizer.json");
        let weights_path = model_dir.join("model.safetensors");

        let config_raw = std::fs::read_to_string(&config_path)
            .with_context(|| format!("read {}", config_path.display()))?;
        let config: Config =
            serde_json::from_str(&config_raw).context("parse model config.json")?;

        let mut tokenizer = Tokenizer::from_file(&tokenizer_path)
            .map_err(|e| anyhow!("load tokenizer.json: {e}"))?;

        // BatchLongest padding so `run_batch_blocking` can handle either a
        // 1-element batch (the `/embed` path) or, in the future, larger batches
        // if a GPU deployment makes batching the fast path again.
        if let Some(pp) = tokenizer.get_padding_mut() {
            pp.strategy = PaddingStrategy::BatchLongest;
        } else {
            tokenizer.with_padding(Some(PaddingParams {
                strategy: PaddingStrategy::BatchLongest,
                ..Default::default()
            }));
        }

        let device = Device::Cpu;
        let vb = unsafe {
            VarBuilder::from_mmaped_safetensors(&[&weights_path], DType::F32, &device)
                .context("load safetensors")?
        };
        let model = NomicBertModel::load(vb, &config).context("NomicBertModel::load")?;

        tracing::info!(
            model_dir = %model_dir.display(),
            dim = EMBEDDING_DIMENSION,
            "embedder loaded"
        );

        Ok(Self {
            model,
            tokenizer,
            device,
        })
    }

    /// Embed a single string. Uses `tokio::task::spawn_blocking` so multiple
    /// concurrent calls actually run in parallel on the blocking thread pool
    /// (block_in_place would serialize when called from inside `futures::stream::buffered`).
    /// The semaphore caps how many forward passes can be in flight at once.
    pub async fn embed(self: Arc<Self>, text: String, sem: Arc<Semaphore>) -> Result<Vec<f32>> {
        let permit = sem.acquire_owned().await?;
        let result = tokio::task::spawn_blocking(move || self.run_batch_blocking(&[text]))
            .await
            .context("embed spawn_blocking join")?;
        drop(permit);
        let mut batch = result?;
        batch.pop().ok_or_else(|| anyhow!("empty embedding result"))
    }

    fn run_batch_blocking(&self, texts: &[String]) -> Result<Vec<Vec<f32>>> {
        let owned: Vec<String> = texts.to_vec();
        let encodings = self
            .tokenizer
            .encode_batch(owned, true)
            .map_err(|e| anyhow!("tokenize: {e}"))?;

        // Reject anything past MAX_TOKENS — guards against pathological inputs.
        for enc in &encodings {
            if enc.get_ids().len() > MAX_TOKENS {
                return Err(anyhow!(
                    "input exceeds max tokens ({} > {})",
                    enc.get_ids().len(),
                    MAX_TOKENS
                ));
            }
        }

        let token_ids: Vec<Tensor> = encodings
            .iter()
            .map(|t| Tensor::new(t.get_ids(), &self.device))
            .collect::<candle_core::Result<_>>()?;
        let attention_mask: Vec<Tensor> = encodings
            .iter()
            .map(|t| Tensor::new(t.get_attention_mask(), &self.device))
            .collect::<candle_core::Result<_>>()?;

        let token_ids = Tensor::stack(&token_ids, 0)?;
        let attention_mask = Tensor::stack(&attention_mask, 0)?;

        let hidden_states = self
            .model
            .forward(&token_ids, None, Some(&attention_mask))?;
        let pooled = nomic_bert::mean_pooling(&hidden_states, &attention_mask)?;
        let normalized = nomic_bert::l2_normalize(&pooled)?;

        let n = encodings.len();
        let mut out: Vec<Vec<f32>> = Vec::with_capacity(n);
        for i in 0..n {
            let row = normalized.get(i)?;
            let v: Vec<f32> = row.to_vec1()?;
            if v.len() != EMBEDDING_DIMENSION {
                return Err(anyhow!(
                    "unexpected embedding dim: {} (expected {})",
                    v.len(),
                    EMBEDDING_DIMENSION
                ));
            }
            out.push(v);
        }
        Ok(out)
    }
}
