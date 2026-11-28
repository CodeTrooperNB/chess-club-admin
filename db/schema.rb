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

ActiveRecord::Schema[8.1].define(version: 2026_11_28_120000) do
  create_table "clubs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "matches", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "club_id", null: false
    t.bigint "first_member_id", null: false
    t.bigint "second_member_id", null: false
    t.bigint "winner_id"
    t.integer "first_member_rank_before", null: false
    t.integer "first_member_rank_after", null: false
    t.integer "second_member_rank_before", null: false
    t.integer "second_member_rank_after", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["club_id"], name: "index_matches_on_club_id"
    t.index ["first_member_id"], name: "index_matches_on_first_member_id"
    t.index ["second_member_id"], name: "index_matches_on_second_member_id"
    t.index ["winner_id"], name: "index_matches_on_winner_id"
  end

  create_table "member_data_keys", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "member_id", null: false
    t.binary "wrapped_key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["member_id"], name: "index_member_data_keys_on_member_id", unique: true
  end

  create_table "members", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "club_id", null: false
    t.string "name", null: false
    t.string "surname", null: false
    t.integer "rank"
    t.integer "games_played", default: 0, null: false
    t.datetime "removed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.binary "email_ciphertext", null: false
    t.binary "birthday_ciphertext", null: false
    t.binary "email_bindex", limit: 32
    t.index ["club_id", "email_bindex"], name: "index_members_on_club_id_and_email_bindex", unique: true
    t.index ["club_id", "rank"], name: "index_members_on_club_id_and_rank", unique: true
  end

  create_table "sessions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "club_id", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.integer "role", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["club_id"], name: "index_users_on_club_id"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "matches", "clubs"
  add_foreign_key "matches", "members", column: "first_member_id"
  add_foreign_key "matches", "members", column: "second_member_id"
  add_foreign_key "matches", "members", column: "winner_id"
  add_foreign_key "member_data_keys", "members"
  add_foreign_key "members", "clubs"
  add_foreign_key "sessions", "users"
  add_foreign_key "users", "clubs"
end
