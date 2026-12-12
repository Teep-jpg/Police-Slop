## Adjusts sun brightness for the GL Compatibility renderer to approximate Forward+ appearance.
extends WorldEnvironment

@export var sun: DirectionalLight3D

# NODE METHODS

func _ready() -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return

	# Reduce sun brightness when using the Compatibility renderer;
	# this tries to roughly match the appearance of Forward+.
	# This compensates for the different color space and light rendering for lights with shadows enabled.
	if sun != null:
		sun.light_energy = 0.24
		sun.shadow_opacity = 0.85
