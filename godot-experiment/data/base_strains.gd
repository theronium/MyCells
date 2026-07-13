extends Node

## GDScript移植版。src/core/GameState.js の BASE_STRAINS と同一内容。
const BASE_STRAINS := [
	{"key": "spore", "label": "胞子株", "desc": "胞子外殻・休眠に優れる。拡散・耐久系の進化に有利。"},
	{"key": "photo", "label": "光合成株", "desc": "エネルギー変換が高い。大気産生・感知系の進化に有利。"},
	{"key": "motor", "label": "運動株", "desc": "菌糸伸長が速い。推進・探索系の進化に有利。"},
	{"key": "armor", "label": "耐久株", "desc": "外殻硬度・修復が高い。防護・適合系の進化に有利。"},
	{"key": "symbiont", "label": "共生株", "desc": "他系統との親和性が高い。シェルマイセリウム・統合系に有利。"},
	{"key": "metabolism", "label": "代謝株", "desc": "多様な資源変換が得意。採取・改変系の進化に有利。"},
	{"key": "neural", "label": "神経株", "desc": "信号伝達速度が高い。通信・知性系の進化に有利。"},
]
