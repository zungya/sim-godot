## Frozen P12 dense-capture family; acceptance seed is evaluated only after selection.
class_name AnalysisDenseFixture extends RefCounted
const TUNING_SEED := 20261201
const ACCEPTANCE_SEED := 20261202
const COUNT := 30

static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var data := AnalysisDynamicFixture.generate(30, 20, 6, 6, 3, rng, 1, [1, 2], true)
	var tx := SceneTransaction.new(data.doc, "Dense capture fixture")
	tx.set_value("map", "interaction_rule", "capture")
	tx.set_value("map", "capture_catcher", "blue")
	assert(tx.validate().is_empty())
	tx.commit().apply(data.doc)
	return data
