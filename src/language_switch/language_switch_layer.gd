extends CanvasLayer

const SETTINGS_SECTION: String = "general"
const SETTINGS_KEY: String = "lang"
const ENGLISH_LOCALE: String = "en"
const TRADITIONAL_CHINESE_LOCALE: String = "zh_TW"
const UI_CONFIG_PATH: String = "user://language_switch_ui.cfg"
const UI_CONFIG_SECTION: String = "ui"
const UI_CONFIG_KEY: String = "button_position"

# On official builds these three scripts are loaded by the game's own
# autoloads before the mod manager mounts the PCK, so the base script stays
# cached even if the remap is replaced. Refresh the nodes directly instead.
const BASE_THINKING_UI_SCRIPT: String = "res://shared/ui/thinking_ui/thinking_ui.gd"
const BASE_THINKING_UI_CARD_SCRIPT: String = "res://shared/ui/thinking_ui/thinking_ui_card/thinking_ui_card.gd"
const BASE_PROGRESS_INDICATOR_SCRIPT: String = "res://shared/ui/progress_indicator/progress_indicator.gd"

var _button: Button
var _overlay: Control
var _update_queued: bool = false
var _full_refresh_queued: bool = false
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _custom_button_position: bool = false
var _button_position_ratio: Vector2 = Vector2.ZERO

func _ready() -> void:
    layer = 100
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)
    _build_button()
    _update_button_text()
    _restore_button_position()
    get_viewport().size_changed.connect(_on_viewport_size_changed)


func _build_button() -> void:
    _overlay = Control.new()
    _overlay.name = "LanguageSwitchOverlay"
    _overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_overlay)

    _button = Button.new()
    _button.name = "LanguageSwitchButton"
    _button.anchor_left = 1.0
    _button.anchor_right = 1.0
    _button.offset_left = -96.0
    _button.offset_top = 18.0
    _button.offset_right = -24.0
    _button.offset_bottom = 54.0
    _button.custom_minimum_size = Vector2(72.0, 36.0)
    _button.focus_mode = Control.FOCUS_NONE
    _button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    _button.theme = load("res://shared/assets/themes/btn_default.tres") as Theme
    _button.theme_type_variation = &"grey"
    _button.add_theme_font_size_override("font_size", 18)
    _button.pressed.connect(toggle_language)
    _button.gui_input.connect(_on_button_gui_input)
    _overlay.add_child(_button)


func _input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var mouse_button: InputEventMouseButton = event as InputEventMouseButton
        if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
            if mouse_button.pressed and _button.get_global_rect().has_point(mouse_button.position):
                _begin_drag(mouse_button.position)
                get_viewport().set_input_as_handled()
                return
            if not mouse_button.pressed and _dragging:
                _end_drag()
                get_viewport().set_input_as_handled()
                return

    if event is InputEventMouseMotion and _dragging:
        _drag_to((event as InputEventMouseMotion).position)
        get_viewport().set_input_as_handled()
        return

    if _dragging or not event is InputEventKey:
        return

    var key_event: InputEventKey = event as InputEventKey
    if not key_event.pressed or key_event.echo:
        return
    if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
        return
    if key_event.keycode != KEY_L and key_event.physical_keycode != KEY_L:
        return

    toggle_language()
    get_viewport().set_input_as_handled()


func _on_button_gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var mouse_button: InputEventMouseButton = event as InputEventMouseButton
        if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
            if mouse_button.pressed:
                _begin_drag(_button.get_global_mouse_position())
                _button.accept_event()
            elif _dragging:
                _end_drag()
                _button.accept_event()
        return

    if event is InputEventMouseMotion and _dragging:
        _drag_to(_button.get_global_mouse_position())
        _button.accept_event()


func _process(_delta: float) -> void:
    if not _dragging:
        return
    if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _end_drag()
        return
    _drag_to(get_viewport().get_mouse_position())


func _begin_drag(mouse_position: Vector2) -> void:
    if _dragging:
        return
    if not is_instance_valid(_button) or not is_instance_valid(_overlay):
        return

    _make_button_absolute()
    var local_mouse: Vector2 = _overlay.get_global_transform().affine_inverse() * mouse_position
    _drag_offset = local_mouse - _button.position
    _dragging = true
    _custom_button_position = true
    _button.mouse_default_cursor_shape = Control.CURSOR_DRAG
    set_process(true)


func _drag_to(mouse_position: Vector2) -> void:
    if not is_instance_valid(_button) or not is_instance_valid(_overlay):
        return

    var local_mouse: Vector2 = _overlay.get_global_transform().affine_inverse() * mouse_position
    var max_position: Vector2 = _overlay.size - _button.size
    max_position.x = maxf(max_position.x, 0.0)
    max_position.y = maxf(max_position.y, 0.0)
    _button.position = (local_mouse - _drag_offset).clamp(Vector2.ZERO, max_position)


func _end_drag() -> void:
    if not _dragging:
        return

    _dragging = false
    set_process(false)
    _custom_button_position = true
    if is_instance_valid(_button):
        _button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    _save_button_position()


func _make_button_absolute() -> void:
    if not is_instance_valid(_button):
        return
    if (
        is_zero_approx(_button.anchor_left)
        and is_zero_approx(_button.anchor_top)
        and is_zero_approx(_button.anchor_right)
        and is_zero_approx(_button.anchor_bottom)
    ):
        return

    var current_position: Vector2 = _button.position
    var current_size: Vector2 = _button.size
    _button.anchor_left = 0.0
    _button.anchor_top = 0.0
    _button.anchor_right = 0.0
    _button.anchor_bottom = 0.0
    _button.offset_left = current_position.x
    _button.offset_top = current_position.y
    _button.offset_right = current_position.x + current_size.x
    _button.offset_bottom = current_position.y + current_size.y


func _restore_button_position() -> void:
    var config: ConfigFile = ConfigFile.new()
    if config.load(UI_CONFIG_PATH) != OK:
        return

    var stored: Variant = config.get_value(UI_CONFIG_SECTION, UI_CONFIG_KEY, null)
    if not stored is Vector2:
        return

    _button_position_ratio = (stored as Vector2).clamp(Vector2.ZERO, Vector2.ONE)
    _custom_button_position = true
    call_deferred("_apply_button_position_ratio")


func _apply_button_position_ratio() -> void:
    if not _custom_button_position or not is_instance_valid(_button) or not is_instance_valid(_overlay):
        return

    _make_button_absolute()
    var max_position: Vector2 = _overlay.size - _button.size
    max_position.x = maxf(max_position.x, 0.0)
    max_position.y = maxf(max_position.y, 0.0)
    _button.position = Vector2(
        _button_position_ratio.x * max_position.x,
        _button_position_ratio.y * max_position.y,
    )


func _save_button_position() -> void:
    if not is_instance_valid(_button) or not is_instance_valid(_overlay):
        return

    var max_position: Vector2 = _overlay.size - _button.size
    max_position.x = maxf(max_position.x, 0.0)
    max_position.y = maxf(max_position.y, 0.0)
    _button_position_ratio = Vector2(
        0.0 if is_zero_approx(max_position.x) else _button.position.x / max_position.x,
        0.0 if is_zero_approx(max_position.y) else _button.position.y / max_position.y,
    ).clamp(Vector2.ZERO, Vector2.ONE)

    var config: ConfigFile = ConfigFile.new()
    config.set_value(UI_CONFIG_SECTION, UI_CONFIG_KEY, _button_position_ratio)
    config.save(UI_CONFIG_PATH)


func _on_viewport_size_changed() -> void:
    if _custom_button_position:
        _apply_button_position_ratio()


func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        if _dragging:
            _end_drag()
        return

    if what != NOTIFICATION_TRANSLATION_CHANGED:
        return

    if not _update_queued:
        _update_queued = true
        call_deferred("_update_button_text_deferred")

    call_deferred("_schedule_full_refresh")


func _schedule_full_refresh() -> void:
    if not is_inside_tree() or _full_refresh_queued:
        return

    _full_refresh_queued = true
    await get_tree().process_frame
    await get_tree().process_frame
    _full_refresh_queued = false

    if not is_inside_tree():
        return
    _refresh_phrases_and_slots(get_tree().root)


func _refresh_phrases_and_slots(node: Node) -> void:
    for child: Node in node.get_children():
        if child.is_queued_for_deletion():
            continue

        # ScrollText rebuilds its own complete slot tree from the translation
        # keys. Walking those children here duplicated all phrase/font work.
        if child.has_meta("language_switch_managed"):
            continue

        # Only the windows currently on screen are refreshed now. Hidden
        # windows are registered and refreshed when they are opened.
        if child is CanvasItem and not (child as CanvasItem).is_visible_in_tree():
            _watch_hidden_window(child as CanvasItem)
            continue

        if _refresh_refreshable_node(child):
            continue

        _refresh_phrases_and_slots(child)


func _refresh_refreshable_node(node: Node) -> bool:
    if node.has_method("show_summary"):
        _refresh_unlock_summary(node)
        return true

    # Cached labels in the thinking/status/progress UI expose one of these
    # methods when their script override is active.
    if node.has_method("refresh_translation"):
        node.call("refresh_translation")
        return true
    if node.has_method("_refresh_translation"):
        node.call("_refresh_translation")
        return true

    if _refresh_base_cached_ui(node):
        return true

    if node is Phrase:
        var phrase: Phrase = node as Phrase
        if phrase.is_node_ready() and phrase.id > 0:
            var item: GIItem = Database.get_item_by_id(phrase.id)
            if item != null:
                _update_phrase_text(phrase, item)
        return true

    if node is PhraseSlot:
        var slot: PhraseSlot = node as PhraseSlot
        if not slot.is_node_ready():
            return true
        if slot.drop_receiver and slot.drop_receiver.slotted_node is Phrase:
            var phrase: Phrase = slot.drop_receiver.slotted_node as Phrase
            # The slot is the parent of the phrase, so a simple depth-first
            # refresh used to copy the previous language from its child.
            # Update the phrase first, then copy it into the slot.
            var slotted_item_id: int = slot.slotted_id
            if slotted_item_id > 0:
                var slotted_item: GIItem = Database.get_item_by_id(slotted_item_id)
                if slotted_item != null:
                    _update_phrase_text(phrase, slotted_item)
            slot.use_phrase(phrase)
        else:
            slot.set_slot_theme(true)
            slot._update_font_size()
        return true

    return false


func _refresh_base_cached_ui(node: Node) -> bool:
    var script: Script = node.get_script() as Script
    if script == null:
        return false

    var script_path: String = script.resource_path
    if script_path == BASE_THINKING_UI_CARD_SCRIPT:
        _refresh_thinking_card_node(node)
        return true

    if script_path == BASE_PROGRESS_INDICATOR_SCRIPT:
        if node.has_method("update_progress_visually"):
            node.call("update_progress_visually")
        return true

    if script_path == BASE_THINKING_UI_SCRIPT:
        node.set("LABEL_PHRASES", tr("INVENTORY_BUTTON_LABEL"))
        var cards: Variant = node.get("_cards")
        if cards is Array:
            for card: Variant in cards:
                if card is Node:
                    _refresh_thinking_card_node(card as Node)
        return true

    return false


func _refresh_thinking_card_node(card: Node) -> void:
    if not is_instance_valid(card) or not card.is_node_ready():
        return
    if card.get("_locked") == true:
        return

    if card.has_method("refresh_translation"):
        card.call("refresh_translation")
        return

    var puzzle_label: Variant = card.get("puzzle_label")
    if not puzzle_label is Label:
        return

    var puzzles: Variant = card.get("puzzles")
    if puzzles is Array and len(puzzles) > 0:
        var card_label: Variant = card.get("label")
        if card_label is String:
            (puzzle_label as Label).text = card_label
    else:
        var translated: String = tr("INVENTORY_BUTTON_LABEL")
        card.set("label", translated)
        (puzzle_label as Label).text = translated


func _watch_hidden_window(window: CanvasItem) -> void:
    if window.has_meta("language_switch_hidden_watch"):
        return

    var callback: Callable = _on_hidden_window_visibility_changed.bind(window)
    window.set_meta("language_switch_hidden_watch", callback)
    window.visibility_changed.connect(callback)


func _on_hidden_window_visibility_changed(window: CanvasItem) -> void:
    if not is_instance_valid(window) or not window.is_visible_in_tree():
        return

    var callback: Variant = window.get_meta("language_switch_hidden_watch", null)
    if callback is Callable and window.visibility_changed.is_connected(callback):
        window.visibility_changed.disconnect(callback)
    window.remove_meta("language_switch_hidden_watch")

    call_deferred("_refresh_shown_window", window)


func _refresh_shown_window(window: CanvasItem) -> void:
    if not is_instance_valid(window) or not window.is_visible_in_tree():
        return

    if _refresh_refreshable_node(window):
        return
    _refresh_phrases_and_slots(window)


func _update_phrase_text(phrase: Phrase, item: GIItem) -> void:
    # Updating metadata through set_data_from_item triggers several draggable
    # metadata setters for a language-only change. Keep the unchanged metadata
    # and update just the text-dependent parts.
    var translated_text: String = Phrase.get_tr_key(item, phrase)
    phrase.text = translated_text
    phrase._original_text = translated_text
    phrase._trimmed_text = ""
    if phrase.has_method("_setup_trim"):
        phrase.call("_setup_trim")
    phrase._update_font_size()


func _refresh_unlock_summary(summary: Node) -> void:
    var item_ids: Array = summary.get("item_ids") as Array
    var hypothetical_ids: Array = summary.get("hypthetical_item_ids") as Array
    if not item_ids is Array:
        return

    var decorative_phrases: Array[DecorativePhrase] = []
    _collect_decorative_phrases(summary, decorative_phrases)

    var count: int = mini(item_ids.size(), decorative_phrases.size())
    for i: int in count:
        var phrase: DecorativePhrase = decorative_phrases[i]
        var item: GIItem = Database.get_item_by_id(item_ids[i] as int)
        if item == null:
            continue

        phrase.set_data_from_item(item)
        if item_ids[i] in hypothetical_ids:
            if TranslationServer.get_locale() in ["es", "es_MX"]:
                phrase.text = "¿" + phrase.text + "?"
            else:
                phrase.text += tr("TRAILING_QUESTION_MARK")

    _refresh_discovered_labels(summary)


func _collect_decorative_phrases(node: Node, result: Array[DecorativePhrase]) -> void:
    for child: Node in node.get_children():
        if child is DecorativePhrase:
            result.append(child as DecorativePhrase)
        _collect_decorative_phrases(child, result)


func _refresh_discovered_labels(node: Node) -> void:
    for child: Node in node.get_children():
        if child is Label and child.name == "DiscoveredLabel":
            (child as Label).text = tr("DISCOVERED_UI_LABEL")
        _refresh_discovered_labels(child)


func _update_button_text_deferred() -> void:
    _update_queued = false
    _update_button_text()


func _update_button_text() -> void:
    if not is_instance_valid(_button):
        return

    var locale: String = TranslationServer.get_locale().to_lower()
    if locale.begins_with("zh"):
        _button.text = "中文"
        _button.tooltip_text = "目前：中文\n點擊或按 L 切換為 English\n按住滑鼠右鍵可拖動位置"
    else:
        _button.text = "EN"
        _button.tooltip_text = "Current: English\nClick or press L for 中文\nRight-drag to move"


func toggle_language() -> void:
    var current_locale: String = TranslationServer.get_locale().to_lower()
    var target_locale: String = ENGLISH_LOCALE if not current_locale.begins_with("en") else TRADITIONAL_CHINESE_LOCALE
    if current_locale == target_locale:
        return

    TranslationServer.set_locale(target_locale)
    SettingsManager.set_setting(SETTINGS_SECTION, SETTINGS_KEY, target_locale)
    _update_button_text()
