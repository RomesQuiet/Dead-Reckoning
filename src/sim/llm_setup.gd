extends RefCounted
## Picks how the local AI runs on THIS computer, so it scales from a low-end gaming PC to the median
## Steam PC (8 cores, 16 GB RAM, 8 GB VRAM, Nov 2026 survey) without hurting the game:
##   - "high" tier (smarter 2B model) only when the PC clearly has room; otherwise "low" (0.8B).
##   - threads: half the logical cores (min 2, max 8), so the rest stay free.
## The AI only computes while a conversation is open (world paused), so it never costs gameplay FPS.
## Pure: tested in tests/test_llm.gd with fake hardware numbers.


## quality: "auto" | "low" | "high" | "best" | "off" (data/llm/config.json, later a Settings option).
static func pick_tier(config: Dictionary, ram_gb: float, logical_cores: int) -> String:
	var quality: String = config.get("quality", "auto")
	if quality != "auto":
		return quality
	var best: Dictionary = config.tiers.get("best", {})
	if not best.is_empty() and ram_gb >= best.min_ram_gb and logical_cores >= best.min_logical_cores:
		return "best"  # the 4B (downloaded on first run; llm.gd uses "high" until it's there)
	var high: Dictionary = config.tiers.high
	if ram_gb >= high.min_ram_gb and logical_cores >= high.min_logical_cores:
		return "high"
	return "low"


static func threads(logical_cores: int) -> int:
	return clampi(logical_cores / 2, 2, 8)
