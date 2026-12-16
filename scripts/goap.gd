class_name Goap extends RefCounted
## Goal-oriented action planning, the way F.E.A.R.'s soldiers think (Jeff Orkin, "Three States and a
## Plan", GDC 2006). An agent has goals (kill the enemy, take cover, dodge, flee...) and actions, each
## with preconditions and effects on a small world state of named true/false symbols. The planner
## searches for the cheapest chain of actions whose effects make the goal true from the current state.
## Actions can also have a procedural check (is there cover nearby?) and a cost that depends on the
## moment; the agent passes both in as callables. Plans are short (1-3 actions), so a plain
## cheapest-first search is plenty.


class Action:
	var name: String
	var pre: Dictionary     # symbol -> bool that must hold before
	var eff: Dictionary     # symbol -> bool after it has run
	var cost: float

	func _init(n: String, p: Dictionary, e: Dictionary, c: float) -> void:
		name = n
		pre = p
		eff = e
		cost = c


static func satisfied(state: Dictionary, want: Dictionary) -> bool:
	for k in want:
		if bool(state.get(k, false)) != bool(want[k]):
			return false
	return true


## Cheapest action list that takes `state` to one that satisfies `goal`, or [] if there is none.
## valid(action) -> bool is the procedural precondition, cost_of(action) -> float the cost.
static func plan(state: Dictionary, goal: Dictionary, actions: Array, valid: Callable, cost_of: Callable, max_depth := 4) -> Array:
	if satisfied(state, goal):
		return []
	var ok := {}   # the procedural checks can be costly (a cover search): run each only when needed
	var open: Array = [{"s": state, "g": 0.0, "p": []}]
	var seen := {}
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if float(open[i].g) < float(open[bi].g):
				bi = i
		var node: Dictionary = open.pop_at(bi)
		var st: Dictionary = node.s
		if satisfied(st, goal):
			return node.p
		var key := str(st)
		if seen.has(key):
			continue
		seen[key] = true
		if (node.p as Array).size() >= max_depth:
			continue
		for a: Action in actions:
			if not satisfied(st, a.pre) or satisfied(st, a.eff):
				continue
			if not ok.has(a):
				ok[a] = valid.call(a)
			if not ok[a]:
				continue
			var s2 := st.duplicate()
			s2.merge(a.eff, true)
			var p2: Array = (node.p as Array).duplicate()
			p2.append(a)
			open.append({"s": s2, "g": float(node.g) + float(cost_of.call(a)), "p": p2})
	return []
