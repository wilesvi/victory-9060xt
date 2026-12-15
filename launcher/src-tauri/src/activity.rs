// SPDX-License-Identifier: GPL-3.0-or-later
//! Build Library source: the actiVIty tracker (https://activity.wtf), which
//! scores community builds of this title from published fair-test runs.
//!
//! The scan fetches their two public JSON endpoints and re-runs their
//! estimator's published formula (see [`estimate_avg`]) for this PC, so the
//! Build Library ranks builds by the FPS they promise on this rig instead of
//! listing one repo's releases. Data and method are theirs; this only reads.

use crate::advice::PcInfo;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

const OVERVIEW_URL: &str = "https://activity.wtf/api/overview";
const ESTIMATOR_URL: &str = "https://activity.wtf/api/estimator";
const ACTIVITY_BASE: &str = "https://activity.wtf/builds";
/// The repo whose release zips the installer's own flow (`install_release`)
/// understands; its build gets an Install button, the rest link out.
const BOGDY_REPO_KEY: &str = "github.com/ByBogdy/victory-bogdy";
// The estimator's entry-level-card ratio (its `entry(gpu)/entry(0.5)` term),
// calibrated against the site's own published projections on 2026-12-15:
// VIctory Bogdy on an RX 9060 XT (26.2-43.7 FPS) and vodka on an RTX 4070
// (28.8-47.9 FPS) both reproduce only with this factor, their GPU/CPU/vendor
// factors matching the formula exactly. The test card's own factor is 0.5.
const ENTRY_RATIO: f64 = 1.242;

// --- actiVIty payloads (only the fields the Library shows) ---

#[derive(Deserialize, Default)]
#[serde(default)]
struct Overview {
    builds: Vec<Build>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct Build {
    id: String,
    name: String,
    rank: Option<i64>,
    score: Option<Score>,
    #[serde(rename = "reportedScore")]
    reported_score: Option<f64>,
    vendors: Vec<String>,
    os: String,
    status: String,
    verified: bool,
    #[serde(rename = "removedAt")]
    removed_at: Option<String>,
    #[serde(rename = "releasesUrl")]
    releases_url: Option<String>,
    repo: Option<Repo>,
    #[serde(rename = "consoleFps")]
    console_fps: Vec<ConsoleFps>,
    summary: Option<String>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct Score {
    value: Option<f64>,
    confidence: Option<String>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct Repo {
    key: Option<String>,
    #[serde(rename = "webUrl")]
    web_url: Option<String>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct ConsoleFps {
    console: String,
    fps: f64,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct Estimator {
    gpus: Vec<EstGpu>,
    cpus: Vec<EstCpu>,
    #[serde(rename = "buildBaselines")]
    build_baselines: BTreeMap<String, Baseline>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct EstGpu {
    id: String,
    name: String,
    vendor: String,
    perf: f64,
    #[serde(rename = "defaultVram")]
    default_vram: f64,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct EstCpu {
    id: String,
    name: String,
    perf: f64,
}

#[derive(Deserialize, Default, Clone)]
#[serde(default)]
struct Baseline {
    avg: f64,
    #[serde(rename = "gpuPerf")]
    gpu_perf: f64,
    #[serde(rename = "cpuPerf")]
    cpu_perf: f64,
    #[serde(rename = "cpuW")]
    cpu_w: f64,
    #[serde(rename = "gpuW")]
    gpu_w: f64,
    #[serde(rename = "vramNeed")]
    vram_need: f64,
    #[serde(rename = "ramNeed")]
    ram_need: f64,
    #[serde(rename = "amdPenalty")]
    amd_penalty: f64,
    #[serde(rename = "nvPenalty")]
    nv_penalty: f64,
    basis: Option<String>,
}

// --- what the Build Library renders ---

#[derive(Serialize)]
pub struct ActivityBuild {
    pub id: String,
    pub name: String,
    pub rank: Option<i64>,
    pub score_value: Option<f64>,
    pub confidence: Option<String>,
    pub old_score: Option<f64>,
    pub vendors: Vec<String>,
    pub os: String,
    pub status: String,
    pub verified: bool,
    /// Estimated average FPS on this PC (Series S profile, ray tracing at its
    /// lowest: the fair test's own conditions). `None`: no data to project from.
    pub est_avg: Option<f64>,
    pub est_low: Option<f64>,
    pub est_high: Option<f64>,
    /// Where the baseline came from: "ours"/"tester" fair run, "old" scaled
    /// report, or "estimated" (derived from the build's RTX 4070 figure).
    pub est_basis: Option<String>,
    /// Runs on this PC at all: AMD-capable, Windows, not retired.
    pub compatible: bool,
    /// The Bogdy build: installable through the launcher's own release flow.
    pub bogdy: bool,
    pub author: Option<String>,
    pub summary: Option<String>,
    pub repo_url: Option<String>,
    pub releases_url: Option<String>,
    pub activity_url: String,
}

#[derive(Serialize)]
pub struct ActivityScan {
    /// The estimator's name for this PC's card/CPU (the PC's own when unmatched).
    pub gpu_name: String,
    pub cpu_name: String,
    pub ram_gb: u64,
    pub builds: Vec<ActivityBuild>,
}

/// actiVIty's estimator, as published in its API (`formula.modelPath`):
/// `base.avg * (gpu.perf/base.gpuPerf)^gpuW * entryRatio * cpuAdj * ram *
/// vram * vendor`, clamped to the fair test's 1..60. Their range is ±25%.
fn estimate_avg(base: &Baseline, gpu: &EstGpu, cpu: &EstCpu, ram_gb: f64) -> f64 {
    let gpu_perf = if base.gpu_perf > 0.0 { base.gpu_perf } else { 0.5 };
    let cpu_perf = if base.cpu_perf > 0.0 { base.cpu_perf } else { 0.96 };
    let gpu_f = (gpu.perf / gpu_perf).powf(base.gpu_w);
    let cpu_f = (cpu.perf / cpu_perf).powf(base.cpu_w);
    let vendor = if gpu.vendor == "amd" { base.amd_penalty } else { base.nv_penalty };
    let ram_f = if base.ram_need > 0.0 && ram_gb < base.ram_need { (ram_gb / base.ram_need).max(0.1) } else { 1.0 };
    let vram_f = if base.vram_need > 0.0 && gpu.default_vram < base.vram_need { (gpu.default_vram / base.vram_need).max(0.1) } else { 1.0 };
    (base.avg * gpu_f * ENTRY_RATIO * cpu_f * vendor * ram_f * vram_f).clamp(1.0, 60.0)
}

/// A baseline for a build actiVIty has no fair run of yet, derived from its
/// published Series S figure (converted to an RTX 4070) the same way the
/// site's estimator starts such builds from an estimate.
fn derived_baseline(build: &Build) -> Option<Baseline> {
    let s = build.console_fps.iter().find(|c| c.console == "series-s")?;
    if s.fps <= 0.0 {
        return None;
    }
    // Undo the 4070 conversion: perf 1.04 against the 0.5 test card.
    let avg = s.fps / ((1.04f64 / 0.5).powf(0.42) * ENTRY_RATIO);
    Some(Baseline {
        avg,
        gpu_perf: 0.5,
        cpu_perf: 0.96,
        cpu_w: 0.58,
        gpu_w: 0.42,
        vram_need: 7.0,
        ram_need: 16.0,
        amd_penalty: 1.0,
        nv_penalty: 1.0,
        basis: Some("estimated".into()),
    })
}

fn tokens(s: &str) -> Vec<String> {
    s.to_lowercase()
        .split(|c: char| !c.is_ascii_alphanumeric())
        .filter(|t| t.len() >= 2)
        .map(str::to_string)
        .collect()
}

/// Best token-overlap match for the PC's own hardware string among the
/// estimator's entries (e.g. a DXGI description against "AMD RX 9060 XT", a
/// registry CPU name against "AMD Ryzen 5 7500F / 7600X"). A distinctive
/// digit-bearing token (9060, 7600x) must be shared to count.
fn match_entry<'a>(probe: &str, entries: impl Iterator<Item = &'a str>) -> Option<usize> {
    let probe_tokens = tokens(probe);
    let mut best: Option<(i32, usize)> = None;
    for (i, name) in entries.enumerate() {
        let mut score = 0i32;
        let mut distinctive = false;
        for t in tokens(name) {
            if probe_tokens.contains(&t) {
                if t.chars().any(|c| c.is_ascii_digit()) {
                    distinctive = true;
                    score += 3;
                } else {
                    score += 1;
                }
            }
        }
        if distinctive && best.is_none_or(|(b, _)| score > b) {
            best = Some((score, i));
        }
    }
    best.map(|(_, i)| i)
}

/// A build-id slug, as after the `act:` link prefix.
pub fn valid_slug(s: &str) -> bool {
    !s.is_empty() && s.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
}

/// Only plain public https links may be handed to the opener (after `ext:`):
/// no credentials, no whitespace, a dotted non-localhost host.
pub fn safe_https_url(u: &str) -> bool {
    let Some(rest) = u.strip_prefix("https://") else { return false };
    if rest.contains('@') || rest.chars().any(char::is_whitespace) {
        return false;
    }
    let host = rest.split('/').next().unwrap_or("");
    host.contains('.') && !host.eq_ignore_ascii_case("localhost") && !host.starts_with('[')
}

fn public_url(u: &Option<String>) -> Option<String> {
    u.as_ref().filter(|s| safe_https_url(s)).cloned()
}

async fn fetch_json<T: serde::de::DeserializeOwned>(client: &reqwest::Client, url: &str) -> Result<T, String> {
    let resp = client.get(url).send().await.map_err(|e| e.to_string())?.error_for_status().map_err(|e| e.to_string())?;
    let text = resp.text().await.map_err(|e| e.to_string())?;
    serde_json::from_str(&text).map_err(|e| e.to_string())
}

/// Fetches both actiVIty endpoints and projects every build onto this PC,
/// best first: compatible builds by estimated FPS, the rest by score.
pub async fn scan(pc: &PcInfo) -> Result<ActivityScan, String> {
    let client = reqwest::Client::builder()
        .https_only(true)
        .user_agent("VIctory-9060XT-Launcher")
        .timeout(std::time::Duration::from_secs(30))
        .build()
        .map_err(|e| e.to_string())?;
    let overview: Overview = fetch_json(&client, OVERVIEW_URL).await?;
    let estimator: Estimator = fetch_json(&client, ESTIMATOR_URL).await?;

    let gpu_idx = match_entry(&pc.gpu, estimator.gpus.iter().map(|g| g.name.as_str()));
    let cpu_idx = match_entry(&pc.cpu, estimator.cpus.iter().map(|c| c.name.as_str()));
    let ram_gb = (pc.ram_mb / 1024).max(1);
    let gpu_name = gpu_idx.map_or_else(|| pc.gpu.clone(), |i| estimator.gpus[i].name.clone());
    let cpu_name = cpu_idx.map_or_else(|| pc.cpu.clone(), |i| estimator.cpus[i].name.clone());

    let mut builds: Vec<ActivityBuild> = Vec::with_capacity(overview.builds.len());
    for b in &overview.builds {
        let baseline = estimator.build_baselines.get(&b.id).cloned().or_else(|| derived_baseline(b));
        let est = match (&baseline, gpu_idx, cpu_idx) {
            (Some(base), Some(gi), Some(ci)) => {
                let avg = estimate_avg(base, &estimator.gpus[gi], &estimator.cpus[ci], ram_gb as f64);
                Some((avg, (avg * 0.75).max(1.0), (avg * 1.25).min(60.0), base.basis.clone()))
            }
            _ => None,
        };
        let (est_avg, est_low, est_high, est_basis) = match est {
            Some((a, l, h, basis)) => (Some(a), Some(l), Some(h), basis),
            None => (None, None, None, None),
        };
        let compatible = b.removed_at.is_none()
            && b.os.eq_ignore_ascii_case("windows")
            && b.vendors.iter().any(|v| v.eq_ignore_ascii_case("amd"));
        builds.push(ActivityBuild {
            activity_url: format!("{ACTIVITY_BASE}/{}", b.id),
            id: b.id.clone(),
            name: b.name.clone(),
            rank: b.rank,
            score_value: b.score.as_ref().and_then(|s| s.value),
            confidence: b.score.as_ref().and_then(|s| s.confidence.clone()),
            old_score: b.reported_score,
            vendors: b.vendors.clone(),
            os: b.os.clone(),
            status: b.status.clone(),
            verified: b.verified,
            est_avg,
            est_low,
            est_high,
            est_basis,
            compatible,
            bogdy: b.repo.as_ref().and_then(|r| r.key.as_ref()).is_some_and(|k| k == BOGDY_REPO_KEY),
            author: None,
            summary: b.summary.clone(),
            repo_url: b.repo.as_ref().and_then(|r| public_url(&r.web_url)),
            releases_url: public_url(&b.releases_url),
        });
    }
    builds.sort_by(|a, b| {
        b.compatible
            .cmp(&a.compatible)
            .then_with(|| b.est_avg.partial_cmp(&a.est_avg).unwrap_or(std::cmp::Ordering::Equal))
            .then_with(|| b.score_value.partial_cmp(&a.score_value).unwrap_or(std::cmp::Ordering::Equal))
            .then_with(|| a.rank.unwrap_or(i64::MAX).cmp(&b.rank.unwrap_or(i64::MAX)))
    });
    Ok(ActivityScan { gpu_name, cpu_name, ram_gb, builds })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn gpu(perf: f64, vendor: &str) -> EstGpu {
        EstGpu { id: String::new(), name: String::new(), vendor: vendor.into(), perf, default_vram: 16.0 }
    }
    fn cpu(perf: f64) -> EstCpu {
        EstCpu { id: String::new(), name: String::new(), perf }
    }
    fn base() -> Baseline {
        Baseline { avg: 22.7, gpu_perf: 0.5, cpu_perf: 0.96, cpu_w: 0.58, gpu_w: 0.42, vram_need: 6.9, ram_need: 16.0, amd_penalty: 0.92, nv_penalty: 1.0, basis: None }
    }

    #[test]
    fn estimator_reproduces_the_sites_published_projections() {
        // vodka on an RTX 4070 (site default view): 28.8-47.9 FPS.
        let avg = estimate_avg(&base(), &gpu(1.04, "nvidia"), &cpu(0.96), 32.0);
        assert!((avg - 38.35).abs() < 0.35, "vodka@4070 avg={avg}");
        // vodka on an RX 9060 XT (vendor factor 0.92): 25.6-42.6 FPS.
        let avg = estimate_avg(&base(), &gpu(0.96, "amd"), &cpu(0.96), 32.0);
        assert!((avg - 34.1).abs() < 0.35, "vodka@9060 avg={avg}");
        // VIctory Bogdy's baseline on an RX 9060 XT: 26.2-43.7 FPS.
        let mut bogdy = base();
        bogdy.avg = 21.4;
        bogdy.amd_penalty = 1.0;
        let avg = estimate_avg(&bogdy, &gpu(0.96, "amd"), &cpu(0.96), 32.0);
        assert!((avg - 34.95).abs() < 0.35, "bogdy@9060 avg={avg}");
    }

    #[test]
    fn hardware_matching_finds_this_rig_in_the_estimator_tables() {
        let gpus = ["NVIDIA RTX 4070", "AMD RX 9060 XT", "AMD RX 9070 XT"];
        let i = match_entry("AMD Radeon RX 9060 XT", gpus.iter().copied()).expect("gpu match");
        assert_eq!(gpus[i], "AMD RX 9060 XT");
        let cpus = ["AMD Ryzen 5 5600", "AMD Ryzen 5 7500F / 7600X", "Intel Core i5-12400F"];
        let i = match_entry("AMD Ryzen 5 7600X 6-Core Processor", cpus.iter().copied()).expect("cpu match");
        assert_eq!(cpus[i], "AMD Ryzen 5 7500F / 7600X");
        assert!(match_entry("AMD Radeon RX 9060 XT", ["NVIDIA RTX 4070"].iter().copied()).is_none());
    }

    #[test]
    fn links_are_public_https_only() {
        assert!(safe_https_url("https://github.com/ByBogdy/victory-bogdy"));
        assert!(!safe_https_url("http://github.com/x/y"));
        assert!(!safe_https_url("https://user@github.com/x"));
        assert!(!safe_https_url("https://localhost:47990"));
        assert!(valid_slug("victory-bogdy"));
        assert!(!valid_slug("../etc"));
        assert!(!valid_slug("a/b"));
    }
}
