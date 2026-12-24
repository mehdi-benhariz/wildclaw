class_name Boons
## Upgrades offered between waves. Each one adds to the run's `mods`; most can be taken several times.

const BASE := {
	damage = 1.0, attack_speed = 1.0, regen = 1.0, cooldown = 1.0, max_hp = 150.0, siphon = 0.0, chain = 0, ember = 0,
	flow = 1.0, shatter = 1.0, freeze_well = 0, decoy = 1.0, execute = 0.0, momentum = 0.0, resonance = 1.0,
}
const LIST := [
	{id = "edge", name = "Keen Edge", text = "Weapons deal 20% more damage", max = 5},
	{id = "haste", name = "Quick Hands", text = "Attack 12% faster", max = 3},
	{id = "heart", name = "Stone Heart", text = "+30 maximum health, and heal fully", max = 4},
	{id = "lungs", name = "Deep Reserves", text = "Stamina returns 40% faster", max = 2},
	{id = "conductor", name = "Conductor", text = "Powers recharge 18% faster", max = 3},
	{id = "siphon", name = "Siphon", text = "Every kill heals 6 health", max = 3},
	{id = "chain", name = "Chain Spark", text = "Every fourth hit arcs to two more shardlings", max = 2},
	{id = "ember", name = "Ember Trail", text = "Dodging leaves burning ground behind you", max = 2},
	{id = "flow", name = "Long Flow", text = "Perfect dodges slow time for twice as long", max = 1},
	{id = "glass", name = "Shatterglass", text = "Shattering a frozen shardling blasts a wider area, harder", max = 2},
	{id = "horizon", name = "Cold Horizon", text = "Gravity wells freeze everything they catch", max = 1},
	{id = "twin", name = "Loud Echo", text = "Your echo's blast is 60% stronger", max = 2},
	{id = "execute", name = "Finisher", text = "+50% damage to badly hurt enemies", max = 2},
	{id = "momentum", name = "Momentum", text = "+2% damage for each hit in your combo, up to 40%", max = 1},
	{id = "resonant", name = "Resonant Soul", text = "Shard Storm charges 35% faster", max = 2},
]

static func offer(taken: Dictionary, count := 3) -> Array:
	var pool := LIST.filter(func(b): return taken.get(b.id, 0) < b.max)
	pool.shuffle()
	return pool.slice(0, count)

static func apply(id: String, m: Dictionary) -> void:
	match id:
		"edge": m.damage += 0.2
		"haste": m.attack_speed += 0.12
		"heart": m.max_hp += 30.0
		"lungs": m.regen += 0.4
		"conductor": m.cooldown *= 0.82
		"siphon": m.siphon += 6.0
		"chain": m.chain += 1
		"ember": m.ember += 1
		"flow": m.flow = 2.0
		"glass": m.shatter += 0.6
		"horizon": m.freeze_well = 1
		"twin": m.decoy += 0.6
		"execute": m.execute += 0.5
		"momentum": m.momentum = 0.02
		"resonant": m.resonance += 0.35
