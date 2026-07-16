extends Node

## GDScript移植版。src/core/GameState.js の BASE_STRAINS と同一内容。
## resistance（温度/気圧/重力/放射線/酸性、0〜100）・energy_level・growth_level・metal_level・
## rare_metal_level（1=低/2=中/3=高）は design/species.md「環境適合グリッド」「生産パラメータ」
## から逆算した初期バランス値。まだ研究ツリー（research.md）でアンロックされる適応種・改変系進化種
## （金属溶出種等）は実装していないため、基本株自身に控えめな適性を持たせ、まずはループを
## 成立させる（design/species.md参照）。metal/rare_metal_levelは「代謝株→金属溶出種」の
## 対応づけに沿って代謝株を最高、耐久株をやや高、残りは低めにしている。
const BASE_STRAINS := [
	{
		"key": "photo", "label": "光合成株", "desc": "エネルギー変換が高い。大気産生・感知系の進化に有利。",
		"resistance": {"temp": 20, "pressure": 15, "gravity": 20, "radiation": 15, "acid": 15},
		"energy_level": 3, "growth_level": 2, "metal_level": 1, "rare_metal_level": 1,
	},
	{
		"key": "spore", "label": "胞子株", "desc": "胞子外殻・休眠に優れる。拡散・耐久系の進化に有利。",
		"resistance": {"temp": 40, "pressure": 45, "gravity": 35, "radiation": 35, "acid": 20},
		"energy_level": 1, "growth_level": 1, "metal_level": 1, "rare_metal_level": 1,
	},
	{
		"key": "motor", "label": "運動株", "desc": "菌糸伸長が速い。推進・探索系の進化に有利。",
		"resistance": {"temp": 20, "pressure": 25, "gravity": 45, "radiation": 20, "acid": 15},
		"energy_level": 2, "growth_level": 3, "metal_level": 1, "rare_metal_level": 1,
	},
	{
		"key": "armor", "label": "耐久株", "desc": "外殻硬度・修復が高い。防護・適合系の進化に有利。",
		"resistance": {"temp": 35, "pressure": 45, "gravity": 30, "radiation": 40, "acid": 30},
		"energy_level": 1, "growth_level": 1, "metal_level": 2, "rare_metal_level": 1,
	},
	{
		"key": "symbiont", "label": "共生株", "desc": "他系統との親和性が高い。シェルマイセリウム・統合系に有利。",
		"resistance": {"temp": 20, "pressure": 15, "gravity": 15, "radiation": 10, "acid": 20},
		"energy_level": 2, "growth_level": 2, "metal_level": 1, "rare_metal_level": 1,
	},
	{
		"key": "metabolism", "label": "代謝株", "desc": "多様な資源変換が得意。採取・改変系の進化に有利。",
		"resistance": {"temp": 20, "pressure": 30, "gravity": 20, "radiation": 15, "acid": 35},
		"energy_level": 3, "growth_level": 2, "metal_level": 3, "rare_metal_level": 2,
	},
	{
		"key": "neural", "label": "神経株", "desc": "信号伝達速度が高い。通信・知性系の進化に有利。",
		"resistance": {"temp": 10, "pressure": 20, "gravity": 10, "radiation": 15, "acid": 10},
		"energy_level": 1, "growth_level": 1, "metal_level": 1, "rare_metal_level": 1,
	},
]

static func find(key: String) -> Dictionary:
	for strain in BASE_STRAINS:
		if strain.key == key:
			return strain
	return {}
