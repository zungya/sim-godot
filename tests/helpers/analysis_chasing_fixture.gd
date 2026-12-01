## AC-P7 frozen dataset: 30 x 20, one stationary and two patrolling guards that chase.
class_name AnalysisChasingFixture extends RefCounted
const SEED := 20261130
const COUNT := 30

static func generate(rng: RandomNumberGenerator, trial: int) -> Dictionary:
	var data := AnalysisDynamicFixture.generate(30, 20, 6, 3, 2, rng, 1, [1, 2], true)
	var tx := SceneTransaction.new(data.doc, "Chasing quality fixture")
	var stationary := tx.add_node("behavior", &"behaviorTree")
	tx.set_value(stationary.id, "name", "看见即追的定点守卫")
	tx.set_value(stationary.id, "root", BehaviorTemplates.all()["Stationary guard"])
	for index in data.guards.size():
		var id: String = data.guards[index]
		tx.set_value(id, "name", "定点守卫" if index == 0 else "巡逻守卫%d" % index)
		tx.set_value(id, "vision_range", 7)
		tx.set_value(id, "awareness_range", 0)
		tx.set_value(id, "quota", 1 if index == 0 else 2)
		if index == 0:
			tx.set_value(id, "behavior", stationary.id)
			tx.set_value(id, "route", [])
	tx.set_value("map", "name", "Chasing %02d" % trial)
	assert(tx.validate().is_empty())
	tx.commit().apply(data.doc)
	return data
