@tool
extends Control

signal validated(completeness: Puzzle.PuzzleCompletenessState, total: int, valid: int, filled: int)
signal solved
signal solved_and_updated
signal dividers_resized

const ScrollTextParser: = preload("res://shared/ui/scroll_text/scroll_text_parser.gd")
const PhraseSlotScene: = preload("res://shared/ui/phrase_slot/phrase_slot.tscn")
const NounMarkerScene: = preload("res://shared/ui/phrase_slot/noun_marker/noun_marker.tscn")
const SegmentScene: = preload("res://shared/ui/scroll_text/scroll_text_segment/scroll_text_segment.tscn")
const DebugLabelScene: = preload("res://autoload/dev_tools/debug_label.tscn")


const DEFAULT_VISIBLE_SEGMENTS: int = 1

const TOKEN_DATA_WIDTH: String = "width"
const TOKEN_DATA_ID: String = "id"
const TOKEN_DATA_DEFAULT: String = "default"
const TOKEN_DATA_ARTICLE: String = "article"
const TOKEN_DATA_FOR_ID: String = "for"
const TOKEN_DATA_PRONOUN_KEY: String = "pn"
const SegmentedPuzzleKey: Dictionary = PersistenceManager.SegmentedPuzzleKey
const DiscoveryState: Dictionary = DiscoveryManager.DiscoveryState

@export var puzzle_meta: PuzzleMeta:
    set = _set_puzzle_meta
@export_multiline var text: String:
    set = _set_text
@export_multiline var extra_segments: Array[String] = []:
    set = _set_extra_segments
var auto_mark_solved: bool = false:
    set = _set_auto_mark_solved
@export var phrase_grids: Array[Control] = []
@export var custom_segments: Array[CustomSegment] = []
@export var puzzle_part_hiders: Array[PuzzlePartHider] = []

@export_group("Dev")
@export var preview_ids: bool = false:
    set = _set_preview_ids
@export var preview_answers: bool = false:
    set = _set_preview_answers

var parser: ScrollTextParser = ScrollTextParser.new()

var validation_result: Puzzle.ValidationResult:
    get: return puzzle.validation_result if puzzle else null


var _phrase_slot_map: = {}
var _init_done: bool
var _container_open: bool = false

var _infinite: bool = true


var _puzzle_component_id_hints: Array[Label] = []
var _answer_hints: = {}
var _phrase_grid_segment_idx_hints: Array[Label] = []


var _segments: Array[Control] = []
var _segment_discovery_state: DiscoveryManager.SegmentDiscovery
var _tmp_id: int = 0

# Keep the translation keys, not only the text produced at scene load time.
var _source_text: String = ""
var _source_extra_segments: Array[String] = []
var _language_refresh_queued: bool = false
var _language_dirty: bool = false
var _suppress_generation: bool = false
var _language_reuse_slots: Dictionary = {}

@onready var container: = %Container
@onready var puzzle: Puzzle = %Puzzle


func _ready() -> void :
    if Engine.is_editor_hint():
        _build_answer_data()

    _set_preview_ids(preview_ids)
    _generate_content()
    _set_puzzle_meta(puzzle_meta)
    _set_auto_mark_solved(auto_mark_solved)

    if not Engine.is_editor_hint():
        # This subtree is rebuilt from translated keys by the mod. Disabling
        # automatic retranslation avoids thousands of redundant text updates
        # during the global locale switch.
        auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
        set_meta("language_switch_managed", true)
        visibility_changed.connect(_on_language_visibility_changed)
        ProgressManager.puzzle_segments_unlocked.connect(_on_puzzle_segments_unlocked)
        ProgressManager.scenario_reset.connect(_on_scenario_reset)
        if DevTools.active:
            DevTools.devtools_toggled.connect(_on_devtools_toggled)




func get_phrase_slot(slot_id: int) -> Node:
    return _phrase_slot_map.get(slot_id)


func get_all_slots() -> Array:
    var slots: Array = []

    for segment: Control in _segments:
        if segment.has_method("get_all_slots"):
            slots.append_array(segment.get_all_slots() as Array)
    return slots








func mark_solved() -> void :
    puzzle.mark_solved()


func container_state_change(window_open: bool) -> void :
    if window_open and _language_dirty:
        _request_language_refresh()

    if puzzle_meta.segmentation_mode == PuzzleMeta.SegmentationMode.NONE:
        return

    _container_open = window_open
    if _container_open:
        _mark_segments_discovered()


func request_focus(side: Constants.FocusSide) -> Variant:
    _use_puzzle_part_hiders()

    var all_focusables: Array = _phrase_slot_map.values().map( func(ps: PhraseSlot) -> Control: return ps.request_focus())
    for grid in phrase_grids:
        all_focusables.append_array(grid.grid_nodes as Array)

    return NodeUtils.get_node_for_side(side, all_focusables)


func _mark_segments_discovered() -> void :
    DiscoveryManager.mark_segments_discovered(puzzle_meta.puzzle_id, _segment_discovery_state, _segments)


func _set_text(value: String) -> void :
    _source_text = value
    text = tr(value)
    _generate_content()


func _set_extra_segments(segments: Array[String]) -> void :
    _source_extra_segments = segments.duplicate()
    var translated: Array[String] = []
    translated.assign(segments.map( func(seg: String) -> String: return tr(seg)))
    extra_segments = translated
    _generate_content()


func _notification(what: int) -> void :
    if what != NOTIFICATION_TRANSLATION_CHANGED or Engine.is_editor_hint():
        return
    if not is_node_ready() or not _init_done:
        return

    _language_dirty = true
    if is_visible_in_tree():
        _request_language_refresh()


func _on_language_visibility_changed() -> void :
    if is_visible_in_tree() and _language_dirty:
        _request_language_refresh()


func _request_language_refresh() -> void :
    if _language_refresh_queued:
        return
    _language_refresh_queued = true
    call_deferred("_refresh_language")


func _refresh_language() -> void :
    _language_refresh_queued = false
    if not is_inside_tree() or not _init_done:
        return

    # A dragged phrase belongs to the old slot tree. Cancel it before replacing slots.
    DragAndDropManager.drop_dragged_node(DragAndDropManager.DropBehavior.CANCEL)

    var saved_slots: Dictionary = {}
    var focused_slot_id: int = -1
    var focus_owner: Control = get_viewport().gui_get_focus_owner()
    _language_reuse_slots.clear()
    for slot_id: int in _phrase_slot_map:
        var slot: PhraseSlot = _phrase_slot_map[slot_id] as PhraseSlot
        if not is_instance_valid(slot):
            continue
        saved_slots[slot_id] = slot.slotted_id
        if slot.button == focus_owner:
            focused_slot_id = slot_id

        # Reuse the expensive slot/phrase/draggable nodes. Only their order
        # changes between languages; rebuilding them was the main frame cost.
        var parent: Node = slot.get_parent()
        if parent != null:
            parent.remove_child(slot)
        _language_reuse_slots[slot_id] = slot

    # Both setters normally generate content. Suppress those intermediate builds,
    # then parse the complete English/Chinese token order once.
    _suppress_generation = true
    _set_text(_source_text)
    _set_extra_segments(_source_extra_segments)
    _suppress_generation = false

    _phrase_slot_map.clear()
    _generate_content()

    for unused_slot: PhraseSlot in _language_reuse_slots.values():
        unused_slot.queue_free()
    _language_reuse_slots.clear()

    # Restore by stable puzzle/slot and item IDs, never by visual position.
    for slot_id: int in saved_slots:
        var item_id: int = saved_slots[slot_id]
        if item_id <= 0 or not _phrase_slot_map.has(slot_id):
            continue

        var target_slot: PhraseSlot = _phrase_slot_map[slot_id] as PhraseSlot
        var slotted_phrase: Variant = target_slot.drop_receiver.slotted_node if target_slot.drop_receiver else null
        if slotted_phrase is Phrase:
            var item: GIItem = Database.get_item_by_id(item_id)
            if item != null:
                var translated_text: String = Phrase.get_tr_key(item, slotted_phrase as Phrase)
                var phrase: Phrase = slotted_phrase as Phrase
                phrase.text = translated_text
                phrase._original_text = translated_text
                phrase._trimmed_text = ""
                phrase._setup_trim()
                phrase._update_font_size()
                target_slot.use_phrase(phrase)
        else:
            target_slot.add_slotted_item(item_id)

    # Answer nodes remain on this ScrollText; reconnect them to the new slots.
    for child: Node in get_children():
        if child is PuzzleComponent:
            (child as PuzzleComponent).integrate()

    # Reused slots left the tree during the rebuild. DropReceiver unregisters
    # itself in _exit_tree, but _ready (which registers it) is not called again,
    # so re-register every slot receiver with the drag manager.
    for slot_variant: Variant in _phrase_slot_map.values():
        var receiver: DropReceiver = (slot_variant as PhraseSlot).drop_receiver
        if receiver == null:
            continue
        DragAndDropManager.unregister_drop_receiver(receiver.get_instance_id())
        DragAndDropManager.register_as_drop_receiver(receiver, receiver.drop_radius)

    for segment: Control in _segments:
        if puzzle_meta.segmentation_mode == PuzzleMeta.SegmentationMode.NONE:
            segment.obscured = false
        else:
            segment.obscured = not FlagsUtils.flag_state_pos(
                _segment_discovery_state.prev_segment_state,
                segment.id as int,
            )

    puzzle.validate()

    _language_dirty = false
    set_meta("language_switch_locale", TranslationServer.get_locale())

    if focused_slot_id >= 0 and _phrase_slot_map.has(focused_slot_id):
        (_phrase_slot_map[focused_slot_id] as PhraseSlot).call_deferred("grab_button_focus")


func _generate_content() -> void :
    if _suppress_generation:
        return
    if not text and not len(extra_segments):
        return

    if not container:
        return

    for child in container.get_children():
        container.remove_child(child)
        child.queue_free()

    _segments = []
    var token_groups: Array[String] = []
    token_groups.append(text)
    token_groups.append_array(extra_segments)

    _handle_tokens(token_groups)


func _set_puzzle_meta(value: PuzzleMeta) -> void :
    puzzle_meta = value

    if not puzzle:
        return

    puzzle.puzzle_meta = value

    if not Engine.is_editor_hint() and value is PuzzleMeta:

        var state: Dictionary = {}
        var restored_state: Variant = ProgressManager.get_puzzle_state(puzzle_meta.puzzle_id)

        _segment_discovery_state = DiscoveryManager.get_segment_discovery_state(puzzle_meta.puzzle_id)

        if typeof(restored_state) == TYPE_DICTIONARY:

            state = restored_state.get(
                SegmentedPuzzleKey.DATA, 
                {}, 
            )

        for component_id: int in state.keys():
            if _phrase_slot_map.has(component_id):
                _phrase_slot_map[component_id].add_slotted_item(state[component_id])

        _segment_discovery_state.prev_segment_state = _apply_default_segment_state(_segment_discovery_state.prev_segment_state)
        _segment_discovery_state.current_segment_state = _apply_default_segment_state(_segment_discovery_state.current_segment_state)

        for segment in _segments:
            if puzzle_meta.segmentation_mode == PuzzleMeta.SegmentationMode.NONE:
                segment.obscured = false
            else:
                segment.obscured = not FlagsUtils.flag_state_pos(

                _segment_discovery_state.prev_segment_state, 
                segment.id as int, 
            )

        puzzle.custom_puzzle_component_container = self
        puzzle.validated.connect(_on_puzzle_validated)
        puzzle.solved.connect( func() -> void : solved.emit())
        puzzle.solved_and_updated.connect( func() -> void : solved_and_updated.emit())

        _infinite = true if not phrase_grids.size() else phrase_grids.all( func(pg: Control) -> bool: return pg.infinite)

        if not _infinite:
            var used_item_ids: Array = state.values()

            for phrase_grid in phrase_grids:
                phrase_grid.queue_remove_items(used_item_ids)

            for phrase_slot: Variant in _phrase_slot_map.values():
                phrase_slot.set_dropreceiver_infinite(false)

        puzzle.puzzle_ready()
        _init_done = true

        container.droppable_nodes_updated.connect(_on_drop)


func _set_auto_mark_solved(v: bool) -> void :
    auto_mark_solved = v
    if puzzle:
        puzzle.auto_mark_solved = v


func _set_preview_ids(value: bool) -> void :
    preview_ids = value

    if Engine.is_editor_hint():
        for label in _puzzle_component_id_hints:
            if preview_ids:
                label.show()
            else:
                label.hide()


func _set_preview_answers(value: bool) -> void :
    preview_answers = value
    if Engine.is_editor_hint() and container:
        for c in container.get_children():
            if not "debug_hint" in c.get_property_list().map( func(prop: Dictionary) -> String: return prop.name):
                continue
            if preview_answers:
                _set_phrase_slot_answer(c as Control)
            else:
                c.debug_hint = ""


func _handle_tokens(token_groups: Array[String]) -> void :
    var group_count: int = len(token_groups)


    _tmp_id = 0
    for label in _phrase_grid_segment_idx_hints:
        label.queue_free()
    _phrase_grid_segment_idx_hints = []

    if Engine.is_editor_hint():
        for label in _puzzle_component_id_hints:
            label.queue_free()
        _puzzle_component_id_hints = []

    var non_line_start_punctuation: Array[String] = [
        ".", "!", "?", ",", ";", ":", 
        "¿", "¡", 
        "…", 
        "・", "。", "、", 
        "？", "！", 
        "，", "；", "：", 
        "」", "』", 
        "》", "〉", 
        "）", "｝", 
    ]

    for i: int in group_count:
        var dividers: Array[Control] = []
        var group: String = token_groups[i]
        var segment: Control = SegmentScene.instantiate()
        segment.id = i
        _tmp_id = i
        _segments.append(segment)
        var tokens: Array[ScrollTextParser.ScrollTextToken] = parser.parse_text(group)
        var _last_token: ScrollTextParser.ScrollTextToken
        var _last_phrase_slot: HBoxContainer


        var segment_phrase_slots: Array[PhraseSlot] = []

        for token in tokens:
            match token.type:
                ScrollTextParser.ScrollTextTokenType.PLAIN:
                    var label: Label = Label.new()
                    label.text = token.content
                    @warning_ignore("unassigned_variable")
                    if token.content in non_line_start_punctuation and _last_token.type == ScrollTextParser.ScrollTextTokenType.SMART:


                        @warning_ignore("unassigned_variable")
                        _last_phrase_slot.add_child(label)
                    else:
                        segment.add_text(label)
                ScrollTextParser.ScrollTextTokenType.SMART:
                    var for_id: Variant = token.data.get(TOKEN_DATA_FOR_ID)
                    var pronoun: Variant = token.data.get(TOKEN_DATA_PRONOUN_KEY)
                    var article: Variant = token.data.get(TOKEN_DATA_ARTICLE)

                    if for_id and pronoun:
                        var pronoun_instance: = NounMarkerScene.instantiate()
                        pronoun_instance.for_id = int(for_id as String)
                        pronoun_instance.marker_type = pronoun_instance.NounMarkerType.PRONOUN
                        pronoun_instance.pronoun_key = pronoun
                        pronoun_instance.fallback = token.data.get(TOKEN_DATA_DEFAULT, "")
                        pronoun_instance.text = pronoun_instance.fallback
                        segment.add_text(pronoun_instance)
                        continue

                    if for_id and article:
                        var article_instance: = NounMarkerScene.instantiate()
                        article_instance.marker_type = article_instance.NounMarkerType.ARTICLE
                        article_instance.for_id = int(for_id as String)
                        article_instance.fallback = article
                        article_instance.text = article
                        segment.add_text(article_instance)
                        continue

                    var width: Variant = token.data.get(TOKEN_DATA_WIDTH)
                    var slot_id: Variant = token.data.get(TOKEN_DATA_ID)
                    var resolved_slot_id: int = int(slot_id as String) if slot_id else 0
                    var new_width: float = float(width as String) if width else 120.0

                    var phrase_slot: HBoxContainer
                    var reusable: Variant = _language_reuse_slots.get(resolved_slot_id)
                    if reusable is PhraseSlot:
                        phrase_slot = reusable as PhraseSlot
                        _language_reuse_slots.erase(resolved_slot_id)

                        # Punctuation after a slot is attached as an extra child
                        # of the slot. Remove old layout-only children before
                        # the new token stream adds them again.
                        for child: Node in phrase_slot.get_children():
                            if child is Button:
                                continue
                            phrase_slot.remove_child(child)
                            child.queue_free()

                        phrase_slot.initial_width = new_width
                        phrase_slot.call("_reset_button_width")
                    else:
                        phrase_slot = PhraseSlotScene.instantiate()
                        phrase_slot.id = resolved_slot_id if resolved_slot_id else phrase_slot.get_instance_id()
                        phrase_slot.initial_width = new_width

                    _last_phrase_slot = phrase_slot
                    _phrase_slot_map[phrase_slot.id] = phrase_slot
                    segment_phrase_slots.append(phrase_slot)

                    if Engine.is_editor_hint():
                        var id_hint: = Label.new()
                        id_hint.text = str(phrase_slot.id)
                        phrase_slot.get_child(0).add_child(id_hint)
                        id_hint.set("theme_override_colors/font_color", Color.WHITE)
                        id_hint.set("theme_override_colors/font_shadow_color", Color.BLACK)
                        id_hint.z_index = 100
                        id_hint.z_as_relative = true
                        id_hint.position = Vector2(phrase_slot.size.x / 2, - phrase_slot.size.y + 5)
                        if not preview_ids:
                            id_hint.hide()
                        _puzzle_component_id_hints.append(id_hint)

                        if preview_answers:
                            _set_phrase_slot_answer(phrase_slot)

                    segment.add_text(phrase_slot)
                ScrollTextParser.ScrollTextTokenType.BREAK:
                    var divider: Control = Control.new()
                    divider.mouse_filter = divider.MOUSE_FILTER_IGNORE
                    dividers.append(divider)
                    segment.add_text(divider)

            _last_token = token

        container.add_child(segment)

        if not Engine.is_editor_hint():
            dividers_resized.connect(
                func() -> void : _set_slot_focus(segment_phrase_slots)
                , 
                CONNECT_ONE_SHOT
            )
        call_deferred("_size_dividers", dividers, segment, 0)


    for i in len(phrase_grids):
        _tmp_id += 1
        var grid_segment: Control = phrase_grids[i]
        if not Engine.is_editor_hint():
            grid_segment.id = _tmp_id

        _segments.append(grid_segment)

    for i in len(custom_segments):
        _tmp_id += 1
        var custom_segment: CustomSegment = custom_segments[i]
        if not Engine.is_editor_hint():
            custom_segment.id = _tmp_id
        _segments.append(custom_segment)

    if not Engine.is_editor_hint():
        container.query_drop_receivers()
        if DevTools.active:
            for seg: Control in _segments:
                var idx_label: = DebugLabelScene.instantiate()
                idx_label.set_segment_label(seg.id)
                seg.add_child(idx_label)
                idx_label.visible = DevTools.overlay_visible
                _phrase_grid_segment_idx_hints.append(idx_label)


func _size_dividers(dividers: Array[Control], group_container: Control, idx: int) -> void :



    if idx > dividers.size() - 1:
        dividers_resized.emit()
        return

    var d: = dividers[idx]
    d.custom_minimum_size = Vector2(
        (group_container.size.x - d.position.x) as float, 
        1.0, 
    )

    call_deferred("_size_dividers", dividers, group_container, idx + 1)





func _on_drop(new_drop_state: Array) -> void :
    var phrase_map: = {}
    for state_entry: Dictionary in new_drop_state:
        var draggable_meta: Dictionary = state_entry.get("draggable", {})
        phrase_map[state_entry["slot"]["id"]] = draggable_meta

    for child in container.get_children():
        if not child is NounMarker:
            continue

        var for_id: int = child.get("for_id")
        var phrase_entry: Dictionary = phrase_map.get(for_id)

        if for_id is int:
            if child.marker_type == child.NounMarkerType.PRONOUN:
                var pronoun: String = child.fallback
                if phrase_entry:
                    pronoun = phrase_entry.get("pronouns").get(child.pronoun_key)
                child.text = pronoun

            if child.marker_type == child.NounMarkerType.ARTICLE:
                var article: = (child as NounMarker).fallback
                if phrase_entry:
                    article = phrase_entry.get("article")
                child.text = article


func _on_puzzle_validated(completeness: Puzzle.PuzzleCompletenessState, total: int, valid: int, filled: int) -> void :
    _save_state()
    validated.emit(completeness, total, valid, filled)


func _save_state() -> void :
    if not _init_done:
        return

    var new_state: Dictionary = {}
    for k: int in _phrase_slot_map:
        var slotted_id: int = _phrase_slot_map[k].slotted_id
        if slotted_id > 0:
            new_state[k] = slotted_id

    ProgressManager.set_puzzle_state(puzzle_meta.puzzle_id, {
        SegmentedPuzzleKey.DATA: new_state, 
        SegmentedPuzzleKey.SEGMENTS: _segment_discovery_state.current_segment_state, 
    })


func _set_phrase_slot_answer(phrase_slot: Control) -> void :
    phrase_slot.debug_hint = _answer_hints.get(phrase_slot.id, "")


func _build_answer_data() -> void :
    _answer_hints = {}
    for c in get_children():
        if not c is PuzzleComponent:
            continue

        if not c.get_child_count():
            continue

        var first_child: = c.get_child(0)


        if first_child is PuzzleAnswerContainer:
            first_child = first_child.get_child(0)

        if first_child is PuzzleAnswerItem:
            _answer_hints[(c as PuzzleComponent).id] = Database.get_item_by_id(
                first_child.answer_item_ref_id as int
            ).name


func _on_puzzle_segments_unlocked(puzzle_id: int, new_segment_state: int) -> void :
    if not puzzle_meta or puzzle_meta.puzzle_id != puzzle_id:
        return

    var final_state: int = _apply_default_segment_state(new_segment_state)
    _segment_discovery_state.current_segment_state = final_state

    if _container_open:
        _mark_segments_discovered()


func _apply_default_segment_state(current_segment_state: int) -> int:
    var new_state: int = current_segment_state

    var seg_mode: = puzzle_meta.segmentation_mode

    if seg_mode == PuzzleMeta.SegmentationMode.PUZZLE_DEFAULT:

        new_state = FlagsUtils.flag_on(new_state, DEFAULT_VISIBLE_SEGMENTS)
        return new_state

    if seg_mode == PuzzleMeta.SegmentationMode.OBSCURE_ALL:

        return current_segment_state

    if seg_mode == PuzzleMeta.SegmentationMode.SPECIFY and puzzle.puzzle_meta.specified_segments.size():
        for i: int in puzzle.puzzle_meta.specified_segments:
            new_state = FlagsUtils.flag_on_pos(new_state, i)
    return new_state


func _on_scenario_reset(_scenario_id: int) -> void :
    if puzzle_meta.arc_puzzle:
        return

    for puzzle_component_id: int in _phrase_slot_map:
        _phrase_slot_map[puzzle_component_id].free_draggable(true, true)

    puzzle.reset()


func _use_puzzle_part_hiders() -> void :
    if not len(puzzle_part_hiders):
        return

    var obscurables: Array[Control] = []
    obscurables.assign(_phrase_slot_map.values())

    for phrase_grid in phrase_grids:
        obscurables.append_array(phrase_grid.get_phrase_grid_slots() as Array[Control])

    for pph in puzzle_part_hiders:
        if not is_instance_valid(pph):

            continue

        var pph_rect: Rect2 = pph.get_global_rect()


        for obscurable: Control in obscurables:
            if pph_rect.encloses(obscurable.get_global_rect()):
                obscurable.obscured = true
                pph.revealed.connect(
                    func() -> void : obscurable.obscured = false, 
                    CONNECT_ONE_SHOT
                )

    puzzle_part_hiders = []


func _set_slot_focus(segment_phrase_slots: Array[PhraseSlot]) -> void :
    var slot_count: int = len(segment_phrase_slots)

    if slot_count < 2:
        return

    for i in slot_count:

        var slot: PhraseSlot = segment_phrase_slots[i]
        var slot_position: Vector2 = slot.position

        if i != slot_count - 1:

            var next_slot: PhraseSlot = segment_phrase_slots[i + 1]

            if is_equal_approx(slot_position.y, next_slot.position.y):
                slot.button_focus_neighbor_right = next_slot.get_button_path()

        if i > 0:

            var prev_slot: PhraseSlot = segment_phrase_slots[i - 1]

            if is_equal_approx(slot_position.y, prev_slot.position.y):
                slot.button_focus_neighbor_left = prev_slot.get_button_path()


func _on_devtools_toggled(made_visible: bool) -> void :
    for label in _phrase_grid_segment_idx_hints:
        label.visible = made_visible
