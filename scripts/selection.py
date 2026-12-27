"""What becomes of every drawing: part of the app, hidden (only for templates), or in a topic pack that is imported by hand.

The app itself holds only what helps a calm film that explains something: cards, frames, thin lines, charts, quiet drawings.
Pictures of things and people are moved to TOPICS, each under a category with its own name. build_pack.py checks that nothing is forgotten."""

# Theme → ids in the order of the app; "*" = everything, "^a b" = everything except what starts with a_ or b_
BASE = {
    "notatki": "^bold doodle pastel",
    "nauka": "^", "zima": "*",  # nauka: see end of file
    "wykresy": "*",
    "analog": """analog_viewfinder gate_weave_frame medium_format_frame deckle_frame contact_sheet album_corners
                 masking_tape_label light_leak film_dust hair_in_gate""",
    "technologia": """window_empty window_code prompt_box phone_frame monitor_frame
                      cursor toggle network""",
    "rozmowa": "quote wave chapter_card topic_tag split_talk_frame portrait_round progress",
    "warsztat": "ruler callout",
    "swiatlo": "divider branch arch verse_reference",
    "retro": "film",
    "miniatury": "split spotlight torn_paper_edge",
    "podroze": "route route_straight compass place_label",
}
# The same idea in the colours of another theme, or a thing only a template places
HIDDEN = {"nauka": "number_1 number_2 number_3", "technologia": "progress", "miniatury": "progress fine_arrow number_1 number_2 number_3", "warsztat": "number_1 number_2 number_3", "swiatlo": "fine_arrow"}

# Thin lines every theme has; the lists show those of nauka only.
FINE = "fine_arrow fine_arrow_left fine_ring fine_check fine_cross fine_link fine_brace"
SCHOOL = """light_bulb magnifier balance_scale sorting_funnel puzzle_piece domino_row target_hit chemistry_flask atom_model dna_helix horseshoe_magnet desk_globe pencil_writing microscope_sample graduation_cap test_tubes
            brain_signals person_question raised_hand presenter_board growth_stairs desk_work team_table stopwatch alarm_clock desk_hourglass calendar_pages week_planner
            checklist paper_pile book_stack task_board diploma_unroll iceberg telescope_planet falling_apple definition_card""".split()
BASE["nauka"] = "^ number " + " ".join(SCHOOL)  # whole ids: all but these

# Numbers in the app can be edited and move (field "chart"), so none are painted into a picture: these are drawn without theirs.
NO_DIGITS = """calendar_pages advent_calendar midnight_clock focus_ring contact_sheet negative_frame phone_notification token_stream recorder skip_forward
               tape_measure multimeter vhs_overlay""".split()

# id → (name, about, {category: {theme: ids}})
TOPICS = {
    "obrazki_nauka": ("Nauka i praca: obrazki", "Przedmioty, ludzie i sceny o uczeniu się, planowaniu i pracy.", {
        "Nauka": {"nauka": "light_bulb magnifier puzzle_piece brain_signals chemistry_flask test_tubes atom_model dna_helix horseshoe_magnet microscope_sample desk_globe telescope_planet falling_apple book_stack pencil_writing graduation_cap diploma_unroll definition_card"},
        "Praca i plany": {"nauka": "checklist task_board week_planner calendar_pages desk_work team_table presenter_board person_question raised_hand growth_stairs target_hit sorting_funnel domino_row balance_scale iceberg paper_pile stopwatch alarm_clock desk_hourglass"}}),
    "obrazki_rozmowa": ("Rozmowa i podcast: obrazki", "Ludzie przy rozmowie, gesty i sprzęt do nagrań.", {
        "Rozmowa": {"rozmowa": "two_people_talk listening_ear high_five handshake clapping_hands audience_rows guest_silhouette heart_beating podcast_host note_taker gesturing_hands scales_opinions bridge_joining glass_filling armchair_pair coffee_cup notebook_pen question_cards clock_talk listener_call bell_reminder question_answer typing_dots bubble_thought bubble_stack"},
        "Studio nagrań": {"rozmowa": "microphone studio_mic_arm headphones recorder mute_speaker megaphone studio_lamp level_meter mixer_faders play_button skip_forward on_air sound_wave_ring"}}),
    "obrazki_technologia": ("Technologia: obrazki", "Urządzenia, sieć, bezpieczeństwo i roboty.", {
        "Technologia": {"technologia": """tile_code tile_chat tile_chip phone_ringing phone_notification phone_scroll laptop_open token_stream image_generate wifi_signal cloud_upload server_rack database_fill fingerprint_scan bug_walk error_window code_scan
                        video_call_four keyboard_typing robot_head brain_circuit padlock_close shield_scan plug_connect cooling_fan circuit_board trash_delete drone_fly robot_arm satellite_orbit printer_3d voice_speaker folder_open speed_gauge watch_rings pixel_grid
                        vr_goggles_person two_monitors_person electric_car_charge terminal_typing search_results chat_answer document_summary password_field key_cap setting_sliders""", "miniatury": "blur_censor"}}),
    "obrazki_warsztat": ("Warsztat: obrazki", "Narzędzia, części, budowa i ludzie przy pracy.", {
        "Narzędzia": {"warsztat": "gear hammer_nail hand_saw power_drill screw_driving wrench_nut angle_grinder welding_arc soldering_iron wood_plane sanding_block paint_roller paint_brush glue_bottle bench_vise tape_measure caliper spirit_level pressure_gauge multimeter toolbox sewing_machine axe_log watering_can"},
        "Budowa i naprawy": {"warsztat": "dripping_tap pipe_valve blown_fuse power_plug engine_piston chain_drive coil_spring pulley_lift exploded_parts hard_hat concrete_mixer brick_wall safety_goggles worker_at_bench wall_painter spreading_crack house_plan square_line parts_checklist parts_tag blueprint_frame stamp wheelbarrow car_on_lift"}}),
    "obrazki_wiara": ("Wiara i cisza: obrazki", "Kościół, modlitwa, nadzieja i spokojne chwile.", {
        "Wiara": {"swiatlo": "candle flying_dove lit_cross folded_hands rosary_beads church_bell opening_door votive_lights stained_glass incense_smoke broken_bread church_dawn chalice_grapes unrolling_scroll kneeling_prayer walking_pilgrim lamb illuminated_corners rays"},
        "Spokój": {"swiatlo": "turning_page opened_letter gratitude_journal reading_lamp steaming_cup rocking_chair balanced_stones wall_clock_pendulum breathing_circle glowing_heart untangling_thread two_people_embrace open_hands_light bench_under_tree window_light"}}),
    "obrazki_podroze": ("Podróże i przyroda: obrazki", "Pojazdy, bagaż, miejsca, pogoda, zwierzęta i krajobrazy.", {
        "Podróże": {"podroze": "stamp_road stamp_done pin plane_route train_ride car_road camper_van bicycle_ride sailboat hot_air_balloon cable_car backpack suitcase_pack passport_stamp globe_spin map_unfold boot_prints tent_night ferry_boat tram_ride tree_hammock kayak_trip boarding_pass signpost photo_camera melting_cone room_key binoculars_view postcard train_ticket hitchhiker trail_hiker"},
        "Przyroda": {"podroze": "mountains tree sun thermometer campfire rain_cloud storm_lightning sunset_sea waterfall birds_flock palm_tree deer_looks flying_butterfly jumping_dolphin",
                     "swiatlo": "sunrise_horizon moon_phases starry_sky parting_clouds rain_on_glass water_ripple sea_waves sail_boat lighthouse sprouting_seed opening_flower falling_leaf tree_seasons swaying_wheat floating_feather birds_on_branch water_spring forest_path butterfly_emerging"}}),
    "obrazki_retro": ("Muzyka i dawne lata: obrazki", "Instrumenty, sprzęt grający i przedmioty z minionych dekad.", {
        "Muzyka": {"retro": "vinyl cassette note turntable reel_recorder boombox pocket_player radio_tuning jukebox vu_meter equalizer_bars metronome electric_guitar drum_kit trumpet_play piano_keys saxophone disco_ball stage_lights"},
        "Dawne lata": {"retro": "sunburst stripes movie_camera tv_old floppy_drive green_computer game_pad roller_skate arcade_machine rotary_phone typewriter yo_yo lava_lamp phone_box logic_cube popcorn_box spinning_top bulb_sign ticket_stub open_neon old_car motor_scooter old_bus vhs_overlay flower_seventies rainbow_arc halftone_dots newspaper_front dancing_couple"}}),
    "obrazki_fotografia": ("Fotografia analogowa: obrazki", "Aparaty, ciemnia, projektory i albumy.", {
        "Fotografia": {"analog": """slr_camera aperture_blades shutter_curtain film_advance_lever light_meter focus_ring split_focus flash_unit flash_bulb film_canister film_loading negative_strip negative_to_positive instant_photo instant_camera
                       developing_tray developing_tank developer_pour photo_enlarger safelight print_drying_line slide_projector film_projector cine_camera clapperboard photo_loupe photo_tripod cable_release folding_camera photo_booth_strip self_timer
                       darkroom_timer wrist_watch grease_ring grease_cross grease_crop film_burn oval_vignette photo_album photo_pile print_envelope fountain_pen letter_box eyeglasses_focus memory_box photographer_person print_viewer family_portrait film_box_label
                       leather_notebook postage_stamp faded_photo photographer_bag pressed_flower negative_frame slide_mount"""}}),
    "karty_wesole": ("Wesołe karty", "Karty, dymki i etykiety: odręczne, pastelowe i grube kolorowe.", {
        "Odręczne": {"notatki": "+doodle"}, "Pastelowe": {"notatki": "+pastel"}, "Grube kolorowe": {"notatki": "+bold"}}),
}
