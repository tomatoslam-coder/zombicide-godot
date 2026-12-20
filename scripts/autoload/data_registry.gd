extends Node
## DataRegistry Autoload — loads build-time converted manifests & packs on demand.
## Step 0 skeleton: exposes data version stamp only; no bulk asset loading yet.

const DATA_VERSION := "0.0.0-step0-skeleton (canonical Drive 2026-12-19)"
var loaded_packs: Dictionary = {}


func get_data_version() -> String:
	return DATA_VERSION
