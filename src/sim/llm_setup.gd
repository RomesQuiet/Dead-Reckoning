extends RefCounted
## Picks how the local AI runs on THIS computer, so it scales from a low-end gaming PC to the median
## Steam PC (8 cores, 16 GB RAM, 8 GB VRAM, Nov 2026 survey) without hurting the game:
##   - "best" tier (4B, downloaded on first run) when the PC clearly has room; otherwise "high" (2B). The 0.8B was
##     dropped (developer, 2026-12-05): too weak to hold a conversation.
##   - threads: half the logical cores (min 2, max 8), so the rest stay free.
## The AI only computes while a conversation is open (world paused), so it never costs gameplay FPS.
## Pure: tested in tests/test_llm.gd with fake hardware numbers.


## quality: "auto" | "high" | "best" | "off" (data/llm/config.json, later a Settings option).
static func pick_tier(config: Dictionary, ram_gb: float, logical_cores: int) -> String:
	var quality: String = config.get("quality", "auto")
	if quality != "auto":
		return quality
	var best: Dictionary = config.tiers.get("best", {})
	if not best.is_empty() and ram_gb >= best.min_ram_gb and logical_cores >= best.min_logical_cores:
		return "best"  # the 4B (downloaded on first run; llm.gd uses "high" until it's there)
	return "high"


static func threads(logical_cores: int) -> int:
	return clampi(logical_cores / 2, 2, 8)
