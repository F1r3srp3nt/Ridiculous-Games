extends "../framework/test_case.gd"

var catalog: RoundCatalog


func before_each() -> void:
	catalog = RoundCatalog.from_file("res://data/rounds.json")


func test_five_authored_rounds_in_order() -> void:
	assert_eq(catalog.authored_count(), 5)
	var ids := []
	for n in range(1, 6):
		var r := catalog.get_round(n)
		assert_false(r.is_remix, "round %d is authored" % n)
		ids.append(r.id)
	assert_eq(ids, ["cookie_heist", "fridge_raid", "creaky_floor", "phone_retrieval", "burrito_protocol"])


func test_every_authored_round_has_valid_steps() -> void:
	for n in range(1, 6):
		var r := catalog.get_round(n)
		assert_true(r.steps.size() >= 2, "round %d has steps" % n)
		for s in r.steps:
			assert_true(str(s.get("event", "")) != "", "event set")
			assert_true(str(s.get("text", "")) != "", "text set")
		assert_eq(r.steps.back().event, "enter_zone", "round %d ends by returning to the fort" % n)


func test_unbuilt_rounds_are_labelled_remixes() -> void:
	var r6 := catalog.get_round(6)
	assert_true(r6.is_remix)
	assert_false(r6.is_endless)
	assert_eq(r6.base_id, "cookie_heist")
	assert_true(str(r6.title).begins_with("Remix"))
	assert_eq(catalog.get_round(7).base_id, "fridge_raid")


func test_endless_after_round_100() -> void:
	assert_false(catalog.is_endless(100))
	assert_true(catalog.is_endless(101))
	var r := catalog.get_round(101)
	assert_true(r.is_endless)
	assert_true(str(r.title).begins_with("Endless"))
	assert_eq(catalog.display_label(101), "ENDLESS 1")
	assert_eq(catalog.display_label(3), "ROUND 3 / 100")


func test_cookie_round_completes_in_order() -> void:
	var t := ObjectiveTracker.new(catalog.get_round(1))
	var completed := [false]
	t.round_completed.connect(func(): completed[0] = true)
	assert_false(t.handle_event("enter_zone", "blanket_fort"), "can't finish before stealing")
	assert_eq(t.current_index, 0)
	assert_false(t.handle_event("pickup", "milk"), "wrong item")
	assert_true(t.handle_event("pickup", "cookie"))
	assert_true(t.handle_event("enter_zone", "blanket_fort"))
	assert_true(t.is_complete())
	assert_true(completed[0])
	assert_almost(t.progress(), 1.0)


func test_fridge_round_requires_closing_the_fridge() -> void:
	var t := ObjectiveTracker.new(catalog.get_round(2))
	t.handle_event("open", "fridge")
	t.handle_event("pickup", "milk")
	assert_false(t.handle_event("enter_zone", "blanket_fort"))
	t.handle_event("close", "fridge")
	t.handle_event("enter_zone", "blanket_fort")
	assert_true(t.is_complete())


func test_burrito_explosion_rewinds_progress() -> void:
	var t := ObjectiveTracker.new(catalog.get_round(5))
	var msgs := []
	t.rewound.connect(func(i, msg): msgs.append(msg))
	t.handle_event("pickup", "burrito")
	t.handle_event("microwave_started", "microwave")
	assert_eq(t.current_index, 2)
	t.handle_event("microwave_beeped", "microwave")
	assert_eq(t.current_index, 0, "back to getting a burrito")
	assert_eq(msgs.size(), 1)
	for e in [["pickup", "burrito"], ["microwave_started", "microwave"], ["microwave_stopped_hot", "microwave"], ["enter_zone", "blanket_fort"]]:
		t.handle_event(e[0], e[1])
	assert_true(t.is_complete())


func test_stopping_microwave_too_early_does_not_complete() -> void:
	var t := ObjectiveTracker.new(catalog.get_round(5))
	t.handle_event("pickup", "burrito")
	t.handle_event("microwave_started", "microwave")
	assert_false(t.handle_event("microwave_stopped_cold", "microwave"))
	assert_eq(t.current_index, 2)


func test_all_five_rounds_completable_by_event_script() -> void:
	for n in range(1, 6):
		var r := catalog.get_round(n)
		var t := ObjectiveTracker.new(r)
		for s in r.steps:
			t.handle_event(s.event, s.target)
		assert_true(t.is_complete(), "round %d" % n)


func test_new_round_from_data_only() -> void:
	# A brand-new round defined purely as data works without code changes.
	var c := RoundCatalog.new()
	c.load_dict({"planned_rounds": 100, "rounds": [{"id": "x", "number": 1, "title": "Goat", "steps": [
		{"text": "Pet the goat", "event": "pickup", "target": "goat"},
		{"text": "Home", "event": "enter_zone", "target": "blanket_fort"}]}]})
	var t := ObjectiveTracker.new(c.get_round(1))
	t.handle_event("pickup", "goat")
	t.handle_event("enter_zone", "blanket_fort")
	assert_true(t.is_complete())
