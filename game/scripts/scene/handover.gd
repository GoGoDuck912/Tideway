extends RefCounted
## A snapshot at the end of a physics step. Only copy simulation variables.
## Renderer objects (meshes, materials, nodes) stay resident. Keep the points
## in world space so a turn or a landing can continue on the very next tick.
var state = []


func store(o, keys):
	var vars = {}
	for k in keys:
		var value = o.get(k)
		match typeof(value):
			TYPE_ARRAY, TYPE_DICTIONARY:
				vars[k] = value.duplicate(true)
			TYPE_PACKED_VECTOR4_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
				vars[k] = value.duplicate()
			TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL:
				continue
			_:
				vars[k] = value
	state.append([o, vars])


func dynamics(o):
	var keys = []
	for entry in o.get_script().get_script_property_list():
		if (entry.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			keys.append(entry.name)
	store(o, keys)


func capture(v):
	state.clear()
	store(
		v,
		[
			"pos",
			"yaw",
			"bank",
			"speed",
			"clock",
			"trim",
			"wind",
			"sail",
			"rider_outfit",
			"splash",
			"altitude",
			"fly",
			"vy",
			"drift",
			"tack",
			"tack_clock",
			"hull_pitch",
			"hull_roll",
			"compression",
			"spring_velocity",
			"landing",
			"splash_entry",
			"last_wave",
			"gust",
			"windforce",
			"winddir",
			"ferry",
			"fh",
			"records"
		]
	)
	dynamics(v.pursuit)
	dynamics(v.sailor)
	dynamics(v.jet_dynamics)
	dynamics(v.spray_system)
	store(v.spray_system, ["visible", "position"])
	dynamics(v.spray_fan)
	store(v.spray_fan, ["visible"])
	for p in v.sports:
		store(p, ["dew", "watered", "fabric_wetness", "runoff_age", "last_foam"])
		dynamics(p.compliance)
		var tail = p.hair
		store(tail, ["right", "spine", "rays", "rope", "nodes", "prev", "old", "helmet"])
		store(
			tail.loose,
			[
				"position",
				"twist",
				"nodes",
				"directions",
				"previous",
				"old",
				"air_spring",
				"velocity",
				"low_root",
				"trailing_root",
				"immersion",
				"prior_up"
			]
		)
	return self


func resume(v):
	for row in state:
		for key in row[1]:
			row[0].set(key, row[1][key])
	# A frame can be taken over in the middle of an 80 Hz spray tick. Update
	# shader history too, even if no new point will be emitted until later.
	var mist = v.spray_system
	if mist.visible:
		var mat = mist.engine
		mat.set_shader_parameter("spray_origins", mist.inlet)
		mat.set_shader_parameter("spray_headings", mist.helm)
		mat.set_shader_parameter("spray_masses", mist.load_arr)
		mat.set_shader_parameter("spray_loads", mist.loads)
		mat.set_shader_parameter("bow_load", mist.last_load)
		mat.set_shader_parameter("first_spray", posmod(mist.last_tick, mist.ROWS))
		mat.set_shader_parameter("spray_count", mist.active_rows)
		mat.set_shader_parameter("spray_intensity", (.45 if v.dusk else 1.) * (1. - .37 * v.storm))
	var bead = v.spray_fan
	if bead.visible:
		bead.mat.set_shader_parameter("source", bead.centres)
		bead.mat.set_shader_parameter("nose", bead.forward)
		bead.mat.set_shader_parameter("chine", bead.beam)
		bead.mat.set_shader_parameter("force_state", bead.inputs)
		bead.mat.set_shader_parameter("jet_pressure", bead.discharge)
	state.clear()
