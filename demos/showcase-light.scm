;; Lighting and shader reloads for showcase.scm
;; Saving a shader in dist/showcase/world/src/shaders reruns this procedure.
;; Try (reload-shaders!) to run it manually. The geometry stays in place.
(define (reload-shaders! . terrain-flags)
  (define directory (string-append snapshot "/src/shaders"))
  ;; Two includes come from the game's Scheme generators. Other files
  ;; come from the snapshot. Optional feature flags affect only terrain.
  (define generated (list (cons "prop_materials.glsl" prop-materials-glsl)
                          (cons "storm_profile.glsl" storm-wave-glsl)))
  (define (read-stage prefix suffix)
    (shader-source directory (string-append prefix suffix) generated
                   (if (string=? prefix "terrain") terrain-flags '())))
  ;; Prepare the entire set before replacing any of the live programs.
  (define (prepare prefix)
    (let ((program (make-shader (read-stage prefix ".vert") (read-stage prefix ".frag"))))
      (set-shader! (NodePath "probe") program gsg)
      program))
  (let ((terrain (prepare "terrain")) (river (prepare "water"))
        (vegetation (prepare "plant")) (depth (prepare "ground_depth")))
    ;; The shadow camera reads the ground tag set in setup-light! below.
    ;; That pass uses the depth program. The main camera gets the three
    ;; surface programs bound to the layer parents.
    (call-method sun 'set-tag-state "ground"
      (call-method RenderState 'make (call-method ShaderAttrib 'make depth)))
    (set-shader! ground terrain)
    (set-shader! plants vegetation)
    (set-shader! water river)))

;; Make a fixed-size array of four-component shader inputs. Some inactive
;; effects still need a particular fourth component in every entry.
(define (vectors count w)
  (let ((data (call-method PTALVecBase4f 'empty-array count)))
    (do ((i 0 (+ i 1))) ((= i count))
      (setitem data i (Vec4 0.0 0.0 0.0 w)))
    data))

;; Bind common inputs on landscape so all three layers inherit them.
;; The sun's lens sets the world area covered by its 2048-square map.
(define (setup-light!)
  (define (bind key . values) (apply set-shader-input! landscape key values))
  (define (bind-all names value) (for-each (lambda (key) (bind key value)) names))
  (define neutral (make-texture "dry" 1 1 (bytevector 0 0 0 0)))
  (let ((lens (call-method sun 'get-lens)))
    (call-method lens 'set-film-size 160 160)
    (call-method lens 'set-near-far 1 300)
    (configure-shadow! sun 2048 2048 lens 1 "surface" '()))
  (call-method sun 'set-color (Vec4 1.0 0.94 0.83 1.0))
  (call-method lamp 'set-pos -186 135 -56)
  (call-method lamp 'look-at -96 15 -16)
  (set-light! (application-scene app) landscape lamp)
  (call-method ground 'set-tag "surface" "ground")
  ;; Mask 1 belongs to the shadow camera. Keep translucent water visible
  ;; to the main camera without letting it cast an opaque shadow.
  (call-method water 'hide 1)
  (call-method water 'set-transparency (attribute-ref TransparencyAttrib 'M-alpha))
  (bind "flashlight_source"
    (attach-light! (application-scene app) root (make-spot-light "off")))
  (bind "flashlight_reach" 30.0)
  (bind "flashlight_spill_cos" 0.8)
  (bind "shadow_bias" 0.002)
  (bind-all '("to_light" "cloud_light_dir" "air_sun") (make-tuple -0.58 0.77 -0.26))
  (bind-all '("sun_color" "cloud_light_color") (make-tuple 1.0 0.94 0.83))
  (bind "sky_color" 0.38 0.64 0.92)
  (bind "ambient_color" 0.38 0.42 0.49)
  (bind "fog_color" 0.66 0.80 0.93 1.0)
  (bind "fog_end" 115.0)
  ;; Use the same seed, sea level and wave components as the terrain jobs
  ;; so shader coordinates line up with the generated surface.
  (bind "ground_seed" (apply make-tuple (seed-offset)))
  (bind-all '("sea_level" "mist_base") SEA-LEVEL)
  (for-each (lambda (name wave) (bind name (apply make-tuple wave)))
            '("swell_a" "swell_b" "swell_c") (swell-components))

  ;; Dry daylight with no player, active weather, caves or lava flows.
  (bind-all '("bed_light" "daylight_gain" "habitat_summer") 1.0)
  (bind-all '("flashlight" "flashlight_shadows" "mist" "camera_cave" "wind_speed"
              "heat_gain" "wetness" "rain" "snow_cover" "cover" "overcast" "stars"
              "star_angle" "precipitation" "storm_haze" "surface_seconds" "old_count") 0.0)
  (bind-all '("wind_dir" "fall_across") (make-tuple 1.0 0.0))
  (bind-all '("plant_fade" "snow_deposit" "drift" "fall_bend" "air_grid") (make-tuple 0.0 0.0))
  (bind-all '("world_origin" "lake_bed_origin" "rain_grid") (make-tuple 0.0 0.0 0.0))
  (bind-all '("coarse_edges" "thermal_vent" "material_water" "fall_pool" "entrance_growth"
              "shaft_rim" "rift_rim" "player_contact" "oasis_bed" "swell_corners" "lava_run" "hull_pose" "hull_wash")
            (make-tuple 0.0 0.0 0.0 0.0))
  (bind "ocean_medium" 0.12 0.32 0.35 0.0)
  (bind "surf_chart" neutral)
  (bind "surf_origin" 0.0 0.0)
  (bind "rim_radii" 1.0 1.0 1.0 1.0)
  (bind-all '("shore_rocks" "colony_lights" "lava_head" "lava_tail" "lava_arm")
            (apply Mat4 (make-list 16 0.0)))
  (bind-all '("boot_track" "boot_hit") (vectors 20 -1.0))
  (bind "swim_data" (vectors 18 0.0))
  (bind "old_rock" (vectors 144 0.0))
  (bind-all '("lake_bed_mask" "rain_height" "air_biomes") neutral)
  (for-each
    ;; The two lists at the end pair shader input names with image files.
    ;; Repeating lets the terrain sample these textures across many chunks.
    (lambda (key name)
      (let ((tex (load-texture (string-append snapshot "/assets/textures/" name))))
        (set-texture-sampling! tex 'repeat 'trilinear)
        (bind key tex)))
    '("grass_tex" "rock_tex" "limestone_tex" "tuff_tex" "basalt_tex" "pebble_tex" "pebble_ids" "cascade_tex")
    '("grass.png" "rock.png" "limestone.jpg" "tuff.jpg" "basalt.jpg" "creek_pebbles.jpg" "creek_stone_ids.png" "cascade.jpg")))
