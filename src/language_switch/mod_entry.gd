extends RefCounted

var _layer: CanvasLayer

func _init() -> void:
    var tree: SceneTree = Engine.get_main_loop() as SceneTree
    if tree == null:
        return

    var layer_script: GDScript = load("res://language_switch/language_switch_layer.gd") as GDScript
    if layer_script == null:
        push_error("Language Switch: unable to load the overlay script")
        return

    _layer = layer_script.new() as CanvasLayer
    _layer.name = "LanguageSwitchLayer"

    # The game frees the last root child as the "previous screen" when changing
    # scenes. Parent the overlay to the persistent ModManager autoload so it
    # cannot be mistaken for the current screen.
    var mod_manager: Node = tree.root.get_node_or_null("ModManager")
    if mod_manager != null:
        mod_manager.call_deferred("add_child", _layer)
        return

    # Fallback for a changed autoload layout: keep it at the front of root.
    tree.root.call_deferred("add_child", _layer)
    tree.root.call_deferred("move_child", _layer, 0)
