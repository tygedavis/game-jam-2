class_name SfxLibrary
extends Resource
## Every sound effect in the game (data/sfx_library.tres), loaded by the Sfx autoload.
## Add a sound: drop its clips in assets/audio/sfx/, then add an SfxDef entry here with a unique name.

@export var sounds: Array[SfxDef] = []


## Problems that would make a sound unreachable: a missing entry, or a name that is empty or shared.
## Empty when the library is fine.
func validate() -> Array[String]:
	var errors: Array[String] = []
	var seen := {}
	for i in sounds.size():
		var def := sounds[i]
		if def == null:
			errors.append("sound %d is null" % i)
			continue
		if String(def.name).strip_edges() == "":
			errors.append("sound %d has an empty name" % i)
		elif seen.has(def.name):
			errors.append("sound name \"%s\" is used twice" % def.name)
		else:
			seen[def.name] = true
	return errors
