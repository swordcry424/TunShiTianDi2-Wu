extends RefCounted


class Part:
	var ui
	var host:
		get:
			return ui.host
	var wu:
		get:
			return ui.wu
	var cast:
		get:
			return wu.cast
