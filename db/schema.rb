# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2027_01_02_122500) do
  create_table "active_admin_comments", force: :cascade do |t|
    t.string "namespace"
    t.text "body"
    t.string "resource_type"
    t.integer "resource_id"
    t.string "author_type"
    t.integer "author_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["author_type", "author_id"], name: "index_active_admin_comments_on_author_type_and_author_id"
    t.index ["namespace"], name: "index_active_admin_comments_on_namespace"
    t.index ["resource_type", "resource_id"], name: "index_active_admin_comments_on_resource_type_and_resource_id"
  end

  create_table "admin_users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["email"], name: "index_admin_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_admin_users_on_reset_password_token", unique: true
  end

  create_table "battle_reports", force: :cascade do |t|
    t.integer "round_id", null: false
    t.integer "squad_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "planet_id"
    t.index ["planet_id"], name: "index_battle_reports_on_planet_id"
    t.index ["round_id", "squad_id", "planet_id"], name: "index_battle_reports_on_round_squad_planet", unique: true
    t.index ["round_id"], name: "index_battle_reports_on_round_id"
    t.index ["squad_id"], name: "index_battle_reports_on_squad_id"
  end

  create_table "factions", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "fleets", force: :cascade do |t|
    t.integer "quantity"
    t.integer "unit_id"
    t.integer "squad_id"
    t.integer "planet_id"
    t.integer "round_id"
    t.integer "carrier_id"
    t.integer "arrives_in"
    t.integer "ready_in"
    t.integer "destination_id"
    t.integer "armament_id"
    t.integer "level"
    t.string "description"
    t.boolean "ai"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "shield"
    t.integer "hull"
    t.boolean "blocked", default: false, null: false
    t.index ["planet_id"], name: "index_fleets_on_planet_id"
    t.index ["squad_id"], name: "index_fleets_on_squad_id"
    t.index ["unit_id"], name: "index_fleets_on_unit_id"
  end

  create_table "objectives", force: :cascade do |t|
    t.string "title", null: false
    t.string "category", default: "Militar", null: false
    t.text "description", null: false
    t.integer "faction_id"
    t.integer "squad_id"
    t.boolean "completed", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category", "active"], name: "index_objectives_on_category_and_active"
    t.index ["faction_id"], name: "index_objectives_on_faction_id"
    t.index ["squad_id"], name: "index_objectives_on_squad_id"
  end

  create_table "planets", force: :cascade do |t|
    t.string "name"
    t.string "sector"
    t.integer "population", limit: 8
    t.integer "credits"
    t.string "domination"
    t.integer "x"
    t.integer "y"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "results", force: :cascade do |t|
    t.integer "round_id"
    t.integer "unit_id"
    t.integer "fleet_id"
    t.integer "squad_id"
    t.integer "planet_id"
    t.integer "quantity"
    t.integer "blasted"
    t.integer "fled"
    t.integer "captured"
    t.integer "captor_id"
    t.integer "final_quantity"
    t.boolean "blocked"
    t.integer "carrier_id"
    t.integer "destination_id"
    t.integer "arrives_in"
    t.integer "ready_in"
    t.integer "armament_id"
    t.integer "level"
    t.string "description"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "shield"
    t.integer "hull"
  end

  create_table "rounds", force: :cascade do |t|
    t.integer "phase", default: 0
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "narrative"
    t.boolean "combat_simulated", default: false, null: false
  end

  create_table "routes", force: :cascade do |t|
    t.integer "vector_a"
    t.integer "vector_b"
    t.integer "distance"
    t.boolean "wormhole"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "setups", force: :cascade do |t|
    t.integer "planet_income_ratio"
    t.integer "initial_credits"
    t.integer "initial_planets"
    t.integer "initial_wormholes"
    t.integer "minimum_fleet_for_dominate"
    t.integer "minimum_fleet_for_build"
    t.string "builder_unit"
    t.integer "upgrade_cost"
    t.boolean "ai"
    t.integer "ai_level"
    t.text "narrative_system_prompt"
    t.text "combat_system_prompt"
    t.boolean "manual_combats_enabled"
    t.json "influence_ratios", default: {}, null: false
    t.integer "upkeep_rate", default: 1, null: false
  end

  create_table "squads", force: :cascade do |t|
    t.string "name"
    t.integer "credits", default: 0
    t.integer "metals"
    t.integer "rare_elements"
    t.integer "faction_id"
    t.string "color"
    t.string "url"
    t.boolean "ready"
    t.boolean "ai"
    t.integer "ai_level"
    t.integer "map_ratio", default: 100
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "combat_ready", default: false, null: false
  end

  create_table "units", force: :cascade do |t|
    t.string "name"
    t.string "acronym"
    t.string "type"
    t.string "terrain"
    t.integer "faction_mask"
    t.integer "hyperdrive", default: 0
    t.integer "credits"
    t.integer "producing_time"
    t.integer "influence_ratio"
    t.integer "weight"
    t.integer "capacity"
    t.boolean "groupable"
    t.boolean "carriable"
    t.boolean "armable"
    t.boolean "armory"
    t.string "description"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "shield"
    t.integer "hull"
    t.integer "laser_attack", default: 0, null: false
    t.integer "ion_attack", default: 0, null: false
    t.integer "ordnance_attack", default: 0, null: false
    t.integer "maneuverability", default: 0, null: false
    t.integer "speed", default: 0, null: false
    t.integer "armor_class", default: 1, null: false
    t.integer "acceleration", default: 0, null: false
    t.integer "morale", default: 75, null: false
    t.integer "siege_power", default: 0, null: false
    t.integer "force_power", default: 0, null: false
    t.integer "command_bonus", default: 0, null: false
    t.integer "rank", default: 0, null: false
    t.boolean "free_jump", default: false, null: false
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "squad_id"
    t.boolean "admin", default: false, null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  add_foreign_key "battle_reports", "planets"
  add_foreign_key "battle_reports", "rounds"
  add_foreign_key "battle_reports", "squads"
  add_foreign_key "fleets", "planets"
  add_foreign_key "fleets", "squads"
  add_foreign_key "fleets", "units"
  add_foreign_key "objectives", "factions"
  add_foreign_key "objectives", "squads"
end
