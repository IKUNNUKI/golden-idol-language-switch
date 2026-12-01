extends CanvasLayer

const SETTINGS_SECTION: String = "general"
const SETTINGS_KEY: String = "lang"
const ENGLISH_LOCALE: String = "en"
const TRADITIONAL_CHINESE_LOCALE: String = "zh_TW"

var _button: Button
var _update_queued: bool = false
var _full_refresh_queued: bool = false

func _ready() -> void:
    layer = 100
    process_mode = Node.PROCESS_MODE_ALWAYS
    _build_button()
    _update_button_text()


func _build_button() -> void:
    var overlay: Control = Control.new()
    overlay.name = "LanguageSwitchOverlay"
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(overlay)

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
    overlay.add_child(_button)


func _input(event: InputEvent) -> void:
    if not event is InputEventKey:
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


func _notification(what: int) -> void:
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
        _button.tooltip_text = "目前：中文\n點擊或按 L 切換為 English"
    else:
        _button.text = "EN"
        _button.tooltip_text = "Current: English\nClick or press L for 中文"


func toggle_language() -> void:
    var current_locale: String = TranslationServer.get_locale().to_lower()
    var target_locale: String = ENGLISH_LOCALE if not current_locale.begins_with("en") else TRADITIONAL_CHINESE_LOCALE
    if current_locale == target_locale:
        return

    TranslationServer.set_locale(target_locale)
    SettingsManager.set_setting(SETTINGS_SECTION, SETTINGS_KEY, target_locale)
    _update_button_text()
