class_name EnemyActorFactory
extends RefCounted

## Builds the right `EnemyActor` subclass for an enemy id.
##
## Subclass choice is data, not code: a `GameData.ENEMIES` entry that needs
## bespoke behaviour (chapter bosses) declares `"actor_script": "res://..."`;
## everything else is the plain `EnemyActor`. Adding a boss = one script + one
## data key, `CombatArena` never names a boss class.

const ACTOR_SCRIPT_KEY: String = "actor_script"


static func create(enemy_id: String) -> EnemyActor:
	var def: Dictionary = GameData.ENEMIES.get(enemy_id, {})
	var script_path: String = str(def.get(ACTOR_SCRIPT_KEY, ""))
	if script_path == "":
		return EnemyActor.new()
	var actor_script: GDScript = load(script_path)
	return actor_script.new() as EnemyActor
